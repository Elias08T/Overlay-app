import WebKit
import Metal

/// A real web browser. It lives behind the 3D picture, and its page is copied onto a floating window.
@MainActor final class Browser: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let web: WKWebView
    private let page: PageCopy
    private var busy = false, last = 0.0
    var onChange: (() -> Void)?, onFile: ((URL) -> Void)?
    private var saving: [ObjectIdentifier: URL] = [:]
    private(set) var texture: MTLTexture?
    /// when you last touched the page, so it's copied quickly while you use it and gently while you read
    private var used = 0.0
    /// games and video need every picture
    var live = false
    static let size = CGSize(width: 1180, height: 700)
    static let start: [(String, String, String)] = [("YouTube", "play.rectangle", "https://m.youtube.com"), ("Google", "magnifyingglass", "https://www.google.com"), ("Gmail", "envelope", "https://mail.google.com"), ("Calendar", "calendar", "https://calendar.google.com"), ("Docs", "doc.text", "https://docs.google.com"), ("Notion", "square.grid.2x2", "https://www.notion.so"), ("GitHub", "chevron.left.forwardslash.chevron.right", "https://github.com"), ("Discord", "bubble.left.and.bubble.right", "https://discord.com/app"), ("Instagram", "camera", "https://www.instagram.com")]

    init(device: MTLDevice, queue: MTLCommandQueue) {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.defaultWebpagePreferences.preferredContentMode = .desktop
        web = WKWebView(frame: CGRect(origin: .zero, size: Browser.size), configuration: c)
        page = PageCopy(device: device, queue: queue)
        super.init()
        web.navigationDelegate = self; web.uiDelegate = self
        web.customUserAgent = "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    }
    var address: String { web.url?.host?.replacingOccurrences(of: "www.", with: "") ?? "" }
    func go(_ t: String) {
        let t = t.trimmingCharacters(in: .whitespacesAndNewlines); if t.isEmpty { return }
        var u = URL(string: t)
        if u?.scheme == nil {
            if t.contains("."), !t.contains(" ") { u = URL(string: "https://" + t) } else {
                var q = URLComponents(string: "https://www.google.com/search")!; q.queryItems = [URLQueryItem(name: "q", value: t)]; u = q.url
            }
        }
        if let u { web.load(URLRequest(url: u)) }
    }
    /// Copies the page to the window. Only the snapshot itself happens here. The rest is done off to the side, so your hands stay smooth.
    func copy(now: Double) {
        let wait: Double = live ? 1.0 / 60 : now - used < 2 ? 1.0 / 30 : 1.0 / 15
        guard !busy, web.url != nil, now - last > wait else { return }
        busy = true; last = now
        let c = WKSnapshotConfiguration(); c.afterScreenUpdates = false
        c.snapshotWidth = NSNumber(value: 1600 / Double(max(1, web.traitCollection.displayScale)))
        web.takeSnapshot(with: c) { [weak self] i, _ in
            guard let self, let g = i?.cgImage else { self?.busy = false; return }
            self.page.copy(g) { t in DispatchQueue.main.async { if let t { self.texture = t }; self.busy = false } }
        }
    }
    private func run(_ js: String) { web.evaluateJavaScript(js, completionHandler: nil) }
    func tap(_ u: V2) {
        let x = Double(u.x), y = Double(u.y); used = CACurrentMediaTime()
        run("""
        (()=>{const x=\(x)*innerWidth,y=\(y)*innerHeight;let e=document.elementFromPoint(x,y);while(e&&e.tagName==='IFRAME'){try{const r=e.getBoundingClientRect(),n=e.contentDocument.elementFromPoint(x-r.left,y-r.top);if(!n)break;e=n}catch(_){break}}if(!e)return;
        const o={bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y,view:window,pointerId:1,isPrimary:true,button:0};
        for(const [t,b] of [['pointerdown',1],['mousedown',1],['pointerup',0],['mouseup',0]])e.dispatchEvent(new (t[0]==='p'?PointerEvent:MouseEvent)(t,{...o,buttons:b}));
        const f=e.closest('input,textarea,select,[contenteditable=""],[contenteditable=true]');if(f)f.focus();e.click?e.click():e.dispatchEvent(new MouseEvent('click',o))})()
        """)
    }
    func scroll(_ d: V2, at u: V2) {
        used = CACurrentMediaTime()
        // a 3D page gets a real drag, any other page scrolls
        run("""
        (()=>{const X=\(u.x)*innerWidth,Y=\(u.y)*innerHeight,c=document.elementFromPoint(X,Y);if(c&&c.tagName==='CANVAS'){const w=window,s=(t,b)=>{const o={bubbles:true,cancelable:true,composed:true,clientX:w.__ox,clientY:w.__oy,movementX:\(-d.x)*innerWidth,movementY:\(-d.y)*innerHeight,view:w,pointerId:1,isPrimary:true,pointerType:'mouse',button:t==='move'?-1:0,buttons:b};c.dispatchEvent(new PointerEvent('pointer'+t,o));c.dispatchEvent(new MouseEvent('mouse'+t,{...o,button:0}))};
        if(!w.__od){w.__od=1;w.__ox=X;w.__oy=Y;s('down',1)}w.__ox-=\(d.x)*innerWidth;w.__oy-=\(d.y)*innerHeight;s('move',1);clearTimeout(w.__ot);w.__ot=setTimeout(()=>{w.__od=0;s('up',0)},160);return true}return false})()
        """)
        run("(()=>{let e=document.elementFromPoint(\(u.x)*innerWidth,\(u.y)*innerHeight);if(e&&e.tagName==='CANVAS')return;while(e&&!(e.scrollHeight>e.clientHeight+4&&/auto|scroll/.test(getComputedStyle(e).overflowY)))e=e.parentElement;(e||window).scrollBy(\(d.x)*innerWidth,\(d.y)*innerHeight)})()")
    }
    func type(_ t: String) {
        guard let d = try? JSONSerialization.data(withJSONObject: [t]), let j = String(data: d, encoding: .utf8) else { return }
        run("""
        (()=>{const t=\(j)[0],a=document.activeElement;if(a&&(a.isContentEditable||/^(INPUT|TEXTAREA)$/.test(a.tagName))){document.execCommand('insertText',false,t);return}
        const c=document.querySelector('canvas')||document.body,k={key:t,code:t===' '?'Space':/^[a-z]$/i.test(t)?'Key'+t.toUpperCase():t,keyCode:t.toUpperCase().charCodeAt(0),bubbles:true,cancelable:true};c.dispatchEvent(new KeyboardEvent('keydown',k));setTimeout(()=>c.dispatchEvent(new KeyboardEvent('keyup',k)),140)})()
        """)
    }
    func erase() { run("document.execCommand('delete')") }
    func enter() {
        run("(()=>{const e=document.activeElement;if(!e)return;const o={key:'Enter',code:'Enter',keyCode:13,which:13,bubbles:true,cancelable:true};const go=e.dispatchEvent(new KeyboardEvent('keydown',o));e.dispatchEvent(new KeyboardEvent('keyup',o));if(!go)return;if(e.tagName==='TEXTAREA'||e.isContentEditable)document.execCommand('insertText',false,'\\n');else if(e.form)(e.form.requestSubmit?e.form.requestSubmit():e.form.submit())})()")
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
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { onChange?() }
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
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { let h = w.url?.host ?? ""; live = ["youtube.com", "xbox.com", "geforcenow.com", "luna.amazon.com", "twitch.tv", "netflix.com"].contains { h.hasSuffix($0) }; onChange?() }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { if let u = a.request.url, u.scheme == "https" { w.load(URLRequest(url: u)) }; return nil }
}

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
