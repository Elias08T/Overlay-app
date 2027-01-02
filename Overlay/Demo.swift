#if targetEnvironment(simulator)
import UIKit
import simd

/// Only for checking the app without a phone. A picture stands in for the camera, and pretend hands play through the real code.
extension Stage {
    func demo() {
        let env = ProcessInfo.processInfo.environment, scene = env["OVERLAY_SCENE"] ?? "windows"
        guard let path = env["OVERLAY_ROOM"], let px = Stage.pixels(path, 1920, 1440) else { return }
        let wall = Wall(id: UUID(), place: M4(V4(1, 0, 0, 0), V4(0, 0, 1, 0), V4(0, -1, 0, 0), V4(0, 0, -2.6, 1)), center: V3(0, 0, 0), half: V2(4, 3), turn: 0, ceiling: false)
        _ = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { print(scene, Int(CACurrentMediaTime()), "fps", Int(self?.fps ?? 0)); fflush(stdout) } }
        let grains = scene.hasPrefix("noisy") ? (1...5).compactMap { Stage.pixels(path, 1920, 1440, grain: 14, seed: UInt64($0)) } : []
        let t0 = CACurrentMediaTime(); var step = 0, hand: (V3, Bool, Bool)?
        _ = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated {
            guard let self else { return }
            let now = CACurrentMediaTime(), t = now - t0
            let sway = scene == "drift", h = M4(simd_quatf(angle: Float(sin(t * (sway ? 2.2 : 0.7))) * (sway ? 0.22 : 0.003), axis: simd_normalize(V3(sway ? 0.4 : 0, 1, 0))))
            self.camera.feed(Shot(pixels: grains.isEmpty ? px : grains[Int(t * 30) % grains.count], lens: V4(0.72, 0.96, 0.5, 0.5), aspect: 4 / 3, head: h, time: now, wide: false, depth: nil), [wall])
            func at(_ n: Int, _ s: Double, _ go: () -> Void) { if step == n, t > s { step += 1; go() } }
            at(0, 1.2) { self.split = scene != "flat"; self.sheet.isHidden = self.split; self.demoClear(); self.demoScene(scene); if let f = self.demoHand(scene) { hand = f } }
            if scene.hasPrefix("hello"), step > 0 { if self.ink == nil { self.ink = Ink5.texture(self.gfx.device) }; UserDefaults.standard.set(true, forKey: "setupDone"); self.helloFrom = M4(at: V3(0, 0, 0)); self.helloAt = now - (scene == "hello1" ? 0.8 : 1.4) }
            if scene.hasPrefix("unfold"), step > 0 { self.by["home"]!.unfoldAt = now - (scene == "unfold1" ? 0.34 : 0.52); self.by["home"]!.pop = 1 }
            at(1, 4) { self.redrawAll() }
            if let q = hand { let d = simd_normalize(q.0 + V3(sinf(Float(t) * 9), cosf(Float(t) * 7), 0) * 0.0006); self.gotHandsDemo(d, q.1, q.2, now) }
        } }
    }
    /// a live video call from this page to itself, to see that streamed pictures reach the window
    private static let loop = """
    <body style="margin:0;background:#123;color:#fff;font:28px sans-serif"><div id=t>starting</div><video id=a autoplay muted playsinline style="width:48%"></video> <video id=b autoplay muted playsinline style="width:48%"></video><script>
    const c=document.createElement('canvas');c.width=1280;c.height=720;const g=c.getContext('2d');let n=0;setInterval(()=>{n++;g.fillStyle='hsl('+n%360+',80%,50%)';g.fillRect(0,0,1280,720);g.fillStyle='#fff';g.font='200px sans-serif';g.fillText(n,300,430)},33);
    const s=c.captureStream(30);a.srcObject=s;const p=new RTCPeerConnection(),q=new RTCPeerConnection();let st='';p.onicecandidate=e=>q.addIceCandidate(e.candidate);q.onicecandidate=e=>p.addIceCandidate(e.candidate);q.ontrack=e=>{b.srcObject=e.streams[0]};q.onconnectionstatechange=()=>st=q.connectionState;s.getTracks().forEach(t=>p.addTrack(t,s));
    (async()=>{await p.setLocalDescription(await p.createOffer());await q.setRemoteDescription(p.localDescription);await q.setLocalDescription(await q.createAnswer());await p.setRemoteDescription(q.localDescription)})().catch(e=>st=''+e);
    setInterval(()=>t.textContent='left: direct '+a.videoWidth+'  right: streamed '+b.videoWidth+' '+st+' standalone '+navigator.standalone,500)</script></body>
    """
    private func demoClear() { quiet = true; helloAt = nil; for p in panels where p.open && !p.isDock { show(p.id, false) }; quiet = false }
    private func demoScene(_ s: String) {
        set = Settings(); mode = 0; sky.read(); tunes.read(ask: false)
        note = "Ideas for the desk\nWrite the opening paragraph"
        if s.hasPrefix("go-") { set.air = false; visit(String(s.dropFirst(3))); return }
        switch s {
        case "controls": show("notes", true); toggleCenter()
        case "controls2": gfxFilm(); show("film", true); player.pause(); toggleCenter()
        case "web": browser.open("https://en.wikipedia.org/wiki/Saturn"); show("web", true)
        case "home", "unfold1", "unfold2": show("home", true)
        case "hello1", "hello2": break
        case "school": mode = 1; show("home", true)
        case "gaming": mode = 2; show("home", true)
        case "dimhome": set.font = 2; set.textColor = 9; show("home", true)
        case "apps": homePage = 0; show("apps", true)
        case "icons": homePage = 4; show("apps", true)
        case "iconclear": set.iconStyle = 2; homePage = 0; show("apps", true)
        case "widgets": for w in ["wclock", "wweather", "wnext", "wmusic", "wpower"] { show(w, true) }; by["wweather"]!.w = 0.36; by["wclock"]!.w = 0.26; by["wclock"]!.h = 0.26; redrawAll()
        case "deskwidget": show("wlaptop", true); show("wweb", true); redrawAll()
        case "widgetroom": homePage = 3; show("apps", true); redrawAll()
        case "places": show("places", true)
        case "reach1": set.reach = 0; visit("lake"); show("notes", true)
        case "reach2": set.reach = 1; visit("milkyway")
        case "worldweb": visit("summit"); browser.open("https://en.wikipedia.org/wiki/Saturn"); show("web", true)
        case "island": timerEnds = CACurrentMediaTime() + 300; show("home", true)
        case "people": show("notes", true); openApp("notes"); _ = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.peopleTwice = true; self?.sawPeople([(V3(0, 0, -1), 0.2, 0.3)]) } }
        case "two": show("notes", true); show("web", true); show("clock", true); show("music", true); openApp("web")
        case "lamp": show("home", true); set.dimRoom = 7; gfx.dimmer = 0.37; show("lamp0", true); show("lamp1", true)
        case "tools": by["tools"]!.open = true; by["tools"]!.pos = V3(0, 0, -1); by["tools"]!.shownPos = V3(0, 0, -1); by["tools"]!.repaint(set)
        case "orb": show("notes", true); captions = true; orbLevel = 0.6
        case "gears": show("fit", true)
        case "gears1": show("fit", true); _ = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.by["fit"]!.openedAt = CACurrentMediaTime() - 0.3; self?.by["fit"]!.stale = true } }
        case "glass": show("fit", true); page = 1
        case "picture": show("fit", true); page = 2
        case "streams": watchTab = 1; show("watch", true)
        case "grid": gridSince = CACurrentMediaTime()
        case "pill": show("home", true)
        case "tap": browser.home = false; show("web", true); browser.web.loadHTMLString("<meta name=viewport content='width=device-width'><body style='margin:0;background:#163;color:#fff;font:40px sans-serif' onclick=\"n++;d.textContent='clicks '+n+' real '+event.isTrusted+' active '+(navigator.userActivation?navigator.userActivation.isActive:'?')\"><div id=d style='padding:60px'>no click yet</div><script>n=0</script>", baseURL: URL(string: "https://www.xbox.com/play")); DispatchQueue.main.asyncAfter(deadline: .now() + 4) { print("live", self.browser.live, "direct", self.direct); print("RealTap", RealTap(self.browser.web, CGPoint(x: 500, y: 300))) }; DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.browser.web.evaluateJavaScript("d.textContent") { v, _ in print("TAP RESULT", v as Any); fflush(stdout) } }
        case "menu": browser.home = false; show("web", true); browser.web.loadHTMLString("<body style='margin:0;padding:60px;font:30px sans-serif;background:#eef'><select id=s style='font-size:26px' onchange='t.textContent=this.value'><option>Apple<option>Banana<option>Cherry<option>Melon</select><p id=t>none</p><input type=date id=d style='font-size:26px'><p><button onclick='t.textContent=confirm(\"Delete this page?\")' style='font-size:26px'>Ask</button>", baseURL: URL(string: "https://example.com"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.browser.tap(V2(0.11, 0.15)) }
        case "logins": _ = Vault.keep("github.com", "someone@example.com", "not a real one"); print("KEPT", Vault.users("github.com"), Vault.secret("github.com", "someone@example.com") == "not a real one"); browser.open("https://github.com/login"); show("web", true); DispatchQueue.main.asyncAfter(deadline: .now() + 12) { self.askToSignIn(self.browser) }
        case "filled": print("KEPT", Vault.keep("github.com", "someone@example.com", "not a real one")); browser.open("https://github.com/login"); show("web", true); DispatchQueue.main.asyncAfter(deadline: .now() + 12) { self.show("signin", false); self.browser.fill("someone@example.com") }
        case "ask": ask("github.com", "Are you sure you want to delete this? You can't get it back once it's gone.", "OK", "Cancel") { _ in }
        case "fail": browser.open("https://nothing-here.invalid"); show("web", true)
        case "pick": browser.home = false; show("web", true); browser.web.loadHTMLString("<body style='margin:0;padding:60px;font:30px sans-serif'><select style='font-size:26px' onchange='t.textContent=\"picked \"+this.value'><option>Apple<option>Banana<option>Cherry</select><p id=t>none</p>", baseURL: URL(string: "https://example.com"))
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.browser.tap(V2(0.11, 0.15)) }; DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.browser.tap(V2(0.14, 0.42)) }
        case "drift": browser.home = false; show("web", true); browser.web.loadHTMLString("<body style='margin:0;background:#fff'><div style='position:fixed;inset:0;border:14px solid #06f'></div>", baseURL: URL(string: "https://example.com"))
        case "over": browser.open("https://en.wikipedia.org/wiki/Saturn"); show("web", true); show("keys", true); DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.toggleCenter() }
        case "scroll": browser.open("https://en.wikipedia.org/wiki/Saturn"); show("web", true); DispatchQueue.main.asyncAfter(deadline: .now() + 7) { var n = 0; _ = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { t in MainActor.assumeIsolated { n += 1; self.browser.scroll(V2(0, 0.012), at: V2(0.4, 0.5)); if n % 60 == 0 { print("SCROLL", self.browser.web.scrollView.contentOffset.y, "fps", Int(self.fps)); fflush(stdout) }; if n > 400 { t.invalidate() } } } }
        case "field": browser.open("https://www.google.com"); show("web", true); _ = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { n in print("KEYBOARD", n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as Any); fflush(stdout) }; DispatchQueue.main.asyncAfter(deadline: .now() + 7) { print("REAL", RealTap(self.browser.web, CGPoint(x: 590, y: 300))); self.browser.web.evaluateJavaScript("document.querySelector('textarea,input[type=text]').getBoundingClientRect().top/innerHeight+0.02") { v, _ in print("box at", v as Any); self.browser.tap(V2(0.5, Float(v as? Double ?? 0.4))) } }; DispatchQueue.main.asyncAfter(deadline: .now() + 9) { self.browser.type("saturn rings"); print("zoom", self.browser.web.scrollView.zoomScale, self.browser.web.scrollView.contentOffset) }
        case "stream": browser.home = false; show("web", true); browser.web.loadHTMLString("<body style='margin:0;background:#111;color:#fff;font:30px sans-serif'><video id=v src='https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8' autoplay muted playsinline style='width:900px'></video><div id=t></div><script>v.onerror=()=>t.textContent='error '+v.error.code;setInterval(()=>{if(!v.error)t.textContent=v.currentTime.toFixed(1)+' '+v.videoWidth+' MS '+!!window.MediaSource+' MMS '+!!window.ManagedMediaSource+' dpr '+devicePixelRatio+' '+navigator.platform},300);setTimeout(()=>v.webkitEnterFullscreen(),9000)</script>", baseURL: URL(string: "https://example.com"))
        case "ytube": browser.open("https://m.youtube.com/watch?v=aqz-KE-bpKQ"); show("web", true); DispatchQueue.main.asyncAfter(deadline: .now() + 9) { self.browser.tap(V2(0.35, 0.35)) }
        case "snapchat": browser.open("https://web.snapchat.com"); show("web", true)
        case "pluto": browser.open("https://pluto.tv/us/live-tv"); show("web", true); DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.browser.web.evaluateJavaScript("[...document.querySelectorAll('video')].map(v=>[v.readyState,v.networkState,v.error&&v.error.code,v.currentTime|0,v.videoWidth,v.src.slice(0,60),v.paused].join()).join(' | ')+' tracks '+!!window.ManagedMediaSource+navigator.userAgent.slice(0,30)") { v, _ in self.banner("film", "video", v as? String ?? "none") } }
        case "tubi": browser.open("https://tubitv.com"); show("web", true)
        case "twitch": browser.open("https://www.twitch.tv/directory"); show("web", true)
        case "xbox": browser.open("https://www.xbox.com/play"); show("web", true)
        case "netflix": browser.open("https://www.netflix.com"); show("web", true)
        case "hulu": browser.open("https://www.hulu.com"); show("web", true)
        case "direct": browser.home = false; show("web", true); browser.web.loadHTMLString("<meta name=viewport content='width=device-width'><body style='margin:0;background:linear-gradient(120deg,#146,#a36);color:#fff;font:60px sans-serif'><div style='padding:80px'>Straight from the player<br>clear text to read</div><div style='position:fixed;inset:6px;border:4px solid #fff'></div>", baseURL: URL(string: "https://www.twitch.tv"))
        case "homeglow": Theme.all[2].apply(&set); show("home", true)
        case "homedesk": Theme.all[3].apply(&set); show("home", true)
        case "weather": show("weather", true)
        case "rain": setenv("OVERLAY_SKY", "65", 1); show("weather", true)
        case "sunny": setenv("OVERLAY_SKY", "1", 1); show("weather", true)
        case "music": show("music", true)
        case "watch": show("watch", true)
        case "films": watchTab = 2; show("watch", true)
        case "themes": show("fit", true); page = 0
        case "store": homePage = 2; show("apps", true)
        case "mine": homePage = 1; myApps = Array(WebApp.all.prefix(7)); show("apps", true)
        case "noisy": by["home"]!.open = false; set.steady = true
        case "noisyoff": by["home"]!.open = false; set.steady = false
        case "gfn": browser.open("https://play.geforcenow.com"); show("web", true)
        case "xbox": browser.open("https://www.xbox.com/play/games/fortnite/BT5P2X999VH2"); show("web", true)
        case "stream": browser.home = false; show("web", true); browser.web.loadHTMLString(Stage.loop, baseURL: URL(string: "https://example.com"))
        case "webstart": show("web", true)
        case "lake": set.place = 1; gfxFilm(); show("film", true); cinema()
        case "stars": set.place = 2; gfxFilm(); show("film", true); cinema()
        case "dimroom": set.place = 3; gfxFilm(); show("film", true); cinema()
        case "display": page = 2; show("fit", true)
        case "signin": browser.open("https://github.com/login"); show("web", true); askToSignIn(browser)
        case "flatsign": browser.open("https://github.com/login"); show("web", true); askToSignIn(browser); DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.beginSignIn() }
        case "settings": page = 1; show("fit", true)
        case "hands": page = 5; show("fit", true)
        case "setup": setupStep = 0; by["setup"]!.open = true; place(by["setup"]!); by["setup"]!.repaint(set)
        case "setup6": setupStep = 6; by["setup"]!.open = true; place(by["setup"]!); by["setup"]!.repaint(set)
        case "keys": show("notes", true); show("keys", true)
        case "play": show("play", true)
        case "lens": show("lens", true)
        case "comfort": page = 4; show("fit", true)
        case "game": startGame(); DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { self.game.score = 240; self.game.chain = 7; self.game.next = CACurrentMediaTime() + 99
            self.game.stars = [Star(yaw: -0.2, pitch: 0.02, dist: 2.2, pace: 0, kind: 0, spin: 1), Star(yaw: 0.16, pitch: -0.1, dist: 1.6, pace: 0, kind: 1, spin: 2, lit: 1), Star(yaw: 0.05, pitch: 0.06, dist: 3.2, pace: 0, kind: 2, spin: 3), Star(yaw: -0.06, pitch: -0.16, dist: 1.1, pace: 0, kind: 0, spin: 4)]; self.by["score"]!.repaint(self.set) }
        case "film": gfxFilm(); show("film", true); player.pause()
        case "cinema": set.place = 0; gfxFilm(); show("film", true); cinema()
        case "guide": show("guide", true)
        case "portal": show("portal", true)
        case "board": strokes = [Stroke(color: 0, width: 12, points: (0...40).map { V2(0.2 + Float($0) * 0.012, 0.45 + 0.1 * sinf(Float($0) * 0.35)) })]; show("board", true)
        case "wall": show("clock", true); toWall(by["clock"]!); show("notes", true)
        default: for w in ["notes", "clock", "planet"] { show(w, true) }
        }
    }
    /// a still standing in for a 3D video: each half is one eye's picture
    private func gfxFilm() {
        let c = CGContext(data: nil, width: 1920, height: 1080, bitsPerComponent: 8, bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for e in 0..<2 { let x = CGFloat(e) * 960; c.saveGState(); c.clip(to: CGRect(x: x, y: 0, width: 960, height: 1080))
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 0.98, green: 0.5, blue: 0.24, alpha: 1).cgColor, UIColor(red: 0.16, green: 0.1, blue: 0.42, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(g, start: CGPoint(x: 0, y: 200), end: CGPoint(x: 0, y: 1080), options: [.drawsBeforeStartLocation]); c.setFillColor(UIColor(red: 1, green: 0.88, blue: 0.6, alpha: 1).cgColor); c.fillEllipse(in: CGRect(x: x + 400, y: 330, width: 170, height: 340))
            c.setFillColor(UIColor(red: 0.07, green: 0.05, blue: 0.16, alpha: 1).cgColor); c.move(to: CGPoint(x: x, y: 0)); for i in 0...24 { c.addLine(to: CGPoint(x: x + CGFloat(i) * 40 + CGFloat(e) * 10, y: 250 + 120 * abs(sin(CGFloat(i) * 0.9)) * (1 + 0.3 * sin(CGFloat(i) * 2.3)))) }; c.addLine(to: CGPoint(x: x + 960, y: 0)); c.fillPath(); c.restoreGState() }
        film3D = 1; filmStill = c.makeImage().flatMap { gfx.texture(of: $0) }; by["film"]!.mediaAspect = 16 / 9
    }
    private func demoHand(_ s: String) -> (V3, Bool, Bool)? {
        func on(_ p: Panel, _ x: Float, _ y: Float) -> V3 { let k = p.id == "center" ? Float(1) : p.scale * set.windowSize / 10; return simd_normalize(M4(at: p.pos, facing: p.facing).move(V3(x * p.w * k, y * p.h * k, 0))) }
        switch s {
        case "controls", "controls2": return (on(by["center"]!, 0.13, 0.08), false, false)
        case "orb", "streams": return nil
        case "palm": return (simd_normalize(V3(0.12, -0.12, -1)), false, true)
        case "windows": return (simd_normalize(M4(at: by["notes"]!.pos, facing: by["notes"]!.facing).move(V3(0, -by["notes"]!.h * set.windowSize / 20 - 0.043, 0))), false, false)
        case "keys": return (on(by["keys"]!, 0.1, 0.1), false, false)
        default: return nil
        }
    }
    private func gotHandsDemo(_ d: V3, _ pinch: Bool, _ palm: Bool, _ now: Double) {
        let s = HandSample(dir: d, gap: pinch ? 0.12 : 0.9, size: 0.2, side: -1, face: palm ? 0.5 : -0.3, open: 1.7, thumbTo: [0.9, 0.9, 0.9, 0.9], tips: [d, d, d, d], nib: d, time: now)
        reader.onHands?([s], now)
    }
    static func pixels(_ path: String, _ w: Int, _ h: Int, grain: Float = 0, seed: UInt64 = 1) -> CVPixelBuffer? {
        guard let i = UIImage(contentsOfFile: path)?.cgImage else { return nil }
        var b: CVPixelBuffer?
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b)
        guard let b, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let k = max(CGFloat(w) / CGFloat(i.width), CGFloat(h) / CGFloat(i.height)), iw = CGFloat(i.width) * k, ih = CGFloat(i.height) * k
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: (CGFloat(w) - iw) / 2, y: (CGFloat(h) - ih) / 2, width: iw, height: ih))
        let s = c.data!.assumingMemoryBound(to: UInt8.self)
        CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
        let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)!.assumingMemoryBound(to: UInt8.self), yr = CVPixelBufferGetBytesPerRowOfPlane(b, 0)
        let u = CVPixelBufferGetBaseAddressOfPlane(b, 1)!.assumingMemoryBound(to: UInt8.self), ur = CVPixelBufferGetBytesPerRowOfPlane(b, 1)
        var sd = seed
        for j in 0..<h { for x in 0..<w {
            let q = s + (j * w + x) * 4, r = Float(q[0]), g = Float(q[1]), l = Float(q[2]), v = 0.2126 * r + 0.7152 * g + 0.0722 * l
            var n: Float = 0; if grain > 0 { for _ in 0..<3 { sd = sd &* 6364136223846793005 &+ 1442695040888963407; n += Float((sd >> 33) % 2000) / 1000 - 1 } }
            y[j * yr + x] = UInt8(clamp(v + n * grain, 0, 255))
            if j % 2 == 0, x % 2 == 0 { u[j / 2 * ur + x] = UInt8(clamp((l - v) / 1.8556 + 128, 0, 255)); u[j / 2 * ur + x + 1] = UInt8(clamp((r - v) / 1.5748 + 128, 0, 255)) }
        } }
        return b
    }
}
#endif
