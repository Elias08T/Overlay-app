#import <UIKit/UIKit.h>
/// Presses a page the way a finger does, so sites that ignore scripted presses still answer. Gives NO if this iOS can't do it.
/// Worked out from KIF (github.com/kif-framework/KIF), Apache License 2.0, Copyright 2011-2016 Square, Inc.
BOOL RealTap(UIView *_Nonnull page, CGPoint at);
