import WebKit
import Metal

/// A real web browser. It lives behind the 3D picture, and its page is copied onto a floating window.
/// Every site gets its own tab, so nothing you had open is lost.
@MainActor final class Browser: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
    /// holds the tabs. Only the one you're on is showing
    let deck = UIView(frame: CGRect(origin: .zero, size: Browser.size))
    /// the page's size now. It follows the window
    private(set) var now = Browser.size
    func fit(_ w: Float, _ h: Float) { now = CGSize(width: (Browser.size.width * CGFloat(w)).rounded(), height: (Browser.size.height * CGFloat(h)).rounded()); deck.bounds = CGRect(origin: .zero, size: now); if deck.transform == .identity { deck.frame = CGRect(origin: .zero, size: now) }; last = 0 }
    private(set) var tabs: [WKWebView] = [], at = 0
    var web: WKWebView { tabs[at] }
    /// the start page is up
    var home = true
    private let plain = WKWebViewConfiguration()
    private var opener: [ObjectIdentifier: WKWebView] = [:]
    /// pages inside the page, like a sign-in button or a player, and the one you last touched
    private var frames: [ObjectIdentifier: [(WKFrameInfo, URL)]] = [:], inside: WKFrameInfo?
    private var left: (URL?, Double, Int) = (nil, -10, 0)
    private let page: PageCopy
    private var busy = false, last = 0.0
    var onChange: (() -> Void)?, onFile: ((URL) -> Void)?, onFail: ((String, String) -> Void)?
    /// a page wants a password (true) or stopped asking (false), and whether you touched the box yourself
    var onSignIn: ((Bool, String, Bool) -> Void)?
    /// you touched somewhere you can type
    var onField: (() -> Void)?
    private var saving: [ObjectIdentifier: URL] = [:]
    private(set) var texture: MTLTexture?
    /// The page is copied about thirty times a second, but your eyes want more. Between copies the picture slides by what you've scrolled since, so it moves as smoothly as your hand
    var slip: Float { slides && !home ? clamp(total - shownAt, -0.14, 0.14) : 0 }
    private var total: Float = 0, shownAt: Float = 0, slides = false
    /// small pictures of your tabs
    private(set) var shots: [ObjectIdentifier: UIImage] = [:]
    /// when you last touched the page, so it's copied quickly while you use it and gently while you read
    private var used = 0.0
    /// games and video need every picture
    var live: Bool { let h = web.url?.host ?? ""; return (["youtube.com", "xbox.com", "geforcenow.com", "luna.amazon.com", "twitch.tv", "kick.com", "vimeo.com", "archive.org", "pbs.org", "plex.tv"] + Browser.bigSites).contains { h == $0 || h.hasSuffix("." + $0) } }
    nonisolated static let size = CGSize(width: 1180, height: 700)
    static let start: [(String, String, String)] = [("Google", "magnifyingglass", "https://www.google.com"), ("YouTube", "play.rectangle", "https://m.youtube.com"), ("Gmail", "envelope", "https://mail.google.com"), ("Calendar", "calendar", "https://calendar.google.com"), ("Docs", "doc.text", "https://docs.google.com"), ("Notion", "square.grid.2x2", "https://www.notion.so"), ("GitHub", "chevron.left.forwardslash.chevron.right", "https://github.com"), ("Pinterest", "pin", "https://www.pinterest.com"), ("Discord", "bubble.left.and.bubble.right", "https://discord.com/app"), ("Instagram", "camera", "https://www.instagram.com")]

    init(device: MTLDevice, queue: MTLCommandQueue) {
        page = PageCopy(device: device, queue: queue)
        super.init()
        plain.allowsInlineMediaPlayback = true
        plain.mediaTypesRequiringUserActionForPlayback = []
        plain.defaultWebpagePreferences.preferredContentMode = .desktop
        plain.preferences.javaScriptCanOpenWindowsAutomatically = true   // your taps are passed on by script. Anything else is turned away below
        // each page inside a page says hello from a place the site itself can't see
        plain.userContentController.addUserScript(WKUserScript(source: "webkit.messageHandlers.frame.postMessage(location.href)", injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .defaultClient))
        plain.userContentController.add(self, contentWorld: .defaultClient, name: "frame")
        // game sites only start full screen, which on an iPhone means from a Home Screen icon. This browser is already full screen, so tell them that
        plain.userContentController.addUserScript(WKUserScript(source: Browser.fullScreen, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        plain.userContentController.addUserScript(WKUserScript(source: Browser.player, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page))
        add(plain)
    }
    private static let fullScreen = """
    (()=>{if(!/(^|\\.)(xbox\\.com|geforcenow\\.com|luna\\.amazon\\.com)$/.test(location.hostname))return;
    try{Object.defineProperty(Navigator.prototype,'standalone',{configurable:true,get:()=>true})}catch(_){}
    const real=window.matchMedia.bind(window);window.matchMedia=q=>{const m=real(q),d=/display-mode:\\s*([a-z-]+)/.exec(q||'');if(d){const on=d[1]==='standalone'||d[1]==='fullscreen';try{Object.defineProperty(m,'matches',{configurable:true,get:()=>on})}catch(_){}}return m}})()
    """
    private static let pad = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", desk = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    /// video and game sites that want the computer version of a browser
    private static let bigSites = ["netflix.com", "hulu.com", "disneyplus.com", "max.com", "hbomax.com", "peacocktv.com", "paramountplus.com", "primevideo.com", "crunchyroll.com", "pluto.tv", "tubitv.com"]
    private static func wants(_ u: URL?) -> String { let h = u?.host ?? ""; return bigSites.contains { h == $0 || h.hasSuffix("." + $0) } ? desk : pad }
    /// this phone has the newer kind of video streaming under another name. Players that only know the old name get pointed to it
    private static let player = "(()=>{if(window.MediaSource||!window.ManagedMediaSource)return;window.MediaSource=window.ManagedMediaSource;const c=document.createElement.bind(document);document.createElement=(t,o)=>{const e=c(t,o);if(String(t).toLowerCase()==='video')e.disableRemotePlayback=true;return e}})()"
    // MARK: tabs
    @discardableResult private func add(_ c: WKWebViewConfiguration) -> WKWebView {
        if tabs.count > 4, let i = tabs.indices.first(where: { $0 != at }) { close(i) }   // five at once is plenty for a phone
        let w = Page(frame: deck.bounds, configuration: c); w.scrollView.contentInsetAdjustmentBehavior = .never
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]; w.navigationDelegate = self; w.uiDelegate = self
        w.customUserAgent = Browser.pad
        deck.addSubview(w); tabs.append(w); turn(to: tabs.count - 1); return w
    }
    func turn(to i: Int) {
        guard tabs.indices.contains(i) else { return }
        at = i; texture = nil; total = 0; shownAt = 0; slides = false; inside = nil; for (n, w) in tabs.enumerated() { w.isHidden = n != i }
    }
    func close(_ i: Int) {
        guard tabs.indices.contains(i) else { return }
        let w = tabs[i], here = web; w.stopLoading(); w.navigationDelegate = nil; w.uiDelegate = nil; w.removeFromSuperview(); tabs.remove(at: i)
        let back = opener.removeValue(forKey: ObjectIdentifier(w)); frames[ObjectIdentifier(w)] = nil; shots[ObjectIdentifier(w)] = nil
        if tabs.isEmpty { home = true; add(plain) } else if w === here { turn(to: back.flatMap { b in tabs.firstIndex { $0 === b } } ?? max(0, i - 1)) } else { at = tabs.firstIndex { $0 === here } ?? 0 }
        onChange?()
    }
    private static func plainHost(_ u: URL?) -> String { var h = u?.host ?? ""; for p in ["www.", "m."] where h.hasPrefix(p) { h = String(h.dropFirst(p.count)) }; return h }
    /// a site from the start page: the tab you already have, or a new one
    func open(_ s: String) {
        guard let u = URL(string: s) else { return }
        home = false
        if let i = tabs.firstIndex(where: { Browser.plainHost($0.url) == Browser.plainHost(u) && (u.path.count < 2 || $0.url?.path.hasPrefix(u.path) == true) }) { turn(to: i); onChange?(); return }
        if web.url != nil { add(plain) }
        web.customUserAgent = Browser.wants(u); web.load(URLRequest(url: u)); onChange?()
    }
    func name(_ i: Int) -> String { let w = tabs[i]; return w.title.flatMap { $0.isEmpty ? nil : $0 } ?? Browser.plainHost(w.url) }
    /// One press goes back one page. If a site sends you straight back where you were, the next press jumps over it.
    func back() {
        let now = CACurrentMediaTime(), list = web.backForwardList.backList
        if !list.isEmpty {
            let stuck = left.0 == web.url && now - left.1 < 5 ? left.2 + 1 : 0
            left = (web.url, now, stuck); web.go(to: list[max(0, list.count - 1 - stuck)])
        } else if opener[ObjectIdentifier(web)] != nil { close(at) } else { home = true }
        onChange?()
    }
    func forward() { home = false; web.goForward(); onChange?() }
    var canForward: Bool { !home && web.canGoForward }
    /// how much of the page has come in, or nil when it's done
    var coming: Double? { !home && web.isLoading ? web.estimatedProgress : nil }
    var address: String { Browser.plainHost(web.url) }
    func go(_ t: String) {
        let t = t.trimmingCharacters(in: .whitespacesAndNewlines); if t.isEmpty { return }
        var u = URL(string: t)
        if u?.scheme == nil {
            if t.contains("."), !t.contains(" ") { u = URL(string: "https://" + t) } else {
                var q = URLComponents(string: "https://www.google.com/search")!; q.queryItems = [URLQueryItem(name: "q", value: t)]; u = q.url
            }
        }
        guard let u else { return }
        if home, web.url != nil { add(plain) }   // starting from the start page never throws away what you had open
        home = false; web.customUserAgent = Browser.wants(u); web.load(URLRequest(url: u)); onChange?()
    }
    /// Copies the page to the window. Only the snapshot itself happens here. The rest is done off to the side, so your hands stay smooth.
    func copy(now: Double) {
        let wait: Double = live ? 1.0 / 60 : now - used < 2 ? 1.0 / 30 : 1.0 / 15
        guard !busy, !home, web.url != nil, now - last > wait else { return }
        busy = true; last = now
        let c = WKSnapshotConfiguration(); c.afterScreenUpdates = false
        c.snapshotWidth = NSNumber(value: min(2048, 1600 * self.now.width / Browser.size.width) / Double(max(1, web.traitCollection.displayScale)))
        let w = web, from = total
        w.takeSnapshot(with: c) { [weak self] i, _ in
            guard let self, let g = i?.cgImage else { self?.busy = false; return }
            self.shots[ObjectIdentifier(w)] = UIImage(cgImage: g)
            self.page.copy(g) { t in DispatchQueue.main.async { if let t, w === self.web { self.texture = t; self.shownAt = from; if abs(self.total) > 1000 { self.total -= self.shownAt; self.shownAt = 0 } }; self.busy = false } }
        }
    }
    private func run(_ js: String) { web.evaluateJavaScript(js, completionHandler: nil) }
    /// into whichever part of the page you last touched
    private func runInside(_ js: String) { if let f = inside { web.evaluateJavaScript(js + ";0", in: f, in: .page) { _ in } } else { run(js) } }
    func tap(_ u: V2) {
        used = CACurrentMediaTime(); inside = nil
        // video and games only trust a real touch. Sign-in and typing boxes still go the other way, so they're noticed
        if live, RealTap(web, CGPoint(x: CGFloat(u.x) * web.bounds.width, y: CGFloat(u.y) * web.bounds.height)) { let w = web; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.lookForField(w) }; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.looksLikeSignIn(w) }; return }
        script(u)
    }
    private func lookForField(_ w: WKWebView) { w.evaluateJavaScript("(()=>{const e=document.activeElement;return !!e&&(e.isContentEditable||/^(INPUT|TEXTAREA)$/.test(e.tagName))})()") { [weak self] v, _ in if let self, w === self.web, v as? Bool == true { self.onField?() } } }
    private func script(_ u: V2) { press("\(u.x)*innerWidth", "\(u.y)*innerHeight", nil, 0) }
    /// Presses what's there. When that's a page inside the page, goes in and presses there, which is how most sign-in buttons work.
    private func press(_ x: String, _ y: String, _ f: WKFrameInfo?, _ deep: Int) {
        let w = web, js = """
        (()=>{let x=\(x),y=\(y),e=document.elementFromPoint(x,y);while(e&&e.tagName==='IFRAME'){const r=e.getBoundingClientRect();x-=r.left;y-=r.top;let n=null;try{n=e.contentDocument.elementFromPoint(x,y)}catch(_){}if(!n)return ['in',e.src||'',x,y];e=n}if(!e)return ['none'];
        const o={bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y,view:window,pointerId:1,isPrimary:true,pointerType:'mouse',button:0};
        for(const [t,b] of [['pointerdown',1],['mousedown',1],['pointerup',0],['mouseup',0]])e.dispatchEvent(new (t[0]==='p'?PointerEvent:MouseEvent)(t,{...o,buttons:b}));
        const l=e.closest('label'),f=e.closest('input,textarea,select,[contenteditable=""],[contenteditable=true]')||(l&&l.control);if(f)f.focus();e.click?e.click():e.dispatchEvent(new MouseEvent('click',o));
        if(!f)return ['none'];const t=(f.type||'').toLowerCase();if(t==='password'||/username|password|one-time-code/.test(f.autocomplete||''))return ['secret'];
        return [f.tagName==='SELECT'||/^(checkbox|radio|button|submit|range|file|color|image|reset)$/.test(t)?'none':'field']})()
        """
        let done: (Any?) -> Void = { [weak self] v in
            guard let self, w === self.web, let r = v as? [Any], let what = r.first as? String else { return }
            if what != "in" { self.inside = f }
            switch what {
            case "secret": self.onSignIn?(true, self.address, true)
            case "field": self.onField?()
            case "in":
                guard deep < 4, r.count == 4, let src = r[1] as? String, let x = r[2] as? Double, let y = r[3] as? Double else { return }
                let all = self.frames[ObjectIdentifier(w)] ?? [], u = URL(string: src)
                guard let g = all.last(where: { $0.1 == u }) ?? all.last(where: { $0.1.host != nil && $0.1.host == u?.host }) else { return }
                self.press("\(x)", "\(y)", g.0, deep + 1)
            default: break
            }
        }
        if let f { w.evaluateJavaScript(js, in: f, in: .page) { r in if case .success(let v) = r { done(v) } } } else { w.evaluateJavaScript(js) { v, _ in done(v) } }
        if deep == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.looksLikeSignIn(w) } }
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard !m.frameInfo.isMainFrame, let w = m.webView, let s = m.body as? String, let u = URL(string: s) else { return }
        frames[ObjectIdentifier(w), default: []].append((m.frameInfo, u)); if frames[ObjectIdentifier(w)]!.count > 80 { frames[ObjectIdentifier(w)]!.removeFirst(30) }
    }
    /// Only looks at whether a password box is showing. Nothing you type is ever read.
    private func looksLikeSignIn(_ w: WKWebView) {
        guard w === web, !home, let u = w.url else { return }
        let h = u.host ?? "", known = ["accounts.google.com", "appleid.apple.com", "login.live.com", "login.microsoftonline.com"].contains(h)
        w.evaluateJavaScript("[...document.querySelectorAll('input[type=password],input[autocomplete~=one-time-code]')].some(e=>{const r=e.getBoundingClientRect();return r.width>40&&r.height>10&&getComputedStyle(e).visibility!=='hidden'})") { [weak self] v, _ in
            guard let self, w === self.web else { return }; self.onSignIn?(known || v as? Bool == true, self.address, false)
        }
    }
    func scroll(_ d: V2, at u: V2) {
        used = CACurrentMediaTime()
        // a 3D page gets a real drag, any other page scrolls
        run("""
        (()=>{const X=\(u.x)*innerWidth,Y=\(u.y)*innerHeight,c=document.elementFromPoint(X,Y);if(c&&c.tagName==='CANVAS'){const w=window,s=(t,b)=>{const o={bubbles:true,cancelable:true,composed:true,clientX:w.__ox,clientY:w.__oy,movementX:\(-d.x)*innerWidth,movementY:\(-d.y)*innerHeight,view:w,pointerId:1,isPrimary:true,pointerType:'mouse',button:t==='move'?-1:0,buttons:b};c.dispatchEvent(new PointerEvent('pointer'+t,o));c.dispatchEvent(new MouseEvent('mouse'+t,{...o,button:0}))};
        if(!w.__od){w.__od=1;w.__ox=X;w.__oy=Y;s('down',1)}w.__ox-=\(d.x)*innerWidth;w.__oy-=\(d.y)*innerHeight;s('move',1);clearTimeout(w.__ot);w.__ot=setTimeout(()=>{w.__od=0;s('up',0)},160);return true}return false})()
        """)
        total += d.y; let w = web
        w.evaluateJavaScript("(()=>{let e=document.elementFromPoint(\(u.x)*innerWidth,\(u.y)*innerHeight);if(e&&(e.tagName==='CANVAS'||e.tagName==='IFRAME'))return false;while(e&&!(e.scrollHeight>e.clientHeight+4&&/auto|scroll/.test(getComputedStyle(e).overflowY)))e=e.parentElement;(e||window).scrollBy({left:\(d.x)*innerWidth,top:\(d.y)*innerHeight,behavior:'instant'});return !e||e===document.documentElement||e===document.body})()") { [weak self] v, _ in if let self, w === self.web { self.slides = v as? Bool == true } }
    }
    func type(_ t: String) {
        guard let d = try? JSONSerialization.data(withJSONObject: [t]), let j = String(data: d, encoding: .utf8) else { return }
        runInside("""
        (()=>{const t=\(j)[0],a=document.activeElement;if(a&&(a.isContentEditable||/^(INPUT|TEXTAREA)$/.test(a.tagName))){document.execCommand('insertText',false,t);return}
        const c=document.querySelector('canvas')||document.body,k={key:t,code:t===' '?'Space':/^[a-z]$/i.test(t)?'Key'+t.toUpperCase():t,keyCode:t.toUpperCase().charCodeAt(0),bubbles:true,cancelable:true};c.dispatchEvent(new KeyboardEvent('keydown',k));setTimeout(()=>c.dispatchEvent(new KeyboardEvent('keyup',k)),140)})()
        """)
    }
    func erase() { runInside("document.execCommand('delete')") }
    func enter() {
        runInside("(()=>{const e=document.activeElement;if(!e)return;const o={key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true};const go=e.dispatchEvent(new KeyboardEvent('keydown',o));e.dispatchEvent(new KeyboardEvent('keyup',o));if(!go)return;if(e.tagName==='TEXTAREA'||e.isContentEditable)document.execCommand('insertText',false,'\\n');else if(e.form)(e.form.requestSubmit?e.form.requestSubmit():e.form.submit())})()")
    }
    /// puts a picture in the chat box of the Claude page. Nothing is sent until you press send.
    func attach(_ jpeg: Data, done: @escaping (Bool) -> Void) {
        guard let h = web.url?.host, h == "claude.ai" || h.hasSuffix(".claude.ai") else { done(false); return }
        web.evaluateJavaScript("""
        (()=>{const b=atob('\(jpeg.base64EncodedString())'),a=new Uint8Array(b.length);for(let i=0;i<b.length;i++)a[i]=b.charCodeAt(i);
        const d=new DataTransfer();d.items.add(new File([a],'my view.jpg',{type:'image/jpeg'}));
        const f=document.querySelector('input[type=file]');if(f){f.files=d.files;f.dispatchEvent(new Event('change',{bubbles:true}));return true}
        const t=document.querySelector('[contenteditable=true]');if(!t)return false;t.focus();t.dispatchEvent(new ClipboardEvent('paste',{clipboardData:d,bubbles:true,cancelable:true}));return true})()
        """) { r, _ in done(r as? Bool ?? false) }
    }
    func webView(_ w: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) {
        // the Claude page may use the microphone. Any other page has to ask.
        decisionHandler(type == .microphone && (origin.host == "claude.ai" || origin.host.hasSuffix(".claude.ai")) ? .grant : .prompt)
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        onChange?(); looksLikeSignIn(w)
        if let h = w.url?.host { w.evaluateJavaScript("(()=>{const l=[...document.querySelectorAll('link[rel~=apple-touch-icon],link[rel~=apple-touch-icon-precomposed]')];l.sort((a,b)=>(parseInt(b.sizes)||0)-(parseInt(a.sizes)||0));return l[0]?l[0].href:''})()") { v, _ in if let u = v as? String, !u.isEmpty { Pics.all.learn(h, u) } } }
         DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.looksLikeSignIn(w) }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let c = (e as NSError).code; if w === web, c != NSURLErrorCancelled, c != 102 { onFail?(Browser.plainHost((e as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? w.url), e.localizedDescription) }
    }
    /// the phone ran short of memory and dropped the page, so bring it back
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let u = a.request.url, s = u?.scheme?.lowercased() ?? ""
        // stays in this browser, and never jumps out to another app
        guard ["http", "https", "about", "blob", "data"].contains(s) else { decisionHandler(.cancel); return }
        if a.shouldPerformDownload { decisionHandler(.download); return }
        if a.navigationType == .linkActivated, a.targetFrame?.isMainFrame == true, a.request.httpMethod == "GET", s == "https", Browser.plainHost(u) != Browser.plainHost(w.url) { decisionHandler(.cancel); w.load(a.request); return }
        decisionHandler(.allow)
    }
    func webViewDidClose(_ w: WKWebView) { if let i = tabs.firstIndex(where: { $0 === w }) { close(i) } }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        let file = (r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        decisionHandler(file || !r.canShowMIMEType ? .download : .allow)
    }
    func webView(_ w: WKWebView, navigationResponse r: WKNavigationResponse, didBecome d: WKDownload) { d.delegate = self }
    func webView(_ w: WKWebView, navigationAction a: WKNavigationAction, didBecome d: WKDownload) { d.delegate = self }
    func download(_ d: WKDownload, decideDestinationUsing r: URLResponse, suggestedFilename name: String, completionHandler: @escaping @MainActor (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = dir.appendingPathComponent((name as NSString).lastPathComponent); saving[ObjectIdentifier(d)] = u; completionHandler(u)
    }
    func downloadDidFinish(_ d: WKDownload) { if let u = saving.removeValue(forKey: ObjectIdentifier(d)) { onFile?(u) } }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { frames[ObjectIdentifier(w)] = []; if w === web { inside = nil }; onChange?() }
    /// A link or sign-in that wants its own window gets its own tab, but only right after you touched the page.
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        guard w === web, CACurrentMediaTime() - used < 2.5 else { return nil }
        let n = add(c); opener[ObjectIdentifier(n)] = w; home = false; onChange?(); return n
    }
}

