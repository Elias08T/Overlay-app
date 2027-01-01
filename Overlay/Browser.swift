import WebKit
import Metal

/// A real web browser. It lives behind the 3D picture, and its page is copied onto a floating window.
@MainActor final class Browser: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let web: WKWebView
    private let canvas: Canvas
    private var busy = false, last = 0.0
    var onChange: (() -> Void)?, onFile: ((URL) -> Void)?
    private var saving: [ObjectIdentifier: URL] = [:]
    var texture: MTLTexture? { canvas.texture }
    static let size = CGSize(width: 1180, height: 700)
    static let start: [(String, String, String)] = [("YouTube", "play.rectangle", "https://m.youtube.com"), ("Google", "magnifyingglass", "https://www.google.com"), ("Gmail", "envelope", "https://mail.google.com"), ("Calendar", "calendar", "https://calendar.google.com"), ("Docs", "doc.text", "https://docs.google.com"), ("Notion", "square.grid.2x2", "https://www.notion.so"), ("GitHub", "chevron.left.forwardslash.chevron.right", "https://github.com"), ("Discord", "bubble.left.and.bubble.right", "https://discord.com/app"), ("Instagram", "camera", "https://www.instagram.com")]

    init(device: MTLDevice, queue: MTLCommandQueue) {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.defaultWebpagePreferences.preferredContentMode = .desktop
        web = WKWebView(frame: CGRect(origin: .zero, size: Browser.size), configuration: c)
        canvas = Canvas(device: device, queue: queue)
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
    /// copies the page to the window, as often as it can without slowing the picture
    func copy(now: Double) {
        guard !busy, web.url != nil, now - last > 1 / 20 else { return }
        busy = true; last = now
        let c = WKSnapshotConfiguration(); c.afterScreenUpdates = false
        c.snapshotWidth = NSNumber(value: 800)
        web.takeSnapshot(with: c) { [weak self] i, _ in
            guard let self else { return }
            self.busy = false
            guard let i else { return }
            self.canvas.draw(width: 1600, height: Int(1600 * i.size.height / max(1, i.size.width))) { _ in i.draw(in: CGRect(x: 0, y: 0, width: self.canvas.width, height: self.canvas.height)) }
        }
    }
    private func run(_ js: String) { web.evaluateJavaScript(js, completionHandler: nil) }
    func tap(_ u: V2) {
        let x = Double(u.x), y = Double(u.y)
        run("""
        (()=>{const x=\(x)*innerWidth,y=\(y)*innerHeight;let e=document.elementFromPoint(x,y);while(e&&e.tagName==='IFRAME'){try{const r=e.getBoundingClientRect(),n=e.contentDocument.elementFromPoint(x-r.left,y-r.top);if(!n)break;e=n}catch(_){break}}if(!e)return;
        const o={bubbles:true,cancelable:true,composed:true,clientX:x,clientY:y,view:window,pointerId:1,isPrimary:true,button:0};
        for(const [t,b] of [['pointerdown',1],['mousedown',1],['pointerup',0],['mouseup',0]])e.dispatchEvent(new (t[0]==='p'?PointerEvent:MouseEvent)(t,{...o,buttons:b}));
        const f=e.closest('input,textarea,select,[contenteditable=""],[contenteditable=true]');if(f)f.focus();e.click?e.click():e.dispatchEvent(new MouseEvent('click',o))})()
        """)
    }
    func scroll(_ d: V2, at u: V2) {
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
    func webView(_ w: WKWebView, didCommit n: WKNavigation!) { onChange?() }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { if let u = a.request.url, u.scheme == "https" { w.load(URLRequest(url: u)) }; return nil }
}
