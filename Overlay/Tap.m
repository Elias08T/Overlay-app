// Worked out from KIF (github.com/kif-framework/KIF), Apache License 2.0, Copyright 2011-2016 Square, Inc. Changed: only what a single tap needs, looked up at run time, and every step checked first.
#import "Tap.h"
#import <dlfcn.h>
#import <mach/mach_time.h>
#import <objc/message.h>

typedef struct __IOHIDEvent *HID;
typedef HID (*MakeHand)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, double, double, double, double, double, Boolean, Boolean, uint32_t);
typedef HID (*MakeFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, double, double, double, double, double, double, double, double, double, double, Boolean, Boolean, uint32_t);
typedef void (*SetInt)(HID, uint32_t, int);
typedef void (*Append)(HID, HID, uint32_t);
static MakeHand makeHand; static MakeFinger makeFinger; static SetInt setInt; static Append append;

static BOOL ready(void) {
    static BOOL ok; static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *k = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW); if (!k) k = RTLD_DEFAULT;
        makeHand = (MakeHand)dlsym(k, "IOHIDEventCreateDigitizerEvent"); makeFinger = (MakeFinger)dlsym(k, "IOHIDEventCreateDigitizerFingerEventWithQuality");
        setInt = (SetInt)dlsym(k, "IOHIDEventSetIntegerValue"); append = (Append)dlsym(k, "IOHIDEventAppendEvent");
        ok = makeHand && makeFinger && setInt && append;
        for (NSString *s in @[@"setWindow:", @"setView:", @"setTapCount:", @"setTimestamp:", @"setPhase:", @"_setLocationInWindow:resetPrevious:", @"_setIsFirstTouchForView:", @"_setHidEvent:"]) ok = ok && [UITouch instancesRespondToSelector:NSSelectorFromString(s)];
        ok = ok && [UIApplication instancesRespondToSelector:NSSelectorFromString(@"_touchesEvent")];
    });
    return ok;
}
static HID event(CGPoint p, BOOL down) {
    uint64_t t = mach_absolute_time(); const uint32_t shown = (11 << 16) + 25;
    HID hand = makeHand(kCFAllocatorDefault, t, 3, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, true, 0); setInt(hand, shown, 1);
    HID f = makeFinger(kCFAllocatorDefault, t, 1, 2, 3, p.x, p.y, 0, 0, 0, 5, 5, 1, 1, 1, down, down, 0); setInt(f, shown, 1);
    append(hand, f, 0); CFRelease(f); return hand;
}
#define CALL(type, obj, name, ...) ((void (*)(id, SEL, type))objc_msgSend)(obj, NSSelectorFromString(name), __VA_ARGS__)
static BOOL deliver(UITouch *t, CGPoint p, BOOL down) {
    UIApplication *app = UIApplication.sharedApplication;
    UIEvent *e = ((id (*)(id, SEL))objc_msgSend)(app, NSSelectorFromString(@"_touchesEvent"));
    SEL clear = NSSelectorFromString(@"_clearTouches"), add = NSSelectorFromString(@"_addTouch:forDelayedDelivery:"), hid = NSSelectorFromString(@"_setHIDEvent:");
    if (!e || ![e respondsToSelector:clear] || ![e respondsToSelector:add] || ![e respondsToSelector:hid]) return NO;
    HID h = event(p, down);
    CALL(HID, t, @"_setHidEvent:", h); ((void (*)(id, SEL))objc_msgSend)(e, clear); ((void (*)(id, SEL, HID))objc_msgSend)(e, hid, h);
    ((void (*)(id, SEL, id, BOOL))objc_msgSend)(e, add, t, NO); [app sendEvent:e]; CFRelease(h); return YES;
}
BOOL RealTap(UIView *page, CGPoint at) {
    UIWindow *w = page.window; if (!w || !ready()) return NO;
    @try {
        UIView *hit = [page hitTest:at withEvent:nil]; if (!hit) return NO;
        CGPoint p = [page convertPoint:at toView:nil]; UITouch *t = [UITouch new];
        CALL(id, t, @"setWindow:", w); CALL(NSUInteger, t, @"setTapCount:", 1);
        ((void (*)(id, SEL, CGPoint, BOOL))objc_msgSend)(t, NSSelectorFromString(@"_setLocationInWindow:resetPrevious:"), p, YES);
        CALL(id, t, @"setView:", hit); CALL(NSInteger, t, @"setPhase:", UITouchPhaseBegan); CALL(BOOL, t, @"_setIsFirstTouchForView:", YES);
        CALL(NSTimeInterval, t, @"setTimestamp:", NSProcessInfo.processInfo.systemUptime);
        if ([t respondsToSelector:NSSelectorFromString(@"setGestureView:")]) CALL(id, t, @"setGestureView:", hit);
        if (!deliver(t, p, YES)) return NO;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            @try { CALL(NSTimeInterval, t, @"setTimestamp:", NSProcessInfo.processInfo.systemUptime); CALL(NSInteger, t, @"setPhase:", UITouchPhaseEnded); deliver(t, p, NO); } @catch (NSException *x) {}
        });
        return YES;
    } @catch (NSException *x) { return NO; }
}

static BOOL quiet = NO;
static id (*realInput)(id, SEL), (*realBar)(id, SEL);
static UIView *nothing(void) { static UIView *v; static dispatch_once_t once; dispatch_once(&once, ^{ v = [[UIView alloc] initWithFrame:CGRectZero]; }); return v; }
static id quietInput(id s, SEL c) { return quiet ? nothing() : realInput ? realInput(s, c) : nil; }
static id quietBar(id s, SEL c) { return quiet ? nil : realBar ? realBar(s, c) : nil; }
static void swap(Class k, SEL n, IMP with, IMP *old) { Method m = class_getInstanceMethod(k, n); if (!m) return; *old = method_getImplementation(m); class_replaceMethod(k, n, with, method_getTypeEncoding(m)); }
void QuietKeyboard(BOOL on) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ Class k = NSClassFromString(@"WKContentView"); if (k) { swap(k, @selector(inputView), (IMP)quietInput, (IMP *)&realInput); swap(k, @selector(inputAccessoryView), (IMP)quietBar, (IMP *)&realBar); } });
    quiet = on;
}
