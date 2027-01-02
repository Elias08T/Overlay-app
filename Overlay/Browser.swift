import WebKit
import Metal

/// A real web browser. It lives behind the 3D picture, and its page is copied onto a floating window.
/// Every site gets its own tab, so nothing you had open is lost.
@MainActor final class Browser: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
    /// holds the tabs. Only the one you're on is showing
    let deck = UIView(frame: CGRect(origin: .zero, size: Browser.size))
    /// the page's size now. It follows the window
    private(set) var now = Browser.size
    func fit(_ w: Float, _ h: Float) { shape = (CGFloat(w), CGFloat(h)); lay() }
    private var shape: (CGFloat, CGFloat) = (1, 1)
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
    /// a page asks something: title, words, yes, no (nil when there's only one answer)
    var onAsk: ((String, String, String, String?, @escaping (Bool) -> Void) -> Void)?
    /// something worth a line: picture, title, words
    var onNote: ((String, String, String) -> Void)?
    /// the phone is in your hand, so its own menus are fine
    var inHand = false { didSet { web.evaluateJavaScript("window.__hand=\(inHand)", in: nil, in: .defaultClient) { _ in }; web.evaluateJavaScript("window.__ovHand=\(inHand)", completionHandler: nil) } }
    private var crashes: [Double] = []
    /// a login just sent and not yet kept, the name you last typed, and one being filled in over two pages
    var fresh: (String, String, String)?, lastName: (String, String, Double)?, filling: (String, String, Double)?
    private(set) var texture: MTLTexture?
    /// The page is copied about thirty times a second, but your eyes want more. Between copies the picture slides by what you've scrolled since, so it moves as smoothly as your hand
    var slip: Float { slides && !home ? clamp(total - shownAt, -0.14, 0.14) : 0 }
    private var total: Float = 0, shownAt: Float = 0, slides = false
    /// small pictures of your tabs
    private(set) var shots: [ObjectIdentifier: UIImage] = [:]
    /// when you last touched the page, so it's copied quickly while you use it and gently while you read
    private var used = 0.0
    private static let moving = ["youtube.com", "twitch.tv", "kick.com", "vimeo.com", "archive.org", "pbs.org", "plex.tv", "pluto.tv", "tubitv.com"]
    /// games and video need every picture
    var live: Bool { let h = web.url?.host ?? ""; return (Browser.moving + Browser.games + Browser.bigSites).contains { h == $0 || h.hasSuffix("." + $0) } }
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
        // a picker for files would open flat on the phone, across both eyes, so it's caught first
        plain.userContentController.addUserScript(WKUserScript(source: "addEventListener('click',e=>{const t=e.composedPath()[0];if(!window.__hand&&t&&t.tagName==='INPUT'&&t.type==='file'){e.preventDefault();webkit.messageHandlers.frame.postMessage('file')}},true)", injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .defaultClient))
        plain.userContentController.addUserScript(WKUserScript(source: Browser.notice, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient)); plain.userContentController.add(self, contentWorld: .defaultClient, name: "login")
        plain.userContentController.addUserScript(WKUserScript(source: Browser.noCookies, injectionTime: .atDocumentEnd, forMainFrameOnly: false, in: .page))
        for j in [Browser.fill, Browser.padGate, Browser.helpers] { plain.userContentController.addUserScript(WKUserScript(source: j, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)) }
        plain.allowsPictureInPictureMediaPlayback = false; QuietKeyboard(true)
        add(plain); lighten()
    }
    // MARK: lighter pages
    /// Most of what makes a page slow is trackers and ads from other companies. They're left out, except on sites that pay for their video with them and would stop working
    private func lighten() {
        let junk = ["doubleclick.net", "googlesyndication.com", "googleadservices.com", "google-analytics.com", "googletagmanager.com", "googletagservices.com", "adnxs.com", "amazon-adsystem.com", "criteo.com", "criteo.net", "taboola.com", "outbrain.com", "pubmatic.com", "rubiconproject.com", "openx.net", "casalemedia.com", "scorecardresearch.com", "quantserve.com", "moatads.com", "adsrvr.org", "hotjar.com", "connect.facebook.net", "smartadserver.com", "teads.tv", "sharethrough.com", "media.net", "bidswitch.net", "3lift.com", "mgid.com", "zedo.com", "fullstory.com", "mouseflow.com", "chartbeat.com", "newrelic.com", "nr-data.net"]
        let keep = (Browser.moving + Browser.bigSites + Browser.games).map { "*" + $0 }
        let rules: [[String: Any]] = junk.map { ["trigger": ["url-filter": "^https?://([^/]*\\.)?" + $0.replacingOccurrences(of: ".", with: "\\."), "load-type": ["third-party"], "unless-domain": keep], "action": ["type": "block"]] }
        guard let d = try? JSONSerialization.data(withJSONObject: rules), let j = String(data: d, encoding: .utf8) else { return }
        WKContentRuleListStore.default()?.compileContentRuleList(forIdentifier: "lighter1", encodedContentRuleList: j) { [weak self] l, e in MainActor.assumeIsolated { if let l { self?.plain.userContentController.add(l) } else { print("lighter pages", e as Any) } } }
    }
    /// says no to cookie pop-ups on the sites that use the common ones
    private static let noCookies = "(()=>{let n=0;const q='#onetrust-reject-all-handler,.ot-pc-refuse-all-handler,#CybotCookiebotDialogBodyButtonDecline,.didomi-continue-without-agreeing,#didomi-notice-disagree-button,#truste-consent-required,.osano-cm-denyAll,.cky-btn-reject,.cmplz-deny,#tarteaucitronAllDenied2,[data-testid=uc-deny-all-button],.fc-cta-do-not-consent,.iubenda-cs-reject-btn,.klaro .cm-btn-decline',t=setInterval(()=>{const b=document.querySelector(q);if(b&&b.getBoundingClientRect().width>0){b.click();clearInterval(t)}else if(++n>24)clearInterval(t)},400)})()"
    /// Menus and date boxes normally open the phone's own pickers, flat across both eyes. These open inside the page
    private static let helpers = """
    (()=>{if(window.__ovMenu)return;let up=null;const shut=()=>{if(up){up.remove();up=null}};
    window.__ovMenu=s=>{const was=up&&up.__for===s;shut();if(was||s.disabled)return;const r=s.getBoundingClientRect(),d=document.createElement('div'),H=innerHeight,below=H-r.bottom>H*0.45||H-r.bottom>r.top,max=Math.max(180,(below?H-r.bottom:r.top)-16);
    d.style.cssText='position:fixed;z-index:2147483647;box-sizing:border-box;overflow-y:auto;background:#fff;color:#111;border-radius:16px;padding:8px;box-shadow:0 10px 40px rgba(0,0,0,.35);font:17px -apple-system,sans-serif;min-width:'+Math.max(220,r.width)+'px;max-width:'+(innerWidth-24)+'px;max-height:'+max+'px;left:'+Math.max(12,Math.min(r.left,innerWidth-Math.max(220,r.width)-12))+'px;'+(below?'top:'+(r.bottom+6):'bottom:'+(H-r.top+6))+'px';
    for(const o of s.options){if(o.hidden)continue;const i=document.createElement('div');i.textContent=(o.selected?'✓  ':'')+o.label;i.style.cssText='padding:13px 16px;border-radius:10px;cursor:pointer;'+(o.selected?'font-weight:600;background:#eef1f6;':'')+(o.disabled?'opacity:.4':'');
    i.onclick=e=>{e.stopPropagation();if(o.disabled)return;if(s.multiple)o.selected=!o.selected;else Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype,'selectedIndex').set.call(s,o.index);s.dispatchEvent(new Event('input',{bubbles:true}));s.dispatchEvent(new Event('change',{bubbles:true}));shut()};d.appendChild(i)}
    d.__for=s;up=d;(document.fullscreenElement||document.body).appendChild(d)};
    addEventListener('touchend',e=>{if(window.__ovHand)return;const t=e.target.closest&&e.target.closest('select,input[type=date],input[type=time],input[type=month],input[type=week],input[type=datetime-local]');if(!t)return;if(t.tagName==='SELECT'){if(e.cancelable){e.preventDefault();__ovMenu(t)}}else __ovDate(t)},{capture:true,passive:false});
    addEventListener('mousedown',e=>{if(window.__ovHand||!e.isTrusted)return;const t=e.target.closest&&e.target.closest('select,input[type=date],input[type=time],input[type=month],input[type=week],input[type=datetime-local]');if(!t)return;if(t.tagName==='SELECT'){e.preventDefault();e.stopPropagation();if(!up||up.__for!==t)__ovMenu(t)}else __ovDate(t)},true);
    addEventListener('pointerdown',e=>{if(up&&!up.contains(e.target)&&up.__for!==e.target)shut()},true);
    window.__ovDate=f=>{const t=f.type,p=f.placeholder,l={date:'YYYY-MM-DD',month:'YYYY-MM',time:'HH:MM',week:'YYYY-W00','datetime-local':'YYYY-MM-DDTHH:MM'}[t];if(!l)return;const v=f.value;f.type='text';f.value=v;f.placeholder=l;f.addEventListener('blur',()=>{const w=f.value;f.type=t;f.value=w;f.placeholder=p;f.dispatchEvent(new Event('change',{bubbles:true}))},{once:true})};
    try{const no=(a,b)=>{b&&setTimeout(()=>b({code:1,message:'denied',PERMISSION_DENIED:1,POSITION_UNAVAILABLE:2,TIMEOUT:3}),0);return 0};navigator.geolocation.getCurrentPosition=no;navigator.geolocation.watchPosition=no}catch(_){}window.print=()=>{}})()
    """
    private static let fullScreen = """
    (()=>{if(!/(^|\\.)(xbox\\.com|geforcenow\\.com|luna\\.amazon\\.com)$/.test(location.hostname))return;
    try{Object.defineProperty(Navigator.prototype,'standalone',{configurable:true,get:()=>true})}catch(_){}
    const real=window.matchMedia.bind(window);window.matchMedia=q=>{const m=real(q),d=/display-mode:\\s*([a-z-]+)/.exec(q||'');if(d){const on=d[1]==='standalone'||d[1]==='fullscreen';try{Object.defineProperty(m,'matches',{configurable:true,get:()=>on})}catch(_){}}return m}})()
    """
    private static let pad = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", desk = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    /// video and game sites that want the computer version of a browser
    private static let bigSites = ["netflix.com", "hulu.com", "disneyplus.com", "max.com", "hbomax.com", "peacocktv.com", "paramountplus.com", "primevideo.com", "amazon.com", "crunchyroll.com"]
    private static let computers = ["snapchat.com", "web.whatsapp.com", "messenger.com", "web.telegram.org"]
    private static func wants(_ u: URL?) -> String { let h = u?.host ?? ""; return (bigSites + computers).contains { h == $0 || h.hasSuffix("." + $0) } ? desk : pad }
    private static let games = ["xbox.com", "geforcenow.com", "luna.amazon.com"]
    /// a cloud game is open, so a controller belongs to it
    var gaming: Bool { guard !home, let u = web.url, let h = u.host else { return false }; return Browser.games.contains { h == $0 || h.hasSuffix("." + $0) } && (!h.hasSuffix("xbox.com") || u.path.contains("/play")) }
    /// keeps the controller away from the page while you use it for the app
    func holdPad(_ hold: Bool) { held = hold; run("window.__held=\(hold)") }
    private var held = true
    private static let padGate = "(()=>{const r=navigator.getGamepads&&navigator.getGamepads.bind(navigator);if(!r)return;navigator.getGamepads=()=>window.__held?[null,null,null,null]:r()})()"
    /// The big film sites only know the older name for this phone's video streaming, so they're pointed to the newer one. Every other site is left alone, because swapping it under them stopped some from loading
    private static let player = "(()=>{if(!/(^|\\.)(netflix|hulu|disneyplus|max|hbomax|peacocktv|paramountplus|primevideo|amazon|crunchyroll)\\.com$/.test(location.hostname)||window.MediaSource||!window.ManagedMediaSource)return;window.MediaSource=window.ManagedMediaSource;const p=HTMLMediaElement.prototype;for(const k of ['src','srcObject']){const d=Object.getOwnPropertyDescriptor(p,k);if(d&&d.set)Object.defineProperty(p,k,{...d,set(v){this.disableRemotePlayback=true;d.set.call(this,v)}})}const a=Element.prototype.setAttribute;Element.prototype.setAttribute=function(k,v){if(this instanceof HTMLMediaElement&&String(k).toLowerCase()==='src')this.disableRemotePlayback=true;return a.call(this,k,v)}})()"
    /// Full screen on an iPhone hands the video to the phone's own player, flat across both eyes. Here it fills the window instead
    private static let fill = """
    (()=>{let on=null,old='';const d=document,V=HTMLVideoElement.prototype,E=Element.prototype,css=';position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;margin:0!important;z-index:2147483646!important;background:#000!important;object-fit:contain!important;transform:none!important',
    say=(e,v)=>{for(const n of ['fullscreenchange','webkitfullscreenchange'])(e.isConnected?e:d).dispatchEvent(new Event(n,{bubbles:true}));if(e instanceof HTMLVideoElement)e.dispatchEvent(new Event(v?'webkitbeginfullscreen':'webkitendfullscreen',{bubbles:true}));dispatchEvent(new Event('resize'));if(parent!==window)parent.postMessage({__ovFill:v},'*')},
    out=()=>{if(!on)return Promise.resolve();const e=on;e.style.cssText=old;on=null;say(e,false);return Promise.resolve()},
    go=function(){if(on===this)return Promise.resolve();if(on)out();on=this;old=this.style.cssText;this.style.cssText=old+css;say(this,true);return Promise.resolve()};
    V.webkitEnterFullscreen=V.webkitEnterFullScreen=function(){on===this?out():go.call(this)};V.webkitExitFullscreen=V.webkitExitFullScreen=out;
    E.requestFullscreen=E.webkitRequestFullscreen=E.webkitRequestFullScreen=go;d.exitFullscreen=d.webkitExitFullscreen=d.webkitCancelFullScreen=out;
    for(const k of ['fullscreenElement','webkitFullscreenElement','webkitCurrentFullScreenElement'])Object.defineProperty(d,k,{configurable:true,get:()=>on});for(const k of ['fullscreenEnabled','webkitFullscreenEnabled'])Object.defineProperty(d,k,{configurable:true,get:()=>true});
    addEventListener('message',e=>{if(!e.data||typeof e.data.__ovFill!=='boolean')return;for(const f of d.querySelectorAll('iframe'))if(f.contentWindow===e.source){e.data.__ovFill?go.call(f):on===f&&out()}})})()
    """
    // MARK: text size
    /// Words on a page are small for a phone this close to your eyes, so pages start out bigger: the page is laid out a little narrower and shown at the same size. Each site remembers what you chose
    private static let sizes: [Double] = [1, 1.2, 1.4, 1.7, 2]
    private(set) var zoom = 1.4
    private func sizeFor(_ u: URL?) -> Double { let h = Browser.plainHost(u); return (UserDefaults.standard.dictionary(forKey: "pageSizes") as? [String: Double])?[h] ?? ((Browser.games + Browser.bigSites).contains { h == $0 || h.hasSuffix("." + $0) } ? 1 : 1.4) }
    private func sized() { let z = sizeFor(web.url); if abs(z - zoom) > 0.01 { zoom = z; lay() } }
    func bigger() -> Int {
        let was = zoom, z = Browser.sizes.first(where: { $0 > was + 0.01 }) ?? 1; zoom = z; lay()
        var all = UserDefaults.standard.dictionary(forKey: "pageSizes") as? [String: Double] ?? [:]; all[Browser.plainHost(web.url)] = z; UserDefaults.standard.set(all, forKey: "pageSizes"); return Int(z * 100)
    }
    private func lay() {
        now = CGSize(width: (Browser.size.width * shape.0 / CGFloat(zoom)).rounded(), height: (Browser.size.height * shape.1 / CGFloat(zoom)).rounded()); last = 0
        if inHand { return }; deck.bounds = CGRect(origin: .zero, size: now); if deck.transform == .identity { deck.frame = CGRect(origin: .zero, size: now) }
    }
    // MARK: what you had open
    /// only the main browser keeps a list. It stays on this phone
    var keeps = false { didSet { lastTime = (UserDefaults.standard.array(forKey: "lastTabs") as? [[String]] ?? []).filter { $0.count == 2 } } }
    private(set) var lastTime: [[String]] = []
    private func remember() { guard keeps else { return }; let l = tabs.indices.compactMap { i -> [String]? in guard let u = tabs[i].url, u.scheme == "https" else { return nil }; return [name(i), u.absoluteString] }; if !l.isEmpty { UserDefaults.standard.set(l, forKey: "lastTabs") } }
    /// signs you out everywhere and forgets every site
    func forget() {
        for i in tabs.indices.reversed() { close(i) }; home = true; lastTime = []; for k in ["lastTabs", "pageSizes"] { UserDefaults.standard.removeObject(forKey: k) }
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}; onChange?()
    }
    /// sound and video stop when the window is closed and pick up again when it opens
    func rest(_ on: Bool) { web.setAllMediaPlaybackSuspended(on) {} }
    // MARK: tabs
    @discardableResult private func add(_ c: WKWebViewConfiguration) -> WKWebView {
        if tabs.count > 4, let i = tabs.indices.first(where: { $0 != at }) { close(i) }   // five at once is plenty for a phone
        let w = Page(frame: deck.bounds, configuration: c); w.scrollView.contentInsetAdjustmentBehavior = .never
        w.autoresizingMask = [.flexibleWidth, .flexibleHeight]; w.navigationDelegate = self; w.uiDelegate = self
        w.customUserAgent = Browser.pad; w.allowsLinkPreview = false
        deck.addSubview(w); tabs.append(w); turn(to: tabs.count - 1); return w
    }
    func turn(to i: Int) {
        guard tabs.indices.contains(i) else { return }
        at = i; texture = nil; total = 0; shownAt = 0; slides = false; inside = nil; for (n, w) in tabs.enumerated() { w.isHidden = n != i; w.setAllMediaPlaybackSuspended(n != i) {} }   // a tab you left goes quiet
        sized()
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
    func copy(now: Double, slow: Bool = false) {
        let wait: Double = slow ? 0.5 : live ? 1.0 / 60 : now - used < 2 ? 1.0 / 30 : 1.0 / 15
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
    /// one small picture of the page for your tabs
    private func portrait(_ w: WKWebView) {
        let c = WKSnapshotConfiguration(); c.afterScreenUpdates = false; c.snapshotWidth = NSNumber(value: 560 / Double(max(1, w.traitCollection.displayScale))); w.takeSnapshot(with: c) { [weak self, weak w] i, _ in if let i, let w { self?.shots[ObjectIdentifier(w)] = i } }
    }
    private func run(_ js: String) { web.evaluateJavaScript(js, completionHandler: nil) }
    /// into whichever part of the page you last touched
    private func runInside(_ js: String) { if let f = inside { web.evaluateJavaScript(js + ";0", in: f, in: .page) { _ in } } else { run(js) } }
    func tap(_ u: V2) {
        used = CACurrentMediaTime(); inside = nil; ahead = V2(0, 0); let w = web
        // Boxes you type in are chosen quietly, so the phone's own keyboard and zoom stay out of it. Everything else gets a real touch, since video and games don't trust anything less
        w.evaluateJavaScript("(()=>{const e=document.elementFromPoint(\(u.x)*innerWidth,\(u.y)*innerHeight);return !!e&&!!e.closest('input,textarea,select,label,[contenteditable=\"\"],[contenteditable=true]')})()") { [weak self] v, _ in
            guard let self, w === self.web else { return }
            if v as? Bool != true, RealTap(w, CGPoint(x: CGFloat(u.x) * w.bounds.width, y: CGFloat(u.y) * w.bounds.height)) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.lookForField(w) }; DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.looksLikeSignIn(w) } } else { self.script(u) }
        }
    }
    /// did that touch land in a box you can type in, here or in a page inside the page
    private func lookForField(_ w: WKWebView) {
        let s = w.scrollView; if s.zoomScale > s.minimumZoomScale * 1.02 { s.setZoomScale(s.minimumZoomScale, animated: false) }   // the phone zooms in on boxes by itself
        let js = "(()=>{const e=document.activeElement;if(!e||!document.hasFocus())return e&&e.tagName==='IFRAME'?'in':'';return e.tagName==='IFRAME'?'in':e.isContentEditable||e.tagName==='TEXTAREA'||e.tagName==='INPUT'&&!/^(checkbox|radio|button|submit|range|file|color|image|reset)$/.test(e.type)?'field':''})()"
        w.evaluateJavaScript(js) { [weak self] v, _ in
            guard let self, w === self.web, let r = v as? String else { return }; if r == "field" { self.onField?(); return }; guard r == "in" else { return }
            for (f, _) in (self.frames[ObjectIdentifier(w)] ?? []).suffix(24) { w.evaluateJavaScript(js, in: f, in: .page) { [weak self] x in if let self, w === self.web, case .success(let v) = x, v as? String == "field" { self.inside = f; self.onField?() } } }
        }
    }
    private func script(_ u: V2) { press("\(u.x)*innerWidth", "\(u.y)*innerHeight", nil, 0) }
    /// Presses what's there. When that's a page inside the page, goes in and presses there, which is how most sign-in buttons work.
    private func press(_ x: String, _ y: String, _ f: WKFrameInfo?, _ deep: Int) {
        let w = web, js = """
        (()=>{let x=\(x),y=\(y),e=document.elementFromPoint(x,y);while(e&&e.tagName==='IFRAME'){const r=e.getBoundingClientRect();x-=r.left;y-=r.top;let n=null;try{n=e.contentDocument.elementFromPoint(x,y)}catch(_){}if(!n)return ['in',e.src||'',x,y];e=n}if(!e)return ['none'];
        const o={bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y,view:window,pointerId:1,isPrimary:true,pointerType:'mouse',button:0};
        for(const [t,b] of [['pointerdown',1],['mousedown',1],['pointerup',0],['mouseup',0]])e.dispatchEvent(new (t[0]==='p'?PointerEvent:MouseEvent)(t,{...o,buttons:b}));
        const l=e.closest('label'),f=e.closest('input,textarea,select,[contenteditable=""],[contenteditable=true]')||(l&&l.control);if(f&&f.tagName==='SELECT'){window.__ovMenu&&__ovMenu(f);return ['none']}if(f&&window.__ovDate)__ovDate(f);if(f)f.focus();e.click?e.click():e.dispatchEvent(new MouseEvent('click',o));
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
        if m.name == "login" { sawLogin(m); return }
        if m.body as? String == "file" { onNote?("iphone.and.arrow.forward", "Pick files with your phone in your hand", "Press the three dots, then the person."); return }
        guard !m.frameInfo.isMainFrame, let w = m.webView, let s = m.body as? String, let u = URL(string: s) else { return }
        frames[ObjectIdentifier(w), default: []].append((m.frameInfo, u)); if frames[ObjectIdentifier(w)]!.count > 80 { frames[ObjectIdentifier(w)]!.removeFirst(30) }
    }
    /// Only looks at whether a password box is showing.
    private func looksLikeSignIn(_ w: WKWebView) {
        guard w === web, !home, let u = w.url else { return }
        let h = u.host ?? "", known = ["accounts.google.com", "appleid.apple.com", "login.live.com", "login.microsoftonline.com"].contains(h)
        w.evaluateJavaScript("[...document.querySelectorAll('input[type=password],input[autocomplete~=one-time-code]')].some(e=>{const r=e.getBoundingClientRect();return r.width>40&&r.height>10&&getComputedStyle(e).visibility!=='hidden'})") { [weak self] v, _ in
            guard let self, w === self.web else { return }; let box = v as? Bool == true
            if let f = self.filling, f.0 == self.loginHost, CACurrentMediaTime() < f.2, box { self.fill(f.1); return }
            if !box, self.fresh != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.offerToKeep() } }
            self.onSignIn?(known || box, self.address, false)
        }
    }
    // MARK: scrolling
    /// still to go, where you're scrolling, and what's under it
    private var ahead = V2(0, 0), where1 = V2(0.5, 0.5), mover: UIScrollView?, dragging3D = false, scrolledAt = -10.0
    /// Moves the page itself, the way a finger does. Each bit is eased in over a few pictures, so it stays smooth even though your hands are read less often than the screen is drawn
    func scroll(_ d: V2, at u: V2) {
        let t = CACurrentMediaTime(); used = t
        if t - scrolledAt > 0.25 {
            where1 = u; mover = nil; dragging3D = false; ahead = V2(0, 0); let w = web
            w.evaluateJavaScript("(()=>{const e=document.elementFromPoint(\(u.x)*innerWidth,\(u.y)*innerHeight);return !!e&&e.tagName==='CANVAS'})()") { [weak self] v, _ in if let self, w === self.web { self.dragging3D = v as? Bool == true } }
        }
        scrolledAt = t; ahead += d
    }
    /// the part of the page under your dot that can move that way: a list inside the page, or the page
    private func scroller(_ d: V2) -> UIScrollView? {
        let w = web, b = w.bounds; var v: UIView? = w.hitTest(CGPoint(x: CGFloat(where1.x) * b.width, y: CGFloat(where1.y) * b.height), with: nil); let up = abs(d.y) >= abs(d.x)
        while let q = v, q !== w { if let s = q as? UIScrollView, s !== w.scrollView, s.isScrollEnabled, up ? s.contentSize.height > s.bounds.height + 4 : s.contentSize.width > s.bounds.width + 4 { return s }; v = q.superview }
        return w.scrollView
    }
    func step(_ dt: Float) {
        guard abs(ahead.x) + abs(ahead.y) > 0.00002 else { ahead = V2(0, 0); return }
        let d = ahead * (1 - expf(-dt * 24)), b = web.bounds; ahead = ahead - d
        if dragging3D { drag3D(d); return }
        if mover == nil { mover = scroller(ahead) }; guard let m = mover else { return }
        let o = m.contentOffset, i = m.adjustedContentInset, x = max(-i.left, min(o.x + CGFloat(d.x) * b.width, max(-i.left, m.contentSize.width - m.bounds.width + i.right))), y = max(-i.top, min(o.y + CGFloat(d.y) * b.height, max(-i.top, m.contentSize.height - m.bounds.height + i.bottom)))
        if x != o.x || y != o.y { m.contentOffset = CGPoint(x: x, y: y) }
        slides = m === web.scrollView; total += Float((y - o.y) / max(1, b.height))
    }
    /// a 3D page gets a real drag
    private func drag3D(_ d: V2) {
        run("""
        (()=>{const X=\(where1.x)*innerWidth,Y=\(where1.y)*innerHeight,c=document.elementFromPoint(X,Y);if(c&&c.tagName==='CANVAS'){const w=window,s=(t,b)=>{const o={bubbles:true,cancelable:true,composed:true,clientX:w.__ox,clientY:w.__oy,movementX:\(-d.x)*innerWidth,movementY:\(-d.y)*innerHeight,view:w,pointerId:1,isPrimary:true,pointerType:'mouse',button:t==='move'?-1:0,buttons:b};c.dispatchEvent(new PointerEvent('pointer'+t,o));c.dispatchEvent(new MouseEvent('mouse'+t,{...o,button:0}))};
        if(!w.__od){w.__od=1;w.__ox=X;w.__oy=Y;s('down',1)}w.__ox-=\(d.x)*innerWidth;w.__oy-=\(d.y)*innerHeight;s('move',1);clearTimeout(w.__ot);w.__ot=setTimeout(()=>{w.__od=0;s('up',0)},160)}})()
        """)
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
        // the Claude page may use the microphone. Any other page has to ask, in a window you can see. The camera is busy showing your room
        if type == .microphone, origin.host == "claude.ai" || origin.host.hasSuffix(".claude.ai") { decisionHandler(.grant); return }
        guard type == .microphone, let onAsk else { onNote?("video.slash", "Pages can't use the camera here", "It's showing you your room."); decisionHandler(.deny); return }
        onAsk("Let \(Browser.plain(origin.host)) hear you?", "It wants to use the microphone.", "Allow", "Don't allow") { decisionHandler($0 ? .grant : .deny) }
    }
    private static func plain(_ h: String) -> String { h.hasPrefix("www.") ? String(h.dropFirst(4)) : h }
    // pages that ask "are you sure". Without these, buttons like delete or leave did nothing at all
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        guard w === web, let onAsk else { completionHandler(); return }; onAsk(Browser.plain(f.securityOrigin.host), m, "OK", nil) { _ in completionHandler() }
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        guard w === web, let onAsk else { completionHandler(false); return }; onAsk(Browser.plain(f.securityOrigin.host), m, "OK", "Cancel") { completionHandler($0) }
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        remember(); onChange?(); if w === web { holdPad(held) }; looksLikeSignIn(w); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self, weak w] in if let self, let w, w === self.web { self.portrait(w) } }
        if let h = w.url?.host { w.evaluateJavaScript("(()=>{const l=[...document.querySelectorAll('link[rel~=apple-touch-icon],link[rel~=apple-touch-icon-precomposed]')];l.sort((a,b)=>(parseInt(b.sizes)||0)-(parseInt(a.sizes)||0));return l[0]?l[0].href:''})()") { v, _ in if let u = v as? String, !u.isEmpty { Pics.all.learn(h, u) } } }
         DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.looksLikeSignIn(w) }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let c = (e as NSError).code; if w === web, c != NSURLErrorCancelled, c != 102 { 
            let u = (e as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? w.url, h = Browser.plainHost(u); onFail?(h, e.localizedDescription)
            // a new tab would stay blank, so it says what happened and lets you try again
            if w.backForwardList.currentItem == nil, let u { func safe(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "\"", with: "&quot;") }
                w.loadHTMLString("<meta name=viewport content='width=device-width'><body style='margin:0;height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;font:22px -apple-system;background:#f4f5f7;color:#111'><div style='font-size:34px;font-weight:600'>\(safe(h)) didn't open</div><div style='margin:14px 40px 34px;color:#555;text-align:center'>\(safe(e.localizedDescription))</div><a href=\"\(safe(u.absoluteString))\" style='background:#111;color:#fff;text-decoration:none;padding:16px 34px;border-radius:30px'>Try again</a>", baseURL: nil) }
        }
    }
    /// the phone ran short of memory and dropped the page, so bring it back
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        let t = CACurrentMediaTime(); crashes = crashes.filter { t - $0 < 90 } + [t]
        if w !== web { if let i = tabs.firstIndex(where: { $0 === w }) { close(i) }; return }   // one you weren't looking at just closes, and the start page still lists it
        if crashes.count > 2 { home = true; onChange?(); onFail?(address, "It needs more memory than this phone can give it."); return }; w.reload()
    }
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let u = a.request.url, s = u?.scheme?.lowercased() ?? ""
        // stays in this browser, and never jumps out to another app
        guard ["http", "https", "about", "blob", "data"].contains(s) else { if a.targetFrame?.isMainFrame != false, CACurrentMediaTime() - used < 2.5 { onNote?("arrow.up.forward.app", "That link opens another app", "Overlay keeps you here instead.") }; decisionHandler(.cancel); return }
        if a.shouldPerformDownload { decisionHandler(.download); return }
        if a.targetFrame?.isMainFrame == true, s.hasPrefix("http") {
            // some sites want to be told this is a computer, also when you got there from a link
            let want = Browser.wants(u), get = a.request.httpMethod == "GET"
            if get, a.navigationType != .backForward, w.customUserAgent != want { decisionHandler(.cancel); w.customUserAgent = want; w.load(a.request); return }
            if get, a.navigationType == .linkActivated, s == "https", Browser.plainHost(u) != Browser.plainHost(w.url) { decisionHandler(.cancel); w.load(a.request); return }
        }
        decisionHandler(Browser.stay)
    }
    /// allowed, but never handed to another app
    private static let stay = WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow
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
    func download(_ d: WKDownload, didFailWithError e: Error, resumeData: Data?) { saving[ObjectIdentifier(d)] = nil; onNote?("arrow.down.circle", "The download stopped", e.localizedDescription) }
    func downloadDidFinish(_ d: WKDownload) { if let u = saving.removeValue(forKey: ObjectIdentifier(d)) { onFile?(u) } }
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { frames[ObjectIdentifier(w)] = []; if w === web { inside = nil; sized() }; onChange?() }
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