/// A page that fills its whole window. Without this the phone keeps room for its own camera cutout, which left a white strip at the side
final class Page: WKWebView { override var safeAreaInsets: UIEdgeInsets { .zero } }

/// Turns page pictures into textures on its own queue, taking turns between two so you never see one half drawn.
final class PageCopy {
    private let device: MTLDevice, queue: MTLCommandQueue, line = DispatchQueue(label: "page", qos: .userInitiated)
    private var ctx: CGContext?, two: [MTLTexture] = [], turn = 0
    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue }
    func copy(_ g: CGImage, _ done: @escaping (MTLTexture?) -> Void) {
        line.async { [self] in
            let w = min(2048, g.width), h = max(8, g.height * w / max(1, g.width))
            if two.isEmpty || two[0].width != w || two[0].height != h {
                ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true); d.usage = .shaderRead
                two = (0..<2).compactMap { _ in device.makeTexture(descriptor: d) }
            }
            guard let c = ctx, let m = c.data, two.count == 2 else { done(nil); return }
            c.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
            turn = 1 - turn; let t = two[turn]
            t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: m, bytesPerRow: w * 4)
            guard let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() else { done(t); return }
            e.generateMipmaps(for: t); e.endEncoding(); b.addCompletedHandler { _ in done(t) }; b.commit()
        }
    }
}
