import GameController
import UIKit
import MetalKit
import MediaPlayer
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers
import ImageIO
import simd

final class Stage: GCEventViewController, MTKViewDelegate, PHPickerViewControllerDelegate, UIDocumentPickerDelegate, UIGestureRecognizerDelegate {
    var set = Settings.load() { didSet { dirtySettings = true } }
    private var dirtySettings = false
    let mtk = MTKView()
    var gfx: Renderer!
    let camera = Camera(), reader = HandReader()
    let hands = [Hand(), Hand()], pad = Hand()
    var padSeen = -10.0, padHeld = [false, false, false, false], padPlays = false, padHeldAt: Double?, padTold = false, padInGame = false, padGame = false
    var panels: [Panel] = [], by: [String: Panel] = [:]
    var browser: Browser!, claude: Browser!, laptop: Laptop!, day = Day()
    let voice = Voice(), sound = Ticks(), speaker = Speaker(), pair = EyePair(frame: .zero)
    var split = false, ready = false
    var head = M4(at: V3(0, 0, 0)), last = 0.0, fps: Float = 60, handLag: Float = 0
    // notes and typing
    var note = UserDefaults.standard.string(forKey: "note") ?? "", caps = true, symbols = false
    var typingTo = "notes"
    // clock
    var timerEnds: Double?, timerLength = 300.0
    // settings window
    var page = -1, deep = false, saving = false, pick = 0
    // photos and video
    var photos: [URL] = [], photoAt = 0, photoThumb: UIImage?, around = false
    let player = AVPlayer(); var playerOut: AVPlayerItemVideoOutput?, playerTex: (MTLTexture, CVMetalTexture)?
    var toldDark = -100.0
    let tapper = UIImpactFeedbackGenerator(style: .light)
    // space
    var spaceFor = -1, cinemaOn = false, before: (V3, Float)?, cinemaId = "", cinemaFrom = V3(0, 0, 0), sceneFloor: Float = -1, skyAsked = false
    // how much is held back to keep up
    var easeBy = 0, quickFor = 0, easeWait = 15
    var centerNames: [(CGRect, String)] = [], centerName = ""
    // weather, music and things to watch
    let sky = Sky(), tunes = Tunes(), guide = Guide1()
    var tuneTab = 0, tuneRow = 0, tuneSlide: Float = 0, tuneDrag: Double?, tuneDragAt = 0.0, watchTab = 0, watchRow = 0, watchOn: Show?, watchFor = ""
    // the home screen and the bar beside your window
    var frontId = "", railAt: Double?, railLeft = -10.0, emptyAt: Double?, homeComes = true
    var mode = UserDefaults.standard.integer(forKey: "mode"), direct = false, glowOrb: Float = 0, orbLevel: Float = 0, ballAt = V3(0, -0.3, -1), ballMoves = false, typedAt = -10.0, pillFade: Float = 0, pillAt = V3(0, 0, -1), pillDrawn = "", gridSince: Double?
    var lampColor = (UserDefaults.standard.array(forKey: "lamps") as? [Int]) ?? [0, 4, 5, 3], taping = false, airSince: Double?, toolsAt: Double?, loudFrom: Float?, wristAt = V3(0, -0.2, -1)
    let volumeView = MPVolumeView(frame: CGRect(x: -400, y: -400, width: 200, height: 40))
    var homePage = 0, storePage = 0, trimApps = false, myApps = WebApp.saved()
    // signing in with the phone out
    var signing: Browser?, signView: SignIn?, signAsked: [String: Double] = [:], signTimer: Timer?, backAt: Double?
    // writing in the air
    var inks: [Ink] = [], strokes: [Stroke] = [], inkColor = 0, inkWidth: Float = 12, pencil = false, inkDown = false, inkDirty = false, inkAt = 0.0, quiet = false, palmsAt: Double?
    weak var inkHand: Hand?
    var sumAt = 0, reading = false
    // the palm panel
    var handsOff = false, captions = false, orbFade: Float = 0, orbAt = V3(0, 0, -1), dockOn = true, dockLow = 0.0, dockAt = V3(0, 0, 0), shownTime = 0.0, slowFor = 0, lostFor = 0.0, savedWindows: [WindowState] = [], triedPalm = false, spread: [(String, V3, Float)] = [], heardNow = "", heardAt = 0.0
    var helloAt: Double?, helloFrom = M4(at: V3(0, 0, 0)), ink: MTLTexture?, webMore = false, asking: (String, String, String, String?, (Bool) -> Void)?, back: [WindowState] = [], tracing = false
    var setupStep = 0, practice = 0, greeted = false, afterSetup: [String] = []
    var going: Int?, planetAt = 0, say = ("", "", ""), bannerEnds: Double?, boxSince: Double?, boxDone = false, boxSize = V2(0, 0), boxFrom = V3(0, 0, 0), warned = false, dockMoves = false
    // games, video and words
    let game = Game(); var film3D = UserDefaults.standard.integer(forKey: "film3D"), filmStill: MTLTexture?, rightTex: (MTLTexture, CVMetalTexture)?, eyes2: AnyObject?, scrub: Double?, scrubAt = 0.0, word = ""
    let speller = UITextChecker()
    // palm menu
    var chipAt = [V3](repeating: V3(0, 0, -1), count: 4), chipFade: Float = 0
    var arc: Canvas!, wallArt: Canvas!, orb: Canvas!, pill: Canvas!, cog: Canvas!
    // lens switching
    var dim: Float = 0, lensBlack = 0.0
    var shade: UIView?
    let sheet = UIStackView(), info = UILabel()
    private var clockTick = 0, secondAt = 0.0, seconds = 0, rateWait = 0

    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var canBecomeFirstResponder: Bool { true }

    // MARK: start
    override func viewDidLoad() {
        super.viewDidLoad(); controllerUserInteractionEnabled = false   // the phone would also act on a controller's buttons by itself
        view.backgroundColor = .black
        mtk.frame = view.bounds; mtk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        guard let g = Renderer(view: mtk) else { info.text = "This phone can't run the graphics."; return }
        gfx = g
        browser = Browser(device: g.device, queue: g.queue); claude = Browser(device: g.device, queue: g.queue); laptop = Laptop(device: g.device, queue: g.queue)
        pair.frame = view.bounds; pair.autoresizingMask = [.flexibleWidth, .flexibleHeight]; pair.box.frame = view.bounds
        view.addSubview(volumeView); view.addSubview(claude.deck); view.addSubview(pair); pair.box.insertSubview(browser.deck, at: 0); view.addSubview(mtk)
        mtk.delegate = self; mtk.preferredFramesPerSecond = 60; mtk.contentScaleFactor = UIScreen.main.scale
        (mtk.layer as? CAMetalLayer)?.maximumDrawableCount = 2   // the newest picture, not one waiting in line
        arc = Canvas(device: g.device, queue: g.queue); wallArt = Canvas(device: g.device, queue: g.queue); orb = Canvas(device: g.device, queue: g.queue); pill = Canvas(device: g.device, queue: g.queue); cog = Canvas(device: g.device, queue: g.queue); camera.look = set.picture; camera.offBy = set.cameraOff / 10; speaker.onEnd = { [weak self] in DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.voice.deaf = false } }
        camera.startGrain(set.seenGrain); camera.wantHDR = set.hdr; build(); listenForPads(); loadInk(); drawChips(); loadPhotos(); start()
        browser.onChange = { [weak self] in guard let self, let w = self.by["web"] else { return }; w.isMedia = !self.browser.home; self.redraw("web"); self.redraw("webbar"); self.redraw("keys") }
        claude.home = false; browser.keeps = true
        for b in [browser!, claude!] { b.onAsk = { [weak self] in self?.ask($0, $1, $2, $3, $4) }; b.onNote = { [weak self] in self?.banner($0, $1, $2) } }
        for b in [browser!, claude!] {
            b.onSignIn = { [weak self, weak b] in if let b { self?.asksToSignIn(b, $0, $1, $2) } }
            b.onFail = { [weak self] in self?.banner("wifi.exclamationmark", $0.isEmpty ? "That page didn't open" : "\($0) didn't open", $1) }
            // touch a box you can type in and the keyboard comes up
            b.onField = { [weak self, weak b] in guard let self, let b else { return }; self.typingTo = b === self.claude ? "claude" : "web"; if GCKeyboard.coalesced == nil { self.show("keys", true) }; self.redraw("keys") }
        }
        for b in [browser!, claude!] { b.onFile = { [weak self] u in self?.gotFile(u) } }
        claude.onChange = { [weak self] in self?.by["claude"]?.isMedia = self?.claude.web.url != nil; self?.redraw("claudebar") }
        day.onChange = { [weak self] in self?.redraw("today") }
        laptop.onChange = { [weak self] in guard let self else { return }; self.redraw("laptop"); self.banner("laptopcomputer", self.laptop.connected ? "Laptop connected" : "Laptop disconnected", "") }
        UIDevice.current.isBatteryMonitoringEnabled = true
        // other apps keep playing, so a voice call with Claude can go on behind this
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: .mixWithOthers)
        voice.onState = { [weak self] in if self?.voice.on == false { self?.captions = false }; self?.redraw("keys"); self?.redraw("fit"); self?.redraw("center") }
        voice.onWords = { [weak self] in if self?.captions == true { self?.showCaption($0) } else { self?.heard($0) } }
        voice.onPart = { [weak self] in self?.showCaption($0) }
        camera.onShot = { [weak self] s in guard let self else { return }; self.reader.read(s, flipped: self.camera.flipped) }
        reader.onHands = { [weak self] in self?.gotHands($0, $1) }
        restoreWindows()
        _ = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.saveWindows(); self?.camera.stop() } }
        _ = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.startCamera() } }
        #if targetEnvironment(simulator)
        demo()
        #endif
        let t = UITapGestureRecognizer(target: self, action: #selector(twice)); t.numberOfTapsRequired = 2; t.delegate = self; mtk.addGestureRecognizer(t)
        mtk.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(once)))
    }
    override func viewDidAppear(_ a: Bool) { super.viewDidAppear(a); becomeFirstResponder(); UIApplication.shared.isIdleTimerDisabled = true; turned(); startCamera() }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); turned() }
    private func turned() { if let o = view.window?.windowScene?.interfaceOrientation { camera.flipped = o == .landscapeLeft } }
    private func startCamera() {
        #if targetEnvironment(simulator)
        camera.start(.walk); return
        #else
        AVCaptureDevice.requestAccess(for: .video) { ok in
            DispatchQueue.main.async {
                if ok { self.camera.start(self.set.lens == 1 && self.camera.hasWide ? .wide : .walk) }
                else { self.info.text = "The camera is off for Overlay. Turn it on in Settings, Apps, Overlay." }
            }
        }
        #endif
    }
    private func start() {
        sheet.axis = .vertical; sheet.spacing = 12; sheet.alignment = .leading; sheet.translatesAutoresizingMaskIntoConstraints = false
        let name = UILabel(); name.text = "Overlay"; name.font = .systemFont(ofSize: 38, weight: .medium); name.textColor = .white
        info.numberOfLines = 0; info.font = .systemFont(ofSize: 15); info.textColor = UIColor(white: 1, alpha: 0.75)
        info.text = "The dot sits at your fingertips. Reach toward what you want and pinch.\nLook around slowly first so it can learn your walls. Start sitting down. Walk only in a clear room, away from stairs. Double tap the screen to come back here."
        let row = UIStackView(arrangedSubviews: [pillButton("Put it in the viewer", true, #selector(enter)), pillButton("Add photos or a video", false, #selector(addPhotos)), pillButton("Add a 3D file", false, #selector(addSolid))]); row.spacing = 10
        sheet.addArrangedSubview(name); sheet.addArrangedSubview(info); sheet.addArrangedSubview(row)
        let shade = UIView(frame: view.bounds); shade.autoresizingMask = [.flexibleWidth, .flexibleHeight]; shade.backgroundColor = UIColor(white: 0, alpha: 0.5); shade.isUserInteractionEnabled = false; view.addSubview(shade); self.shade = shade
        view.addSubview(sheet)
        NSLayoutConstraint.activate([sheet.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24), sheet.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18), sheet.widthAnchor.constraint(lessThanOrEqualToConstant: 720)])
    }
    private func pillButton(_ t: String, _ main: Bool, _ s: Selector) -> UIButton {
        var c = main ? UIButton.Configuration.filled() : UIButton.Configuration.gray()
        c.title = t; c.cornerStyle = .capsule; c.baseBackgroundColor = main ? .white : UIColor(white: 1, alpha: 0.16); c.baseForegroundColor = main ? .black : .white
        c.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 22, bottom: 12, trailing: 22)
        let b = UIButton(configuration: c); b.addTarget(self, action: s, for: .touchUpInside); return b
    }
    @objc private func enter() { split = true; sheet.isHidden = true; becomeFirstResponder(); greet() }
    @objc private func once() { if by["signin"]?.open == true { beginSignIn() } }
    @objc private func twice() { if by["signin"]?.open == true || signView != nil { return }; split.toggle(); sheet.isHidden = split; becomeFirstResponder() }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool { true }

    // MARK: windows
    func add(_ p: Panel, _ paint: ((Pen) -> Void)? = nil) { p.paint = paint; if paint != nil { p.canvas = Canvas(device: gfx.device, queue: gfx.queue) }; panels.append(p); by[p.id] = p }
    func redraw(_ id: String) {
        if id == "home" { for c in Stage.cards { by[c]?.stale = true }; for w in Stage.widgets { by[w.id]?.stale = true }; by["apps"]?.stale = true }
        if let p = by[id], p.open || p.isDock { p.stale = true } }
    func redrawAll() { for p in panels where p.open || p.isDock { p.stale = true } }
    /// Draws what changed, and stops before it would cost you a smooth picture. Anything left waits for the next one
    private func paintStale() {
        let t = CACurrentMediaTime(); var all = panels.filter { $0.stale && $0.canvas != nil && ($0.open || $0.isDock || $0.fade > 0.05) }
        all.sort { $0.flash > $1.flash }; for p in all { p.repaint(set); if CACurrentMediaTime() - t > 0.005 { break } }
    }
    func tick(_ k: Ticks.Kind) { sound.play(k, volume: set.sounds / 5) }

    func show(_ id: String, _ on: Bool? = nil) {
        guard let p = by[id] else { return }
        let v = on ?? !p.open; if v == p.open { return }
        p.open = v
        if v { p.openedAt = CACurrentMediaTime(); place(p); p.repaint(set); p.onOpen?() } else { p.onClose?() }
        if v { touched(p) } else if id != "home", id != "center", p.parent == nil { emptyAt = CACurrentMediaTime() }
        redraw("dock"); redraw("rail"); if p.parent == nil { sound.pan = clamp(wrap(angles(head.forward).yaw - angles(simd_normalize(p.pos - head.position)).yaw) * 1.1, -0.7, 0.7); tick(v ? .open : .close) }; saveWindows()
    }
    /// One question at a time, in front of you. With the phone in your hand it's the phone's own question instead
    func ask(_ title: String, _ text: String, _ yes: String, _ no: String?, _ done: @escaping (Bool) -> Void) {
        answer(false)
        if signView != nil || !split {
            let a = UIAlertController(title: title, message: text, preferredStyle: .alert); if let no { a.addAction(UIAlertAction(title: no, style: .cancel) { _ in done(false) }) }; a.addAction(UIAlertAction(title: yes, style: .default) { _ in done(true) })
            if presentedViewController == nil { present(a, animated: true) } else { done(false) }; return
        }
        asking = (title, text, yes, no, done); if by["ask"]!.open { by["ask"]!.repaint(set) } else { show("ask", true) }; tick(.big)
    }
    func answer(_ yes: Bool) { guard let a = asking else { return }; asking = nil; show("ask", false); a.4(yes) }
    /// Puts a window in front of where you face now. What's already there moves aside for an app, and small things find their own empty spot
    func place(_ p: Panel) {
        guard p.parent == nil else { return }
        let f = angles(head.forward); free(p); p.pos = head.position + direction(f.yaw + (Stage.isMain(p) ? 0 : p.home.x), clamp(p.home.y, -1, 1)) * p.dist; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil; p.fling = V2(0, 0)
        if quiet || p.isDock { return }; if Stage.isMain(p) { tidy(p) } else if !["banner", "caption", "setup", "center", "keys", "signin", "ask", "score", "lens", "board"].contains(p.id), !p.lamp { slip(p) }
    }
    /// a bar rides along with its window
    func ride(_ c: Panel) {
        guard let p = c.parent else { return }; if c.side { rideSide(c, p); return }; if c.card { rideCard(c, p); return }
        let m = p.model, k = sizeOf(p), ph = p.h * k, ch = c.h * sizeOf(c)
        c.pos = p.shownPos + p.up0(m) * (ph / 2 + c.lift + ch / 2) + V3(m.columns.2.x, m.columns.2.y, m.columns.2.z) * 0.012
        c.shownPos = c.pos; c.facing = c.pos + V3(m.columns.2.x, m.columns.2.y, m.columns.2.z); c.up = p.up0(m); c.scale = p.id == "model" ? 1 : p.scale
    }
    func recenter() {
        let o = panels.filter { $0.open && !$0.isDock && $0.wall == nil && $0.parent == nil && $0.id != "center" && $0.id != "banner" }; let y = angles(head.forward).yaw
        if !o.isEmpty {
            var sx: Float = 0, sy: Float = 0
            let a = o.map { angles(simd_normalize($0.pos - head.position)) }
            for q in a { sx += sinf(q.yaw); sy += cosf(q.yaw) }
            let mid = atan2f(sx, sy)
            for (i, p) in o.enumerated() {
                let d = clamp(simd_length(p.pos - head.position), 0.8, 1.6)
                p.pos = head.position + direction(y + clamp(wrap(a[i].yaw - mid), -0.75, 0.75), clamp(a[i].pitch, -0.3, 0.35)) * d; p.facing = head.position; p.pinAt = nil
            }
        }
        by["dock"]?.home.x = y; dockAt = head.position; tick(.big)
    }
    /// the page inside takes the window's new shape, so there's never a strip left over at the side
    func reshape(_ p: Panel) { if p.id == "web" { browser.fit(p.w / p.w0, p.h / p.h0) } else if p.id == "claude" { claude.fit(p.w / p.w0, p.h / p.h0) } }
    // MARK: real walls
    func free(_ p: Panel) { p.wall = nil; p.up = V3(0, 1, 0) }
    private func wall(_ d: V3) -> (Wall, Float)? {
        guard set.walls else { return nil }
        return camera.walls().compactMap { w in w.hit(head.position, d).map { (w, $0) } }.min { $0.1 < $1.1 }
    }
    /// lays a window flat on a real wall or ceiling
    private func stick(_ p: Panel, _ w: Wall, _ d: V3, _ t: Float) {
        let n = w.normal; p.wall = w.id; p.onWall = w.place.inverse.move(head.position + d * t + n * 0.012)
        p.pos = w.place.move(p.onWall); p.facing = p.pos + n; p.pinAt = nil
        if w.ceiling { let f = head.forward; p.up = simd_normalize(V3(-f.x, 0.001, -f.z)) } else { p.up = V3(0, 1, 0) }
    }
    /// the small wall button sends the window to the wall behind it, and brings it back
    func toWall(_ p: Panel) {
        if p.wall != nil { let d = simd_normalize(p.pos - head.position); free(p); p.scale = p.freeScale; p.pos = head.position + d * p.freeDist; p.facing = head.position; p.pinAt = nil; tick(.close); return }
        let r = p.pos - head.position, d = simd_normalize(r)
        guard let (w, t) = wall(d) else { banner("square.dashed", camera.lensNow == .wide ? "Walls need the Walk lens" : "No wall found there yet", camera.lensNow == .wide ? "Change it in Settings, Room." : "Look around the room slowly, then try again."); return }
        p.freeScale = p.scale; p.freeDist = simd_length(r)
        p.scale = clamp(p.scale * t / max(0.3, p.freeDist), 0.4, 5); stick(p, w, d, t); tick(.open)
    }
    private var hidden: [String] = []
    func hideAll() {
        quiet = true; defer { quiet = false }
        let o = panels.filter { $0.open && !$0.isDock && $0.parent == nil && $0.id != "center" && $0.id != "caption" }.map { $0.id }
        if o.isEmpty { (hidden.isEmpty ? ["clock"] : hidden).forEach { show($0, true) } } else { hidden = o; o.forEach { show($0, false) } }
    }
    func states() -> [WindowState] {
        let f = angles(head.forward).yaw
        return panels.filter { $0.open && !$0.isDock && $0.parent == nil && !["fit", "guide", "banner", "setup", "center", "caption", "board", "score", "lens", "play", "signin", "ask", "home", "apps"].contains($0.id) }.map { p in
            let r = p.pos - head.position, a = angles(simd_normalize(r))
            return WindowState(id: p.id, x: p.wall == nil ? simd_length(r) : p.freeDist, y: 0, z: 0, yaw: wrap(a.yaw - f), pitch: a.pitch, scale: p.wall == nil ? p.scale : p.freeScale, w: p.w, h: p.h)
        }
    }
    func use(_ w: [WindowState]) {
        quiet = true; defer { quiet = false }
        for p in panels where p.open && !p.isDock && p.id != "fit" && !w.contains(where: { $0.id == p.id }) { show(p.id, false) }
        let f = angles(head.forward).yaw
        for s in w {
            guard let p = by[s.id], p.parent == nil else { continue }
            if !p.fixedShape { p.w = s.w; p.h = s.h }
            if s.id != "model" { p.scale = s.scale }; if !p.open { show(s.id, true) }; free(p)
            p.pos = head.position + direction(f + s.yaw, s.pitch) * s.x; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil; if s.id == "web" || s.id == "claude" { reshape(p) }; p.repaint(set)
        }
        if let p = w.first.flatMap({ by[$0.id] }) { tidy(p); for q in panels where q.open && q.parent == nil && !q.isDock { q.shownPos = q.pos } }
    }
    func saveWindows() { let now = states(); if ready, by["setup"]?.open != true, let d = try? JSONEncoder().encode(now.isEmpty ? back : now) { UserDefaults.standard.set(d, forKey: "windows") } }
    private var pendingWindows: [WindowState]?
    private func restoreWindows() {
        if let d = UserDefaults.standard.data(forKey: "windows"), let w = try? JSONDecoder().decode([WindowState].self, from: d), !w.isEmpty { pendingWindows = w }
        else { pendingWindows = [] }
    }
    func saveLayout(_ n: Int) { if let d = try? JSONEncoder().encode(Layout(settings: set, windows: states())) { UserDefaults.standard.set(d, forKey: "layout\(n)") } }
    func hasLayout(_ n: Int) -> Bool { UserDefaults.standard.data(forKey: "layout\(n)") != nil }
    func useLayout(_ n: Int) {
        guard let d = UserDefaults.standard.data(forKey: "layout\(n)"), let l = try? JSONDecoder().decode(Layout.self, from: d) else { return }
        let lens = set.lens; set = l.settings; set.lens = lens; use(l.windows); drawChips(); redrawAll()
    }

    // MARK: actions you can put on a finger, the dock or your voice
    static let actions: [(String, String, String)] = [("web", "Browser", "globe"), ("claude", "Claude", "sparkle"), ("laptop", "Laptop", "laptopcomputer"), ("notes", "Notes", "text.alignleft"), ("photo", "Photos", "photo"), ("film", "Video", "play.rectangle"), ("play", "Play", "gamecontroller"), ("today", "Today", "calendar"), ("clock", "Clock", "clock"), ("places", "Places", "globe.americas"), ("keys", "Keyboard", "keyboard"), ("fit", "Settings", "slider.horizontal.3"), ("planet", "Planet", "circle.dashed.inset.filled"), ("hide", "Hide all", "eye.slash"), ("center", "Recenter", "scope"), ("lens", "Walk or wide", "camera.aperture"), ("talk", "Talk", "mic"), ("show", "Show Claude", "viewfinder"), ("around", "Photo 360", "pano"), ("lay1", "Layout 1", "1.square"), ("lay2", "Layout 2", "2.square"), ("zoom", "Zoom", "plus.magnifyingglass"), ("model", "3D print", "cube"), ("captions", "Captions", "captions.bubble"), ("all", "See all", "rectangle.3.group"), ("rest", "Hands off", "hand.raised.slash"), ("portal", "Portal", "circle.hexagongrid"), ("cinema", "Cinema", "popcorn"), ("board", "Write", "pencil.and.scribble"), ("fix", "Fix my screen", "arrow.counterclockwise"), ("controls", "Controls", "switch.2"), ("weather", "Weather", "cloud.sun"), ("music", "Music", "music.note"), ("watch", "Watch", "play.tv"), ("none", "Nothing", "minus")]
    func act(_ a: String) {
        switch a {
        case "hide": hideAll()
        case "center": recenter()
        case "controls": toggleCenter()
        case "lens": set.lens = camera.lensNow == .walk ? 1 : 0; change(to: camera.lensNow == .walk ? .wide : .walk)
        case "talk": voice.toggle()
        case "around": setAround(!around)
        case "show": showClaude()
        case "cinema": cinema()
        case "fix": rescue()
        case "all": seeAll()
        case "rest": handsOff.toggle(); tick(.big)
        case "captions": captions.toggle(); if captions != voice.on { voice.toggle() }
        case "lay1": useLayout(1)
        case "lay2": useLayout(2)
        case "none": break
        default: show(a)
        }
    }
    func change(to l: Lens) {
        if l == .wide && !camera.hasWide { return }
        if l == camera.lensNow { return }
        saveWindows(); lensBlack = CACurrentMediaTime(); tick(.big); camera.start(l); redraw("fit")
    }
    func heard(_ t: String) {
        let l = t.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
        let words = l.split(separator: " ").map(String.init)
        func named(_ s: String) -> String? { Stage.actions.first { s.contains($0.1.lowercased()) || s.contains($0.0) }?.0 }
        if words.count <= 5 {
            if l.contains("recenter") || l.contains("re-center") || l == "center" { recenter(); return }
            if l.contains("control") , words.count <= 3 { toggleCenter(); return }
            if l.contains("fix my screen") || l.contains("fix the screen") { rescue(); return }
            if l.contains("hide all") || l.contains("hide everything") || l.contains("show everything") { hideAll(); return }
            if l.hasPrefix("layout") || l.contains("layout") { for (n, k) in [(1, "one"), (2, "two"), (3, "three")] where l.contains(k) || l.contains("\(n)") { useLayout(n); return } }
            if l.contains("stop listening") { voice.stop(); return }
            if let f = words.first, ["open", "show"].contains(f), let n = named(l) { ["hide", "center", "lens", "talk", "around", "show", "all", "rest", "captions", "fix", "cinema"].contains(n) ? act(n) : show(n, true); return }
            if let f = words.first, ["close", "hide"].contains(f), let n = named(l) { show(n, false); return }
        }
        if asked(l) { return }
        if words.count <= 3, l.contains("home") { goHome(); return }
        if l.contains("show claude"), words.count <= 6 { showClaude(); return }
        if l.hasPrefix("search for ") || l.hasPrefix("search ") { show("web", true); browser.go(String(t.dropFirst(l.hasPrefix("search for ") ? 11 : 7))); return }
        if by["notes"]!.open || by["keys"]!.open { type(t + " ") }
    }

    /// One box for everything: an app's name opens it, "timer 5" starts one, a sum gets its answer. Anything else goes to the web
    func command(_ t: String) -> Bool {
        let l = t.lowercased().trimmingCharacters(in: .whitespaces), w = l.split(separator: " ").map(String.init); if l.isEmpty { return false }
        if let a = Stage.actions.first(where: { $0.1.lowercased() == l || "open " + $0.1.lowercased() == l }), a.0 != "none" { by[a.0] != nil ? openApp(a.0) : act(a.0); return true }
        if let a = (myApps + WebApp.all).first(where: { $0.name.lowercased() == l }) { openWeb(a); return true }
        if w.first == "timer", w.count > 1, let m = Double(w[1]), m > 0, m <= 720 { timerLength = m * 60; timerEnds = CACurrentMediaTime() + m * 60; show("clock", true); return true }
        if l.contains(where: { "+*/x×÷-".contains($0) }), l.allSatisfy({ "0123456789.+-*/x×÷() =".contains($0) }), let v = Stage.work(l) { banner("equal.circle", v == v.rounded() && abs(v) < 1e12 ? String(Int(v)) : String(format: "%g", v), t.trimmingCharacters(in: .whitespaces)); return true }
        return false
    }
    /// a sum with + - × ÷ and brackets
    static func work(_ t: String) -> Double? {
        let c = Array(t.replacingOccurrences(of: "x", with: "*").replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/").filter { $0 != " " && $0 != "=" }); var i = 0
        func part() -> Double? {
            if i < c.count, c[i] == "-" { i += 1; return part().map { -$0 } }
            if i < c.count, c[i] == "(" { i += 1; let v = sum(); guard i < c.count, c[i] == ")" else { return nil }; i += 1; return v }
            var s = ""; while i < c.count, c[i].isNumber || c[i] == "." { s.append(c[i]); i += 1 }; return Double(s)
        }
        func times() -> Double? { guard var v = part() else { return nil }; while i < c.count, c[i] == "*" || c[i] == "/" { let o = c[i]; i += 1; guard let q = part(), o == "*" || q != 0 else { return nil }; v = o == "*" ? v * q : v / q }; return v }
        func sum() -> Double? { guard var v = times() else { return nil }; while i < c.count, c[i] == "+" || c[i] == "-" { let o = c[i]; i += 1; guard let q = times() else { return nil }; v = o == "+" ? v + q : v - q }; return v }
        let v = sum(); return i == c.count ? v : nil
    }
    // MARK: typing
    func type(_ t: String) {
        typedAt = CACurrentMediaTime()
        if t.count == 1, let c = t.first, c.isLetter || c == "'" { word += t } else { word = "" }
        switch typingTo {
        case "web" where by["web"]!.open: browser.type(t)
        case "claude" where by["claude"]!.open: claude.type(t)
        case "webbar": typed += t; redraw("webbar")
        case "watch" where by["watch"]!.open: watchFor += t; redraw("watch")
        case "laptop" where by["laptop"]!.open: laptop.type(t)
        default:
            if !by["notes"]!.open { show("notes", true) }
            note += t; if caps, t.count == 1 { caps = false }; noteChanged()
        }
    }
    func erase() {
        word = String(word.dropLast())
        switch typingTo {
        case "web" where by["web"]!.open: browser.erase()
        case "claude" where by["claude"]!.open: claude.erase()
        case "webbar": typed = String(typed.dropLast()); redraw("webbar")
        case "watch" where by["watch"]!.open: watchFor = String(watchFor.dropLast()); if watchFor.isEmpty { guide.search("") }; redraw("watch")
        case "laptop" where by["laptop"]!.open: laptop.key("BACK")
        default: note = String(note.dropLast()); noteChanged()
        }
    }
    func enterKey() {
        word = ""
        switch typingTo {
        case "web" where by["web"]!.open: browser.enter()
        case "claude" where by["claude"]!.open: claude.enter()
        case "watch" where by["watch"]!.open: watchOn = nil; watchRow = 0; guide.search(watchFor); typingTo = "notes"; show("keys", false); redraw("watch")
        case "webbar": if command(typed) { typed = ""; typingTo = "notes"; show("keys", false); if browser.home, by["web"]!.open { show("web", false) }; return }
            browser.go(typed); typed = ""; typingTo = "web"; redraw("webbar"); redraw("keys")
        case "laptop" where by["laptop"]!.open: laptop.key("ENTER")
        default: note += "\n"; noteChanged()
        }
    }
    var typed = ""
    private func noteChanged() { UserDefaults.standard.set(note, forKey: "note"); redraw("notes") }
    override func pressesBegan(_ presses: Swift.Set<UIPress>, with event: UIPressesEvent?) {
        var used = false
        for p in presses {
            guard let k = p.key else { continue }
            used = true
            if typingTo == "laptop", by["laptop"]!.open, k.modifierFlags.contains(.control) || k.modifierFlags.contains(.alternate), let c = k.charactersIgnoringModifiers.first, c.isLetter || c.isNumber {
                laptop.key((k.modifierFlags.contains(.control) ? "CTRL+" : "ALT+") + String(c).uppercased()); continue
            }
            if k.modifierFlags.contains(.command) {
                let n = Int(k.charactersIgnoringModifiers) ?? 0
                if n >= 1, n <= 9 { act(Stage.actions[n - 1].0) } else if k.charactersIgnoringModifiers == "r" { recenter() } else if k.charactersIgnoringModifiers == "h" { hideAll() }
                continue
            }
            switch k.keyCode {
            case .keyboardDeleteOrBackspace: erase()
            case .keyboardReturnOrEnter, .keypadEnter: enterKey()
            case .keyboardEscape: if typingTo == "laptop" { laptop.key("ESC") } else { show("keys", false) }
            case .keyboardTab: if typingTo == "laptop" { laptop.key("TAB") } else { type("\t") }
            case .keyboardUpArrow: arrow("UP"); case .keyboardDownArrow: arrow("DOWN")
            case .keyboardLeftArrow: arrow("LEFT"); case .keyboardRightArrow: arrow("RIGHT")
            default: if !k.characters.isEmpty, !k.characters.hasPrefix("UIKey") { type(k.characters) }
            }
        }
        if !used { super.pressesBegan(presses, with: event) }
    }
    private func arrow(_ k: String) {
        if typingTo == "laptop" { laptop.key(k) } else if typingTo == "web" || typingTo == "claude" { (typingTo == "web" ? browser : claude)!.scroll(V2(0, k == "UP" ? -0.3 : k == "DOWN" ? 0.3 : 0), at: V2(0.5, 0.5)) }
    }

    // MARK: 3D print files
    var solids: [URL] = [], solidAt = 0, solid: Solid?, slice: Float = 1
    @objc private func addSolid() {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [UTType(filenameExtension: "stl") ?? .data], asCopy: true); p.delegate = self; p.allowsMultipleSelection = true; present(p, animated: true)
    }
    func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        for u in urls where u.pathExtension.lowercased() == "stl" {
            let to = shelf.appendingPathComponent(u.lastPathComponent); try? FileManager.default.removeItem(at: to); try? FileManager.default.copyItem(at: u, to: to)
            if !solids.contains(to) { solids.append(to) }; solidAt = solids.firstIndex(of: to) ?? 0
        }
        openSolid(show: true)
    }
    /// a file downloaded in the browser. 3D files open in your room, anything else is kept in the Files app.
    func gotFile(_ u: URL) {
        let to = shelf.appendingPathComponent(u.lastPathComponent); try? FileManager.default.removeItem(at: to); try? FileManager.default.moveItem(at: u, to: to)
        guard to.pathExtension.lowercased() == "stl" else { banner("arrow.down.circle", "Saved " + to.lastPathComponent, "It's in the Files app, under Overlay."); return }
        if !solids.contains(to) { solids.append(to) }; solidAt = solids.firstIndex(of: to) ?? 0; openSolid(show: true)
    }
    func openSolid(show on: Bool) {
        guard solids.indices.contains(solidAt) else { return }
        let u = solids[solidAt], d = gfx.device
        DispatchQueue.global(qos: .userInitiated).async {
            let s = SolidReader.read(u, d)
            DispatchQueue.main.async {
                guard let s, let p = self.by["model"] else { self.banner("cube", "That file couldn't be read", "It needs to be an STL file."); return }
                self.solid = s; self.slice = 1; p.w = max(0.03, simd_length(V2(s.size.x, s.size.z))); p.h = max(0.03, s.size.y)
                // anything big starts small enough to hold
                p.scale = min(1, 0.45 / max(p.w, p.h)); if on, !p.open { self.show("model", true) }; self.redraw("modelbar")
            }
        }
    }
    func standOnFloor() {
        guard let p = by["model"] else { return }
        guard let y = camera.floor else { banner("square.dashed", "No floor found yet", "Look down at the floor for a moment, then try again."); return }
        p.pos.y = y + p.h * p.scale / 2
    }

    // MARK: photos and video
    private var shelf: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private func loadPhotos() {
        let all = (try? FileManager.default.contentsOfDirectory(at: shelf, includingPropertiesForKeys: nil)) ?? []
        photos = all.filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        solids = all.filter { $0.pathExtension.lowercased() == "stl" }.sorted { $0.lastPathComponent < $1.lastPathComponent }; openSolid(show: false)
        if let v = all.first(where: { $0.lastPathComponent.hasPrefix("video.") }) { useVideo(v) }
        thumb()
    }
    private func thumb() { photoThumb = photos.indices.contains(photoAt) ? UIImage(contentsOfFile: photos[photoAt].path)?.preparingThumbnail(of: fit(photos[photoAt], 1200)) : nil; redraw("photo") }
    private func fit(_ u: URL, _ m: CGFloat) -> CGSize { let s = UIImage(contentsOfFile: u.path)?.size ?? CGSize(width: 4, height: 3), k = min(1, m / max(s.width, s.height)); return CGSize(width: s.width * k, height: s.height * k) }
    @objc private func addPhotos() {
        var c = PHPickerConfiguration(); c.selectionLimit = 12; c.filter = .any(of: [.images, .videos])
        let p = PHPickerViewController(configuration: c); p.delegate = self; present(p, animated: true)
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true); let shelf = self.shelf
        for r in results {
            let i = r.itemProvider
            if i.hasItemConformingToTypeIdentifier("public.movie") {
                i.loadFileRepresentation(forTypeIdentifier: "public.movie") { u, _ in
                    guard let u else { return }
                    let to = shelf.appendingPathComponent("video." + u.pathExtension)
                    try? FileManager.default.removeItem(at: to); try? FileManager.default.copyItem(at: u, to: to)
                    DispatchQueue.main.async { self.useVideo(to); self.show("film", true) }
                }
            } else if i.canLoadObject(ofClass: UIImage.self) {
                i.loadObject(ofClass: UIImage.self) { o, _ in
                    guard let m = o as? UIImage else { return }
                    // upright, and no larger than the graphics chip likes
                    let k = min(1, 8000 / max(m.size.width * m.scale, m.size.height * m.scale)), s = CGSize(width: m.size.width * m.scale * k, height: m.size.height * m.scale * k)
                    let f = UIGraphicsImageRendererFormat(); f.scale = 1
                    let d = UIGraphicsImageRenderer(size: s, format: f).jpegData(withCompressionQuality: 0.92) { _ in m.draw(in: CGRect(origin: .zero, size: s)) }
                    let to = shelf.appendingPathComponent("\(Int(Date().timeIntervalSince1970 * 1000)).jpg"); try? d.write(to: to)
                    DispatchQueue.main.async { self.photos.append(to); self.photoAt = self.photos.count - 1; self.thumb(); self.show("photo", true) }
                }
            }
        }
    }
    func useVideo(_ u: URL) {
        let i = AVPlayerItem(url: u), o = AVPlayerItemVideoOutput(pixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true])
        i.add(o); playerOut = o; player.replaceCurrentItem(with: i); player.actionAtItemEnd = .none; trySpatial(i)
        // a new video starts at the beginning, the same one carries on where you stopped
        let n = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
        if n != 0, n == UserDefaults.standard.integer(forKey: "filmSize") { let t = UserDefaults.standard.double(forKey: "filmAt"); if t > 5 { player.seek(to: CMTime(seconds: t - 3, preferredTimescale: 600)) } } else { UserDefaults.standard.set(n, forKey: "filmSize"); UserDefaults.standard.set(0.0, forKey: "filmAt") }
        _ = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: i, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.player.seek(to: .zero) } }
    }
    /// a true 360 picture fills everything, a panorama wraps as far as it really saw, and a normal photo is mirrored on around you
    func setAround(_ on: Bool) {
        guard on, photos.indices.contains(photoAt), let cg = Stage.picture(photos[photoAt]) else { around = false; redraw("photo"); redraw("places"); return }
        surround(cg)
    }
    /// no wider than the graphics chip takes, without ever opening the full size in memory
    nonisolated static func picture(_ u: URL, _ most: Int = 8192) -> CGImage? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { return nil }
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: most]
        return CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary)
    }
    // MARK: places
    static let places: [(String, String, String)] = [
        ("Under the Milky Way", "moon.stars", "https://cdn.eso.org/images/large/2017_11_16_La_Silla_FD_12mm_MW-eq-CC.jpg"),
        ("Telescopes at sunset", "sunset", "https://cdn.eso.org/images/large/fanis360pan-cc-ext.jpg"),
        ("Stand on Mars", "circle.fill", "https://commons.wikimedia.org/wiki/Special:FilePath/Mastcam-Z%27s_First_360-Degree_Panorama_-_extended_version.jpg?width=3840"),
        ("Fly the solar system", "paperplane", "page:https://eyes.nasa.gov/apps/solar-system/"),
        ("Cloud games", "gamecontroller", "page:https://www.xbox.com/play"),
        ("Find more", "magnifyingglass", "page:https://www.google.com/search?q=free+browser+space+games+and+360+virtual+tours"),
        ("Build in 3D", "cube.transparent", "page:https://www.tinkercad.com"),
        ("Free 3D models", "shippingbox", "page:https://www.printables.com"),
        ("Draw", "scribble.variable", "page:https://excalidraw.com")]
    func goTo(_ i: Int) {
        let p = Stage.places[i]
        if p.2.hasPrefix("page:") { show("web", true); browser.open(String(p.2.dropFirst(5))); typingTo = "web"; return }
        guard going == nil, let u = URL(string: p.2) else { return }
        let keep = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("place\(i).jpg")
        going = i; redraw("places")
        let land: @Sendable (URL?) -> Void = { [weak self] f in
            let cg = f.flatMap { Stage.picture($0) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.going = nil
                if let cg { self.surround(cg) } else { try? FileManager.default.removeItem(at: keep); self.banner("wifi.slash", "Couldn't get that place", "Check your internet and try again.") }
                self.redraw("places")
            }
        }
        if FileManager.default.fileExists(atPath: keep.path) { DispatchQueue.global(qos: .userInitiated).async { land(keep) }; return }
        var r = URLRequest(url: u); r.setValue("Overlay/1.0 (personal app)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.downloadTask(with: r) { f, a, _ in
            guard let f, (a as? HTTPURLResponse)?.statusCode == 200 else { land(nil); return }
            try? FileManager.default.removeItem(at: keep); try? FileManager.default.moveItem(at: f, to: keep); land(keep)
        }.resume()
    }
    private func surround(_ cg: CGImage) {
        let g = gfx!
        DispatchQueue.global(qos: .userInitiated).async {
            let t = g.texture(of: cg)
            DispatchQueue.main.async { [weak self] in
                guard let self, let t else { return }
                let a = Float(cg.width) / Float(cg.height), full = a > 1.9 && a < 2.1
                let x: Float = full ? 2 * .pi : a > 2.1 ? min(2 * .pi, a * 1.1) : max(1.7, min(2.5, a * 1.45))
                self.gfx.photo = t; self.gfx.photoInfo = V4(x, full ? .pi : x / a, full ? 1 : 0, -angles(self.head.forward).yaw)
                self.around = true; self.redraw("photo"); self.redraw("places")
            }
        }
    }
    func step(_ d: Int) { if photos.isEmpty { return }; photoAt = (photoAt + d + photos.count) % photos.count; thumb(); if around { setAround(true) } }
    func removePhoto() { guard photos.indices.contains(photoAt) else { return }; try? FileManager.default.removeItem(at: photos[photoAt]); photos.remove(at: photoAt); around = false; photoAt = max(0, min(photoAt, photos.count - 1)); thumb() }

    // MARK: Claude
    /// puts one picture of what you see, windows and all, in the chat box. You press send.
    func showClaude() {
        if !by["claude"]!.open { show("claude", true) }
        gfx.wantView = { [weak self] i in
            guard let self, let i, let d = UIImage(cgImage: i).jpegData(compressionQuality: 0.8) else { return }
            self.claude.attach(d) { ok in self.banner("sparkle", ok ? "Your view is in the chat box" : "Open a chat in the Claude window first", ok ? "Add your words, then press send." : "") }
        }
    }
    func banner(_ icon: String, _ a: String, _ b: String) {
        guard let p = by["banner"] else { return }
        say = (icon, a, b); p.open = true; place(p); p.repaint(set); bannerEnds = CACurrentMediaTime() + 6; tick(.open)
    }

    // MARK: every frame
    private func ease() { gfx.light = easeBy > 0; mtk.contentScaleFactor = max(2, UIScreen.main.scale - CGFloat(max(0, easeBy - 1)) * 0.34) }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        let now = CACurrentMediaTime(), dt = clamp(Float(now - last), 0.004, 0.05); last = now
        fps += (1 / dt - fps) * 0.03
        guard let s = camera.shot() else { return }
        head = s.head; shownTime = s.time
        if !ready, camera.settled || now - firstShot(now) > 4 { ready = true; dockAt = head.position; by["dock"]?.home.x = angles(head.forward).yaw; if let w = pendingWindows { if helloAt != nil || by["setup"]!.open { savedWindows = w } else { use(w) }; pendingWindows = nil; emptyAt = now } }
        if dirtySettings { dirtySettings = false; set.save() }
        if helloAt == nil, !set.airZoom || handsOff || !drawing(now) { for h in hands { handle(h, now, dt) } }
        paintStale(); bothPalms(now); checkSum(now); loadSpace(); captionFollows(now); layCards(); lay(now, dt); runOrb(now, dt); bothInAir(now); lightUp(); runWrist(now)
        if helloAt == nil { readPad(now, dt) }
        runGame(now, dt); nightTurn(dt); runPlace(now, dt)
        if let t = backAt, now - t > 0.8 { backAt = nil; recenter(); banner("checkmark.circle", "Welcome back", "Right where you left off.") }
        gfx.photoMix += ((around ? 1 : 0) - gfx.photoMix) * min(1, dt * 5)
        direct = directOK; browser.step(dt); claude.step(dt); if by["web"]!.open, !direct { browser.copy(now: now) }; if by["claude"]!.open { claude.copy(now: now) }
        pullVideo()
        clockTick += 1; if now - secondAt >= 1 { secondAt = now; seconds += 1; eachSecond(now) }
        if shade?.isHidden != sheet.isHidden { shade?.isHidden = sheet.isHidden }
        gfx.turn = set.catchUp ? camera.turned(since: s.time, by: now + 0.02) : matrix_identity_float4x4
        gfx.steady = set.steady; if camera.wantHDR != set.hdr { camera.wantHDR = set.hdr; change(to: camera.lensNow) }
        gfx.grain = set.learn ? camera.grain : 0.03
        nameCenter()
        if camera.look != set.picture { camera.look = set.picture; camera.again() }; camera.offBy = set.cameraOff / 10
        if let t = gridSince, now - t > 300 || now - t > 4 && hands.contains(where: { $0.want && now - $0.seen < 0.2 }) { gridSince = nil; tick(.close) }; gfx.testGrid = gridSince != nil && split
        let q = collect(now); runDirect()
        gfx.draw(view, shot: s, eye: head.position, quads: q, s: set, split: split, flipped: camera.flipped, keep: [playerTex as Any, rightTex as Any, s.pixels])
    }
    private var first: Double?
    private func firstShot(_ now: Double) -> Double { if first == nil { first = now }; return first! }
    private func eachSecond(_ now: Double) {
        if set.learn, seconds % 30 == 0, abs(camera.grain - set.seenGrain) > 0.002 { set.seenGrain = camera.grain }
        // Full quality, unless the phone is hot and can't keep up. Extras go first, sharpness last, and both come back when it has cooled down
        // twice as many pictures a second when the phone is cool and has time to spare, since that's what makes movement feel real
        rateWait = max(0, rateWait - 1); let cool = ProcessInfo.processInfo.thermalState == .nominal, fast = mtk.preferredFramesPerSecond > 60
        if fast, !cool || fps < 98 || !set.smooth { mtk.preferredFramesPerSecond = 60; rateWait = 120; fps = 60 }
        else if !fast, set.smooth, cool, rateWait == 0, easeBy == 0, fps > 58, gfx.cost > 0, gfx.cost < 0.0052, UIScreen.main.maximumFramesPerSecond > 60 { mtk.preferredFramesPerSecond = 120; fps = 120 }
        if fps < 50 { slowFor += 1; quickFor = 0 } else { slowFor = 0; quickFor = fps > 57 ? quickFor + 1 : 0 }
        if slowFor > 3, easeBy < 4 { easeBy += 1; slowFor = 0; easeWait = min(240, easeWait * 2); ease() } else if quickFor > easeWait, easeBy > 0 { easeBy -= 1; quickFor = 0; ease() }
        // after losing its place and finding it again, windows that ended up far off come back
        if camera.lost != nil { lostFor += 1 } else if lostFor > 0 {
            let o = panels.filter { $0.open && !$0.isDock && $0.wall == nil && $0.parent == nil }; if lostFor > 2, !o.isEmpty, o.allSatisfy({ simd_length($0.pos - head.position) > 3 }) { recenter() }; lostFor = 0
        }
        if seconds % 60 == 0, game.part == .off, by["setup"]?.open != true { saveWindows(); if let d = try? JSONEncoder().encode(states()) { UserDefaults.standard.set(d, forKey: "mode\(mode)") } }
        for w in Stage.widgets where by[w.id]!.open { if w.id != "wphoto", seconds % 20 == 0 || w.id == "wmusic" { redraw(w.id) } }
        if let e = timerEnds, now > e { timerEnds = nil; banner("timer", "Time is up", ""); for i in 0..<3 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.28) { self.sound.play(.alarm, volume: 1) } } }
        if now - day.asked > 60 { day.asked = now; if let e = day.soon() { banner("calendar", e.0, e.1) } }
        let b = UIDevice.current.batteryLevel; if b > 0, b <= 0.2, !warned { warned = true; banner("battery.25", "Battery \(Int(b * 100))%", "Good time for a break.") } else if b > 0.3 { warned = false }
        if let t = bannerEnds, now > t { bannerEnds = nil; by["banner"]?.open = false }
        tuneTick(now); if by["home"]!.open || by["weather"]!.open, seconds % 300 == 0 { sky.read() }
        if by["film"]!.open { if now - scrubAt > 0.8 { scrub = nil }; redraw("filmbar"); keepPlace() }; if by["play"]!.open { redraw("play") }
        redraw("clock"); if by["home"]!.open, Int(Date().timeIntervalSince1970) % 60 < 2 { redraw("home") }; if by["center"]!.open, Int(Date().timeIntervalSince1970) % 60 < 2 { redraw("center") }; if setupStep == 2 { redraw("setup") }; if by["fit"]!.open, page == 3, deep { redraw("fit") }
    }
    private func pullVideo() {
        guard by["film"]!.open, let o = playerOut, !pullSpatial() else { return }
        let t = o.itemTime(forHostTime: CACurrentMediaTime())
        if o.hasNewPixelBuffer(forItemTime: t), let p = o.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) { playerTex = gfx.texture(from: p); by["film"]?.mediaAspect = filmShape(Float(CVPixelBufferGetWidth(p)) / Float(CVPixelBufferGetHeight(p))) }
    }
    // MARK: dark rooms
    /// when the room is dark the light starts at your feet and spreads out. It fades away when the real lights come on.
    private func nightTurn(_ dt: Float) {
        let dark = set.nightLight && camera.lensNow == .walk && camera.light < (gfx.night > 0.02 ? 220 : 130)
        gfx.night += ((dark ? 1 : 0) - gfx.night) * min(1, dt * (dark ? 0.7 : 1.4))
        gfx.nightReach = gfx.night < 0.01 ? 0.3 : min(9, gfx.nightReach + dt * 1.3)
        gfx.floorY = camera.floor ?? head.position.y - 1.35
        let now = CACurrentMediaTime()
        if let t = camera.lost, camera.lensNow == .walk, now - t > 1.5, now - toldDark > 20 { toldDark = now; banner("exclamationmark.triangle", "I've lost track of where you are", camera.light < 130 ? "Stop walking and turn on a light." : "Stop walking and look around slowly.") }
    }

    // MARK: zoom, drawn in the air with two hands
    private func corners() -> (V3, V3) { (head.position + hands[0].dir * 1.0, head.position + hands[1].dir * 1.0) }
    /// true while both hands are drawing a box. Held still for two seconds it opens as a zoom window.
    private func drawing(_ now: Double) -> Bool {
        if by["board"]?.open == true { boxSince = nil; return false }
        let a = hands[0], b = hands[1]
        guard a.want, b.want, a.drag == nil, b.drag == nil, !a.palm, !b.palm, now - a.seen < 0.35, now - b.seen < 0.35 else { boxSince = nil; boxDone = false; return false }
        a.pinched = true; b.pinched = true; a.visible = false; b.visible = false; a.aimedAt = -10; b.aimedAt = -10
        if boxDone { return true }
        let p = angles(a.dir), q = angles(b.dir), size = V2(abs(wrap(p.yaw - q.yaw)), abs(p.pitch - q.pitch))
        if boxSince == nil || simd_length(size - boxSize) > 0.05 || simd_length(a.dir - boxFrom) > 0.06 { boxSince = now; boxSize = size; boxFrom = a.dir }
        if now - boxSince! > 2, size.x > 0.1, let z = by["zoom"] {
            boxDone = true; boxSince = nil
            z.w = clamp(size.x * 1.35, 0.3, 1.1); z.h = clamp(max(size.y, size.x * 0.45) * 1.35, 0.2, 0.8); z.zoom = 2.5; z.scale = 1
            z.open = true; free(z); z.pos = head.position + simd_normalize(a.dir + b.dir) * 1.0; z.shownPos = z.pos; z.facing = head.position; tick(.open)
        }
        return true
    }
    /// the box while you draw it. It fills in as you hold still.
    private func box(_ out: inout [Quad], _ now: Double) {
        guard let t = boxSince else { return }
        let (a, b) = corners(), mid = (a + b) / 2, m = M4(at: mid, facing: head.position), i = m.inverse, p = i.move(a), q = i.move(b)
        let w = max(0.03, abs(p.x - q.x)), h = max(0.03, abs(p.y - q.y)), c = Palette.at(set.accentColor), k = clamp(Float(now - t) / 2, 0, 1), line: Float = 0.004
        func bar(_ x: Float, _ y: Float, _ w: Float, _ h: Float, _ a: Float) {
            var u = QuadU(); u.size = V4(w, h, min(w, h) / 2, 0); u.look = V4(a, 0, 0, 1); u.tint = V4(c.r, c.g, c.b, 0); u.extra = V4(0, 0, 0, 0); u.look.y = 6; u.hoverFix = V4(0, 0, 0, 0)
            out.append(Quad(u: u, model: m * M4(at: V3(x, y, 0)), tex: nil))
        }
        bar(0, h / 2, w, line, 1); bar(0, -h / 2, w, line, 1); bar(-w / 2, 0, line, h, 1); bar(w / 2, 0, line, h, 1)
        bar(-w / 2 + w * k / 2, -h / 2 - 0.016, max(line, w * k), line * 2, 1)
    }
    // MARK: hands
    private func gotHands(_ all: [HandSample], _ t: Double) {
        let now = CACurrentMediaTime(); handLag += (Float(now - t) - handLag) * 0.1
        // far away hands belong to someone else, and the same hand is sometimes reported twice
        var s: [HandSample] = []
        for h in all where h.size > 0.07 { if !s.contains(where: { simd_dot($0.dir, h.dir) > cosf(h.size * 0.45) }) { s.append(h) } }
        var used: [Int] = []
        for h in s {
            var j = -1, best: Float = 0.5
            for (n, k) in hands.enumerated() where !used.contains(n) && now - k.seen < 0.35 { let a = acosf(clamp(simd_dot(k.dir, h.dir), -1, 1)); if a < best { best = a; j = n } }
            if j < 0 { j = h.side > 0 ? 0 : 1; if used.contains(j) || now - hands[j].seen < 0.35 { j = 1 - j }; if used.contains(j) || now - hands[j].seen < 0.35 { continue } }
            used.append(j)
            let k = hands[j]; k.take(h, now: now, easy: set.easyPinch)
            k.flips = k.flips.filter { now - $0 < 0.7 * Double(set.flips) + 0.5 }
            if set.flipBack, k.flips.count >= set.flips * 2 { k.flips = []; recenter() }
            // an open palm turned to your face is its own thing. While it lasts that hand doesn't point or press.
            let flat = min(h.thumbTo[0], h.thumbTo[1]) > 0.5 || k.palm
            // turn that palm over and the time shows, with your controls behind it
            let turnedOver = k.sign < 0 && k.drag == nil && !k.pinched && (k.wristFrom != nil || acosf(clamp(simd_dot(k.dir, k.palmDir), -1, 1)) < 0.3)
            if k.back { k.back = turnedOver && now - k.backAt < 3.5 } else if turnedOver, now - k.palmSeen < 0.9, k.palmSeen > 0 { k.back = true; k.backAt = now; k.touch = -1 }
            if k.back {
                k.want = false; k.armed = false; k.count = 0; k.palm = false; let m = min(h.thumbTo[0], h.gap), on = Hand.touches(0.9, set.easyPinch)
                if m < on, now - k.backAt > 0.3 { if k.wristFrom == nil { k.wristFrom = k.dir; k.wristMoved = 0; loudFrom = loud; tick(.press) }; k.backAt = max(k.backAt, now - 1) } else if m > on * 1.3, k.wristFrom != nil { wristDone(k, now) }
                if let f = k.wristFrom { let d = wrap(angles(f).yaw - angles(k.dir).yaw); k.wristMoved = max(k.wristMoved, abs(d)); if k.wristMoved > 0.035, let v = loudFrom { loud = v + d * 2.2; pillDrawn = "" } }; continue
            }
            k.palm = k.sign > 0 && now - k.palmAt > 0.3 && k.drag == nil && !k.pinched && flat && (h.open > 1.35 || (k.palm && h.open > 0.95))
            if k.palm {
                k.palmSeen = now; k.palmDir = k.dir
                k.want = false; k.armed = false; k.count = 0
                let touch = Hand.touches(0.9, set.easyPinch), m = h.thumbTo.enumerated().min { $0.element < $1.element }!, real = h.reach > 0.3 || h.span > 0.3
                let index = m.offset < 2
                if m.element < touch, real, k.touch < 0, now - k.palmAt > 0.45 { k.touch = m.offset; if index { goHome() } else if set.shortcuts { tick(.press); act(set.fingers[m.offset]) } }
                else if m.element > touch * 1.4 { k.touch = -1 }
            } else { k.touch = -1 }
        }
    }
    /// A pinch on your wrist opens the controls. Sliding it changes the volume instead
    func wristDone(_ k: Hand, _ now: Double) { k.wristFrom = nil; loudFrom = nil; k.back = false; k.palmSeen = -10; k.freeAt = now + 0.5; pillDrawn = ""; if k.wristMoved < 0.035 { toggleCenter() } }
    func runWrist(_ now: Double) { for h in hands where h.wristFrom != nil && now - h.seen > 0.25 { wristDone(h, now) } }
    /// Where the dot is. At your fingertips, in the middle of your view, or moved like a trackpad.
    private func steer(_ h: Hand, _ now: Double, _ dt: Float) {
        if set.aim == 0 {
            h.aim = h.point(shownTime)
            // over the keyboard the dot is your pointing finger by itself, the way you'd type on a real one
            if h !== pad, !h.pinched, by["keys"]?.open == true {
                // while you close a pinch it holds still instead of following the finger down
                let f = simd_normalize(h.aim - h.off + h.fingerOff)
                if look(f)?.panel.id == "keys" { h.aim = f }
            }
            return
        }
        let f = angles(head.forward), a = angles(h.dir)
        if set.aim == 1, !h.pinched { h.yaw = f.yaw; h.pitch = f.pitch; h.lastYaw = a.yaw; h.lastPitch = a.pitch; h.aimedAt = now; h.aim = direction(h.yaw, h.pitch); return }
        if now - h.aimedAt > 0.6 { h.yaw = a.yaw; h.pitch = a.pitch; h.lastYaw = a.yaw; h.lastPitch = a.pitch; h.pace = 0 }
        let dy = wrap(a.yaw - h.lastYaw), dp = a.pitch - h.lastPitch; h.lastYaw = a.yaw; h.lastPitch = a.pitch; h.aimedAt = now
        h.pace += ((dy * dy + dp * dp).squareRoot() / dt - h.pace) * 0.3
        let calm: Float = h.pinched ? 1 : 1 - 0.85 * clamp(h.closing * 1.7 - 0.4, 0, 1)
        let g = (0.45 + set.dotSpeed * 0.19) * (1 + min(1.4, h.pace * 1.1)) * calm * (h.sticky && !h.pinched ? 0.6 : 1)
        h.yaw = wrap(h.yaw + dy * g); h.pitch += dp * g
        h.yaw = f.yaw + clamp(wrap(h.yaw - f.yaw), -0.62, 0.62); h.pitch = clamp(f.pitch + clamp(h.pitch - f.pitch, -0.62, 0.5), -1.35, 1.35)
        h.aim = direction(h.yaw, h.pitch)
    }
    struct Spot { var panel: Panel, part: Part, u: V2, local: V2, dist: Float }
    private func look(_ d: V3) -> Spot? {
        var best: Spot?, rim: Spot?
        for p in panels where p.open || (p.isDock && p.fade > 0.5) {
            if p.id == "banner" || p.id == "caption" || p.unfoldAt != nil { continue }   // messages never get in the way of what's behind them
            guard let (l, t) = land(d, p), t > 0.1, best == nil || t < best!.dist else { continue }
            // a bar that's put away isn't there to press, but reaching for it brings it out
            if p.tucked { if abs(l.x) <= p.w / 2 + 0.02, abs(l.y) <= p.h / 2 + 0.02 { p.wakeAt = last }; continue }
            let k = sizeOf(p)
            var part: Part?
            // a 3D file can be any size, so its handles are measured in the room, not in the window
            let g: Float = p.id == "model" ? k : 1, r = l * g, pw = p.w * g, ph = p.h * g, by = -ph / 2 - 0.036
            if p.barred {
                let bends = p.id != "center" && p.id != "setup", ax = abs(r.x), ay = abs(r.y)
                if bends, abs(ax - pw / 2 - 0.008) < 0.034, abs(r.y + ph / 2 + 0.008) < 0.034 { part = .corner; p.gripAt = V2(r.x < 0 ? -1 : 1, -1) }
                else if p.id != "setup", abs(r.x + 0.1) < 0.03, abs(r.y - by) < 0.032 { part = .close }
                else if canWall(p), abs(r.x - 0.1) < 0.03, abs(r.y - by) < 0.032 { part = .wall }
                else if abs(r.x) < 0.07, abs(r.y - by) < 0.032 { part = .bar }
                // any edge stretches it that way: the sides across, the top and bottom up and down
                else if bends, p.wall == nil, ax - pw / 2 > -0.004, ax - pw / 2 < 0.03, ay < ph / 2 - 0.03 { part = .side; p.gripAt = V2(r.x < 0 ? -1 : 1, 0) }
                else if bends, p.wall == nil, ay - ph / 2 > -0.004, ay - ph / 2 < 0.034, ax < pw / 2 - 0.03, r.y > 0 || ax > 0.14 { part = .tall; p.gripAt = V2(0, r.y < 0 ? -1 : 1) }
            }
            if part == nil, abs(l.x) <= p.w / 2, abs(l.y) <= p.h / 2 { part = .body }
            // the air just around a window is a handle too
            if part == nil, p.barred, abs(r.x) < pw / 2 + 0.03, abs(r.y) < ph / 2 + 0.045, rim == nil || t < rim!.dist { rim = Spot(panel: p, part: .bar, u: V2(l.x / p.w + 0.5, 0.5 - l.y / p.h), local: l, dist: t) }
            if let part { best = Spot(panel: p, part: part, u: V2(l.x / p.w + 0.5, 0.5 - l.y / p.h), local: l, dist: t) }
        }
        return best ?? rim
    }
    func canWall(_ p: Panel) -> Bool { set.walls && camera.lensNow == .walk && p.id != "center" && p.id != "setup" && p.id != "keys" }
    func sizeOf(_ p: Panel) -> Float { p.id == "model" ? p.scale * p.pop : p.id == "center" ? p.pop : p.id == "keys" ? p.scale * min(1.2, set.windowSize / 10) * p.pop : p.scale * (p.isDock ? 0.5 + set.windowSize / 20 : set.windowSize / 10) * p.pop }

    func handle(_ h: Hand, _ now: Double, _ dt: Float) {
        let other = h === hands[0] ? hands[1] : hands[0]
        guard now - h.seen < (h.pinched ? 0.45 : 0.2) else { if h.pinched { letGo(h, now, lost: true) }; h.visible = false; h.drag = nil; h.pinched = false; h.want = false; h.trail = []; return }
        if h.palm || h.back { h.visible = false; if h.pinched { letGo(h, now, lost: true) }; h.pinched = false; h.aimedAt = -10; h.trail = []; return }
        // a hand that just came into view settles first, so it can't press on its way in
        if h !== pad, !h.pinched, now - h.born < 0.14 { h.visible = false; return }
        let keys = by["keys"]?.open == true
        if !keys, h !== pad, !h.pinched, !h.want, other.pinched, other.drag != nil { h.visible = false; h.aimedAt = -10; return }
        if set.aim == 1, !keys, h === hands[1], now - hands[0].seen < 0.26, !h.pinched { h.visible = false; return }
        if !handsOff, h !== pad, writes(h, other, now) { return }
        if h === pad { h.aim = direction(h.yaw, h.pitch); h.closing = 0 } else { steer(h, now, dt) }
        var s = look(h.aim), hit = s.flatMap { $0.part == .body ? $0.panel.button(at: $0.u) : nil }
        // a button stays lit until the dot is clearly off it, so it never flickers between two
        if let q = s, q.part == .body, q.panel.id == h.litPanel, let r = h.litRect, hit?.rect != r, hit.map({ !r.contains($0.rect) }) ?? true, let c = q.panel.canvas, let b = q.panel.hits.first(where: { $0.rect == r }) {
            let x = CGFloat(q.u.x) * CGFloat(c.width), y = CGFloat(q.u.y) * CGFloat(c.height), e = -min(26, min(r.width, r.height) * 0.16)
            if r.insetBy(dx: e, dy: e).contains(CGPoint(x: x, y: y)) { hit = b }
        }
        // one finger taps the keys, no pinch needed
        if h !== pad, set.aim == 0, let d = h.tapped {
            h.tapped = nil
            if !h.pinched, h.closing < 0.8, now > h.freeAt + 0.1, let q = look(d), q.panel.id == "keys", q.part == .body, let b = q.panel.button(at: q.u) {
                push(q.panel, b); h.freeAt = now + 0.16; h.armed = false; h.want = false; h.trail = []
            }
        }
        // the key stays lit while your finger is on its way down
        if h !== pad, h.litPanel == "keys", s?.panel.id == "keys", h.fingerSpeed.y < -0.3, h.closing < 0.25, !h.pinched, let r = h.litRect, let q = s, let c = q.panel.canvas, abs(CGFloat(q.u.x) * CGFloat(c.width) - r.midX) < r.width * 0.55, let b = q.panel.hits.first(where: { $0.rect == r }) { hit = b }
        h.litPanel = hit != nil ? s?.panel.id ?? "" : ""; h.litRect = hit?.rect
        h.sticky = hit != nil; h.over = s?.panel.id ?? ""
        // hands off: only the controls listen
        if handsOff, h.drag == nil, h.over != "center" { h.visible = false; if h.pinched { h.pinched = false }; return }
        let quickKeys = s?.panel.fastPress == true
        if h.want, !h.pinched, now > h.freeAt {
            h.pinched = true
            // what was lit just before your fingers closed
            if h !== pad, let was = h.trail.last(where: { now - $0.0 > (quickKeys ? 0.03 : 0.06) }) ?? h.trail.first, was.1 == nil || was.1!.panel.open || was.1!.panel.isDock { s = was.1; hit = was.2 }
            if s == nil, catchStar(h.aim) { h.freeAt = now + 0.05 }
            if let s {
                touched(s.panel); let a = angles(h.aim), rel = s.panel.pos - head.position, pa = angles(simd_normalize(rel)), p = s.panel
                h.drag = Hand.Drag(panel: p, part: s.part, local: s.u, yaw0: a.yaw, pitch0: a.pitch, yaw: a.yaw, pitch: a.pitch, offYaw: wrap(pa.yaw - a.yaw), offPitch: pa.pitch - a.pitch, size0: h.size, dist0: simd_length(rel), scale0: p.scale, since: now, hit: hit)
                h.drag!.grip = s.local; if s.part.stretches { h.drag!.m0 = p.model; h.drag!.k0 = sizeOf(p); h.drag!.w0 = p.w; h.drag!.h0 = p.h; h.drag!.pos0 = p.pos; h.drag!.facing0 = p.facing }
                if s.part == .body {
                    if hit?.slide != nil { h.drag!.part = .slide }
                    // keys answer the moment you pinch. Everything else answers when you let go, so the same pinch can pick the window up
                    else if let b = hit, quickKeys || b.repeats { push(p, b); h.drag!.part = b.repeats ? .body : .done; h.drag!.moved = 1; h.drag!.repeatAt = b.repeats ? now + 0.45 : 0 }
                    else if let b = hit { p.hitRect = b.rect; p.flash = 0.6 }
                    else { p.onPointer?(s.u, true) }
                }
            }
        } else if !h.want, h.pinched { letGo(h, now) }
        if !h.pinched { h.trail.append((now, s, hit)); if h.trail.count > 12 { h.trail.removeFirst() } }
        if let s, s.part == .body {
            let q = s.panel; if s.u.y > 0.86 { q.edgeAt = now }
            for c in panels where c.parent === q && c.open && c.tucked { if c.side ? s.u.x < 0.07 : s.u.y < 0.1 { c.wakeAt = now } }
            if q.parent != nil { q.wakeAt = now }
        }
        if let s, h.drag == nil {
            switch s.part { case .body: s.panel.hot = true; case .corner, .side, .tall: s.panel.cornerHot = true; case .wall: s.panel.wallHot = true; case .close: s.panel.closeHot = true; default: s.panel.barHot = true }
            if let b = hit { s.panel.hover = b.rect }
            if s.part == .body { s.panel.onPointer?(s.u, false) }
        } else if let d = h.drag { if d.part == .bar { d.panel.barHot = true }; if d.part.stretches { d.panel.cornerHot = true }; if d.part == .slide, let b = d.hit { d.panel.hover = b.rect } }
        rest(h, s, hit, now)
        if h.drag != nil { pull(h, other, s, now) }
        h.visible = true; h.at = s.map { $0.dist - 0.01 } ?? 1.1
        h.show += ((s != nil || h.pinched ? 1 : 0.45) - h.show) * 0.2
        h.press += (max(h.pinched ? 1 : h.closing * 0.5, h.rested ? 0 : restAmount(h, now)) - h.press) * 0.45
    }
    private func restAmount(_ h: Hand, _ now: Double) -> Float { set.holdStill && h.restRect != nil ? clamp(Float(now - h.restSince - 0.15) / 0.65, 0, 1) : 0 }
    private func rest(_ h: Hand, _ s: Spot?, _ hit: Hit?, _ now: Double) {
        guard set.holdStill, !h.pinched, let s, let b = hit else { h.restRect = nil; return }
        if h.restRect != b.rect || h.restPanel != s.panel.id { h.restRect = b.rect; h.restPanel = s.panel.id; h.restSince = now; h.rested = false }
        else if !h.rested, now - h.restSince > 0.8 { h.rested = true; push(s.panel, b) }
    }
    func push(_ p: Panel, _ b: Hit) { p.hitRect = b.rect; p.flash = 1; sound.pan = clamp(wrap(angles(head.forward).yaw - angles(simd_normalize(p.shownPos - head.position)).yaw) * 1.1, -0.7, 0.7); if set.taps { tapper.impactOccurred(intensity: p.id == "keys" ? 0.55 : 0.75); tapper.prepare() }; tick(p.id == "keys" ? .key : .press); b.action(); if p.open || p.isDock { p.stale = true } }
    private func letGo(_ h: Hand, _ now: Double, lost: Bool = false) {
        h.pinched = false; h.freeAt = now + (h.drag?.panel.fastPress == true ? 0.04 : 0.12); h.trail = []
        guard let d = h.drag else { return }; h.drag = nil
        let p = d.panel
        if d.part == .body { p.onPointer?(d.local, false); if p.onScroll != nil, d.moved > 0.035 { p.fling = d.fling } }
        if d.part == .bar, d.moved > 0.012, p.wall == nil {   // let go while moving and it glides on a little, then settles facing you
            let v = d.fling, s = simd_length(v); if s > 0.7, !lost { let r = p.pos - head.position, q = angles(simd_normalize(r)), m = v / s * min(0.5, s * 0.16); p.pos = head.position + direction(q.yaw + m.x, clamp(q.pitch + m.y, -1, 1.2)) * simd_length(r); p.facing = head.position; p.pinAt = nil }
            tick(.drop); tidy(p)
        }
        if d.part.stretches { p.stale = true; reshape(p); p.facing = head.position; tidy(p); saveWindows() }
        if d.part == .slide { redrawAll(); saveWindows() }
        // a hand that left the picture never counts as a press
        guard !lost, d.moved < (d.part == .body && p.onScroll != nil ? 0.035 : 0.07) else { saveWindows(); return }
        switch d.part {
        case .close: if p.closeGlow < 0.3 { break }; p.id == "center" ? toggleCenter() : show(p.id, false)
        case .wall: if p.id == "model" { standOnFloor() } else { toWall(p) }
        case .body: if let b = d.hit { push(p, b) } else if p.onTap != nil { tick(.press); p.onTap?(d.local) }
        case .slide: if let b = d.hit, d.moved < 0.025 { push(p, b) }
        default: break
        }
    }
    private func pull(_ h: Hand, _ other: Hand, _ s: Spot?, _ now: Double) {
        guard var d = h.drag else { return }
        let a = angles(h.aim), p = d.panel, dy = wrap(a.yaw - d.yaw), dp = a.pitch - d.pitch
        d.moved = max(d.moved, (powf(wrap(a.yaw - d.yaw0), 2) + powf(a.pitch - d.pitch0, 2)).squareRoot())
        // both hands on one window: it stops being a press or a scroll and becomes a stretch
        if let o = other.drag, (o.panel.parent ?? o.panel) === (p.parent ?? p), d.part == .body, d.repeatAt == 0, [.body, .bar].contains(o.part), (p.parent ?? p).barred, !["board", "keys"].contains(p.id), h !== pad, other !== pad {
            if let live = p.onPointer { live(d.local, false) }; d.panel = p.parent ?? p; d.part = .bar; d.hit = nil; d.moved = 1; d.far0 = 0; p.flash = 0; d.grip = land(h.aim, d.panel)?.0 ?? V2(0, 0); d.yaw = a.yaw; d.pitch = a.pitch; h.drag = d; lifted(d.panel); return
        }
        if let o = other.drag, o.panel === p, d.part == .bar || d.part == .corner, o.part == .bar || o.part == .corner {
            // pull apart to make it bigger, together to make it smaller
            if h === hands[0] { let sep = acosf(clamp(simd_dot(h.dir, other.dir), -1, 1)); if d.far0 == 0 { d.far0 = max(0.05, sep); d.scale0 = p.scale }; p.scale = clamp(d.scale0 * sep / d.far0, p.id == "model" ? 0.02 : 0.4, 3) }
            // when one hand lets go, the other carries on from here
            let rel = p.pos - head.position, pa = angles(simd_normalize(rel)); d.offYaw = wrap(pa.yaw - a.yaw); d.offPitch = pa.pitch - a.pitch; d.dist0 = simd_length(rel); d.size0 = h.size; d.far = 1; d.fling = V2(0, 0); d.grip = land(h.aim, p)?.0 ?? d.grip; d.part = .bar; d.moved = 1
        } else if d.part == .slide, let b = d.hit, let go = b.slide, let c = p.canvas, let l = look(h.aim, on: p) {
            let q = V2(l.x / p.w * Float(c.width) / Float(b.rect.width), -l.y / p.h * Float(c.height) / Float(b.rect.height))
            if d.moved > 0.012, let was = d.last { go(q - was); if now - d.painted > 0.05 { d.painted = now; p.repaint(set) } }
            d.last = q
        } else if d.part == .body, d.repeatAt > 0 {
            if now > d.repeatAt, let b = d.hit, b.repeats { d.repeatAt = now + 0.07; push(p, b) }
        } else if d.part == .body, grabs(p, d, now) {
            // it comes along from right where you took it
            let q = p.parent ?? p, rel = q.pos - head.position, pa = angles(simd_normalize(rel))
            d.panel = q; d.part = .bar; d.local = V2(0.5, 0.5); d.hit = nil; d.grip = land(h.aim, q)?.0 ?? V2(0, 0); d.offYaw = wrap(pa.yaw - a.yaw); d.offPitch = pa.pitch - a.pitch; d.dist0 = simd_length(rel); d.scale0 = q.scale; d.size0 = h.size; d.far = 1; d.far0 = 0; d.moved = 1; d.fling = V2(0, 0)
            if let live = p.onPointer { live(d.local, false) }; q.flash = 0; p.flash = 0; lifted(q)
        } else if d.part == .body, p.isPlanet || p.id == "model" { p.spin += dy * -5 }
        else if d.part == .body, let live = p.onPointer { if let s, s.panel === p { d.local = s.u; live(s.u, true) } }
        else if d.part == .body, let scroll = p.onScroll {
            if d.moved > 0.035 { let page = p.id == "web" || p.id == "claude", z = page ? patch(p) : nil; p.scrollAt = d.local; let v = z.map { V2(dy / ($0.w * 2), dp / ($0.h * 2)) * 1.15 } ?? V2(dy * 1.6, dp * 2.4); scroll(v); d.fling += (v - d.fling) * 0.35 }
        } else if d.part.stretches {
            // The opposite side stays exactly where it is, and what you hold stays under your fingers
            func spot() -> V2? { let z = V3(d.m0.columns.2.x, d.m0.columns.2.y, d.m0.columns.2.z), o = d.m0.position - head.position, den = simd_dot(z, h.aim); guard den < -0.05 else { return nil }; let q = d.m0.inverse.move(head.position + h.aim * (simd_dot(o, z) / den)); return V2(q.x, q.y) / d.k0 }
            if let q = spot() {
                if d.far0 == 0 { d.far0 = 1; d.from = q; d.scale0 = p.scale }
                let sx: Float = d.part == .tall ? 0 : d.grip.x < 0 ? -1 : 1, sy: Float = d.part == .side ? 0 : d.grip.y < 0 ? -1 : 1, dx = (q.x - d.from.x) * sx, dy = (q.y - d.from.y) * sy; var c = V2(0, 0)
                if p.fixedShape || !set.freeShape {
                    let g = 1 + (d.part == .side ? dx / d.w0 : d.part == .tall ? dy / d.h0 : (dx * d.w0 + dy * d.h0) / (d.w0 * d.w0 + d.h0 * d.h0)); p.scale = clamp(d.scale0 * g, p.id == "model" ? 0.02 : 0.4, 3); let r = p.scale / d.scale0 - 1; c = V2(sx * r * d.w0 / 2, sy * r * d.h0 / 2); if p.id == "model" { redraw("modelbar"); c = V2(0, 0) }
                } else {
                    if sx != 0 { p.w = clamp(d.w0 + dx, p.least.x, 2.4) }; if sy != 0 { p.h = clamp(d.h0 + dy, p.least.y, 1.6) }; c = V2(sx * (p.w - d.w0) / 2, sy * (p.h - d.h0) / 2)
                    if now - d.painted > 0.045 { d.painted = now; p.stale = true }
                }
                if p.wall == nil { let to = d.m0.move(V3(c.x * d.k0, c.y * d.k0, 0)); p.pos = to; p.shownPos = to; p.facing = d.facing0 + (to - d.pos0); p.pinAt = nil }
            }
            d.moved = 1
        } else if d.part == .bar, d.moved > 0.012 {
            d.fling += (V2(dy, dp) / max(0.004, Float(now - d.painted)) - d.fling) * 0.3; d.painted = now
            // only the bar moves a window. Small changes in how big your hand looks don't push it in and out
            let r = d.size0 / max(0.02, h.size), want: Float = r > 1.13 ? r / 1.13 : r < 0.88 ? r / 0.88 : 1
            d.far += (want - d.far) * 0.12
            let dist = clamp(d.dist0 * powf(d.far, 1.2), 0.45, 4)
            let way = direction(a.yaw + d.offYaw, clamp(a.pitch + d.offPitch, -1.1, 1.3)), hit = canWall(p) && p.id != "model" ? wall(way) : nil
            if p.wall != nil {
                // on a wall it slides along the wall. Pull your hand back to take it off
                if let (w, t) = hit, d.far > 0.84 { stick(p, w, way, t) } else if d.far <= 0.84 { free(p); p.scale = p.freeScale; d.dist0 = p.freeDist / max(0.3, powf(d.far, 1.2)); p.facing = head.position; tick(.press) }
            } else {
                // it stops in front of a wall. Keep pushing into it and it lies flat
                let stop = hit.map { $0.1 - 0.06 }, pushing = stop != nil && dist > stop! * 1.12 && d.far > 1.05
                if pushing { d.wallSince = d.wallSince ?? now } else { d.wallSince = nil }
                if let (w, t) = hit, let q = d.wallSince, now - q > 0.4 { p.freeScale = p.scale; p.freeDist = min(1.25, t * 0.8); stick(p, w, way, t); tick(.press) }
                else { p.pos = head.position + way * max(0.4, min(dist, stop ?? 9)); p.facing = head.position; p.pinAt = nil }
            }
        }
        d.yaw = a.yaw; d.pitch = a.pitch; h.drag = d
    }
    /// Whether this pinch is picking the window up. On most windows any drag does it. On pages that scroll, hold still for a moment first, like moving an app on your phone
    private func grabs(_ p: Panel, _ d: Hand.Drag, _ now: Double) -> Bool {
        let q = p.parent ?? p; guard !q.isDock, q.id != "board", q.id != "banner", d.repeatAt == 0 else { return false }
        if p.onScroll != nil || p.onPointer != nil || p.isPlanet || p.id == "model" { return d.moved < 0.022 && now - d.since > 0.42 }
        return d.moved > 0.03
    }
    private func lifted(_ p: Panel) { if set.taps { tapper.impactOccurred(intensity: 0.5); tapper.prepare() }; tick(.lift) }
    /// where a direction lands on one window's plane, even past its edges
    func look(_ d: V3, on p: Panel) -> V2? { land(d, p)?.0 }
    /// how curved a window is, as 1 over its radius. At 10 every part of it is the same distance from you
    func curveOf(_ p: Panel) -> Float {
        let q = p.parent ?? p; guard q.canCurve, q.wall == nil, set.curve > 0.2, !(direct && q.id == "web") else { return 0 }
        return set.curve / 10 / max(0.5, simd_length(q.facing - q.shownPos))
    }
    /// where a look lands on a window, flat or curved, and how far away that is
    func land(_ d: V3, _ p: Panel) -> (V2, Float)? {
        let m = p.model, X = V3(m.columns.0.x, m.columns.0.y, m.columns.0.z), Y = V3(m.columns.1.x, m.columns.1.y, m.columns.1.z), Z = V3(m.columns.2.x, m.columns.2.y, m.columns.2.z)
        let o = head.position - p.shownPos, den = simd_dot(Z, d), k = sizeOf(p), c = curveOf(p)
        if c < 0.001 { if den > -0.05 { return nil }; let t = -simd_dot(o, Z) / den, q = o + d * t; return (V2(simd_dot(q, X), simd_dot(q, Y)) / k, t) }
        let r = 1 / c, ox = simd_dot(o, X), oz = simd_dot(o, Z) - r, dx = simd_dot(d, X), a = dx * dx + den * den, b = ox * dx + oz * den, h = b * b - a * (ox * ox + oz * oz - r * r)
        guard h > 0, a > 1e-5 else { return nil }
        let t = (-b + h.squareRoot()) / a, x = ox + t * dx, z = oz + t * den; guard z < 0 else { return nil }
        return (V2(atan2f(x, -z) * r, simd_dot(o, Y) + t * simd_dot(d, Y)) / k, t)
    }

    // MARK: putting it on screen
    private func lay(_ now: Double, _ dt: Float) {
        layRail(now)
        let f = angles(head.forward), dock = by["dock"]!
        // the dock stays put in the room. It glides over only once you've turned or walked away from it
        let off = wrap(f.yaw - dock.home.x), walked = V2(head.position.x - dockAt.x, head.position.z - dockAt.z)
        if abs(off) > 0.75 || simd_length(walked) > 0.3 || abs(head.position.y - dockAt.y) > 0.22 { dockMoves = true }
        if dockMoves { let k = min(1, dt * 4); dock.home.x = wrap(dock.home.x + off * k); dockAt += (head.position - dockAt) * k; if abs(off) < 0.03, simd_length(head.position - dockAt) < 0.02 { dockMoves = false } }
        dock.pos = dockAt + direction(dock.home.x, -0.6 + set.dockHeight * 0.028 + (split ? 0 : 0.12)) * 1.22; dock.facing = dockAt; if simd_length(dock.shownPos - dock.pos) > 0.6 { dock.shownPos = dock.pos }
        if f.pitch < -0.2 || dock.hot { dockLow = now }
        dockOn = helloAt == nil && game.part == .off && by["setup"]?.open != true && !handsOff && ((set.dock == 0 && !cinemaOn) || (set.dock != 2 && now - dockLow < 0.8))
        let now3 = panels.contains { $0.wall != nil } ? camera.walls() : []
        let held = Swift.Set((hands + [pad]).compactMap { $0.drag?.part == .bar ? $0.drag!.panel.id : nil }); for p in panels { p.held = held.contains(p.id) && p.barred }
        for p in panels where p.parent == nil {
            if let id = p.wall, let w = now3.first(where: { $0.id == id }) { let q = w.place.move(p.onWall); if simd_length(q - p.pos) > 0.008 { p.pos = q }; p.facing = p.pos + w.normal }
            else if p.open, !p.isDock, !held.contains(p.id), camera.lensNow == .walk {
                // pinned to the room itself, so it doesn't slide as you walk
                let pin = camera.pinned(p.id)
                if p.pinAt != p.pos || pin == nil { if camera.settled { p.pinAt = p.pos; camera.pin(p.id, p.pos) } }
                else if let q = pin, simd_length(q - p.pos) > 0.004 { let m = q - p.pos; p.pos = q; p.facing += m; p.pinAt = q }
            } else if !p.open, p.pinAt != nil { p.pinAt = nil; camera.pin(p.id, nil) }
            if simd_length(p.fling) > 0.0004, let go = p.onScroll { go(p.fling); p.fling *= expf(-dt * 3.2) } else { p.fling = V2(0, 0) }
        }
        tuck(now)
        for p in panels {
            let on = p.isDock ? dockOn : p.open && !p.tucked
            p.fade += ((on ? 1 : 0) - p.fade) * (1 - expf(-dt * (on ? 13 : 16)))
            if p.parent != nil { ride(p) } else { p.shownPos += (p.pos - p.shownPos) * (1 - expf(-dt * (held.contains(p.id) ? 60 : 13))) }
            // one spring for everything: opens from where you pressed, lifts a little in your hand, and eases away when it closes. It can turn round at any moment
            let rest: Float = on ? (p.held ? 1.035 : 1) : 0.9
            if p.parent != nil { p.pop = 1 } else if !on, p.fade < 0.02 { p.pop = 0.86; p.popSpeed = 0 } else { let h = min(dt, 0.03) / 2; for _ in 0..<2 { p.popSpeed += ((rest - p.pop) * 210 - p.popSpeed * 23) * h; p.pop += p.popSpeed * h } }
            p.hoverGlow += ((p.hover != nil ? 1 : 0) - p.hoverGlow) * (1 - expf(-dt * 20)); if let r = p.hover { p.hoverRect = r }
            if p.barHot || p.closeHot || p.wallHot { p.edgeAt = now }; let asked = now - p.edgeAt < 0.9 || now - p.openedAt < 2.2 || p.wall != nil && p.hot
            p.cornerGlow += ((p.cornerHot ? 1 : 0) - p.cornerGlow) * (1 - expf(-dt * 14))
            p.closeGlow += ((asked && !p.held ? 1 : 0) - p.closeGlow) * (1 - expf(-dt * (asked ? 12 : 6)))
            let pressed = hands.contains { $0.pinched && $0.drag?.panel === p && $0.drag?.part == .body && $0.drag?.hit != nil }; p.flash = pressed ? max(p.flash, 0.7) : p.flash * expf(-dt * 7); p.spin += dt * (p.isPlanet || p.id == "portal" ? 0.05 : 0)
        }
    }
    /// tool bars come out when you reach for their edge, and leave once you're done with them
    private func tuck(_ now: Double) {
        for c in panels { if let p = c.parent, c.open {
            var on = now - c.wakeAt < 1.6 || now - p.openedAt < 2.4 || now - c.openedAt < 2.4 || c.hot
            switch c.id {
            case "boardbar", "modelbar": on = true
            case "webbar": on = on || browser.home || typingTo == "webbar" && by["keys"]?.open == true || webMore
            case "rail": on = true; if p.id != "home" { on = now - c.wakeAt < 1.6 || now - p.openedAt < 2.4 || c.hot }
            case "cweather", "cnotes", "cmusic", "cnext", "ctabs", "csearch": on = !cardHidden(c)
            case "filmbar": on = on || p.hot || player.rate == 0 || now - scrubAt < 2
            default: break
            }
            if p.unfoldAt != nil { on = false }; if p.hot, c.id == "filmbar" { c.wakeAt = now }
            if c.tucked == on { c.tucked = !on }
        } else if c.parent == nil { c.tucked = false } }
    }
    private func collect(_ now: Double) -> [Quad] {
        var out: [Quad] = []
        if !split, !sheet.isHidden { gfx.standing = nil; return out }   // the start screen stays clean
        let glass = Palette.at(set.glassColor).simd, dark = 0.06 + set.glassDark * 0.09, rim = set.rim / 5
        func base(_ p: Panel) -> QuadU {
            var u = QuadU(); u.look = V4(p.fade, p.hot && !p.isMedia ? 1 : 0, 0, set.glassBlur / 10); u.tint = V4(glass.x, glass.y, glass.z, dark); if p.id == "center" { u.tint = V4(0.86, 0.9, 1, 0.4); u.look.w = 0.5 }; u.extra = V4(rim, 0, 0, Float(now.truncatingRemainder(dividingBy: 1000))); u.bend.x = curveOf(p) * sizeOf(p); u.hoverFix = V4(set.bend / 10, p.isDock || p.parent != nil || ["banner", "center", "caption", "setup", "keys"].contains(p.id) ? 0 : 1, 0, 0); return u
        }
        let shown = panels.filter { $0.fade > 0.01 }.sorted { simd_length($0.shownPos - head.position) > simd_length($1.shownPos - head.position) }
        for p in shown {
            let k = sizeOf(p), m = p.model * M4(scale: k); var u = base(p)
            let front = simd_dot(V3(m.columns.2.x, m.columns.2.y, m.columns.2.z), head.position - p.shownPos) > 0
            func part(_ x: Float, _ y: Float, _ z: Float) -> M4 { m * M4(at: V3(x, y, z)) }
            if p.lamp {
                u.size = V4(p.w * 2.6, p.h * 2.6, 0, 13); let c = Stage.bulbs[lampColor[Int(String(p.id.last!)) ?? 0] % Stage.bulbs.count].1; u.color = V4(c.r, c.g, c.b, 0); out.append(Quad(u: u, model: m, tex: nil)); bars(p, m, front, base, &out); rest(p); continue
            }
            if p.isPlanet {
                u.size = V4(p.w, p.h, 0, 5); space(&u, p, now); u.more.w = p.w * (Stage.planets[planetAt].4 ? 0.205 : 0.44)
                out.append(Quad(u: u, model: m, tex: nil))
            } else {
                let shine = set.glow > 0.1 && p.canCurve && p.isMedia && (p.id == "film" || cinemaOn && p.id == cinemaId) ? media(p) : nil, edge: Float = shine != nil ? 1.1 : 0.3
                var sh = u; sh.size = V4(p.w + edge, p.h + edge, 0, 2); sh.extra.x = set.shadow; sh.hover = V4(edge, 0, 0, 0); sh.bend.y = p.id == "film" ? Float(film3D) : 0; sh.bend.z = shine != nil ? set.glow * (cinemaOn ? (set.place < 3 ? 0.045 : 0.09) : 0.08) : 0; out.append(Quad(u: sh, model: part(0, shine != nil ? 0 : -0.018, -0.012), tex: shine))
                if direct, p.id == "web" { bars(p, m, front, base, &out); rest(p); continue }   // the page itself is the window
                u.size = V4(p.w, p.h, p.corner * (0.25 + set.round * 0.15), p.isMedia ? 1 : 0); u.eye = V4(set.blend ? 1 : 0, 0, 0, set.edge > 0 ? 1 : 0)
                if p.unfoldAt != nil { unfold(p, &u, now); out.removeLast() }
                if let k = p.sky, !p.isMedia { u.more.z = 1; u.more.w = p.skyDay; u.color = k; u.uv = p.skyIn; if p.skyIn.z == 0 { u.uv = V4(0, 0, 0, 0) } }
                if p.isMedia, p.id == "web" { u.more.z = browser.slip } else if p.isMedia, p.id == "claude" { u.more.z = claude.slip }
                if p.id == "model" { if solid == nil { var u2 = u; u2.size = V4(p.w, p.h, 0.02, 0); u2.look.z = p.canvas?.texture != nil ? 1 : 0; out.append(Quad(u: u2, model: m, tex: p.canvas?.texture)) }; bars(p, m * M4(scale: 1 / max(0.01, k)), front, base, &out, k); rest(p); continue }
                if p.id == "portal" {
                    u.size = V4(p.w, p.h, p.corner * (0.25 + set.round * 0.15), 8); u.look.y = 0; space(&u, p, now)
                    out.append(Quad(u: u, model: m, tex: nil)); bars(p, m, front, base, &out); rest(p); continue
                }
                if p.id == "zoom", let shot = camera.shot() {
                    // the part of the camera picture behind this window, made larger
                    let back = shot.head.inverse, f: Float = camera.flipped ? -1 : 1
                    func spot(_ x: Float, _ y: Float) -> V2 { let c = back.move(m.move(V3(x / p.zoom, y / p.zoom, 0))), d = max(0.05, -c.z); return V2(shot.lens.z + c.x / d * shot.lens.x * f, shot.lens.w - c.y / d * shot.lens.y * f) }
                    let o = spot(0, 0), x = spot(p.w / 2, 0) - spot(-p.w / 2, 0), y = spot(0, -p.h / 2) - spot(0, p.h / 2)
                    u.size.w = 7; u.uv = V4(o.x, o.y, 0, 0); u.hover = V4(x.x, x.y, y.x, y.y); u.hoverFix.y = 0
                    out.append(Quad(u: u, model: m, tex: nil)); bars(p, m, front, base, &out); rest(p); continue
                }
                var t: MTLTexture? = p.canvas?.texture
                if p.isMedia, p.id == "laptop" || p.id == "film" || p.id == "web" || p.id == "claude" { t = media(p) ?? t; u.uv = V4(p.zoom, p.pan.x, p.pan.y, p.mediaAspect) }
                u.look.z = t != nil && front ? 1 : 0; if p.id == "film" { u.bend.y = Float(film3D) }
                if let c = p.canvas, c.width > 0 {
                    let r = p.hoverRect, q = CGFloat(p.w) / CGFloat(c.width)
                    u.hover = V4(Float(r.midX * q) - p.w / 2, Float(r.midY * q) - p.h / 2, Float(r.width * q), Float(r.height * q)); u.extra.y = p.hoverGlow
                    let k = p.hitRect, a = Palette.at(set.accentColor); u.hit = V4(Float(k.midX * q) - p.w / 2, Float(k.midY * q) - p.h / 2, Float(k.width * q), Float(k.height * q)); u.hitColor = V4(0.5 + a.r * 0.5, 0.5 + a.g * 0.5, 0.5 + a.b * 0.5, 0); u.hoverFix.z = p.flash
                    u.hoverFix.w = p.id == "keys" ? 0.85 : p.id == "board" ? 0.6 : 0.35
                }
                let r2 = p.id == "film" && filmStill == nil ? rightTex?.0 : nil
                if let q = reflection(p, u, t, r2) { out.append(q) }
                out.append(Quad(u: u, model: m, tex: t, right: r2))
            }
            bars(p, m, front, base, &out); rest(p)
        }
        gfx.standing = nil
        if let p = by["model"], p.fade > 0.02, let s = solid {
            let turn = M4(yaw: p.spin), b = Palette.at(set.accentColor)
            gfx.standing = Standing(solid: s, model: M4(at: p.shownPos) * turn * M4(scale: sizeOf(p)), turn: turn, color: V4(b.r, b.g, b.b, 1), cut: V4(s.size.y * (slice - 0.5) + 0.0001, 0.0002, p.fade, 0))
        }
        drawGame(&out, now); trace(&out, now); hello(&out, now); palms(&out, now); drawOrb(&out, now); gears(&out, now); box(&out, now)
        let pc = Palette.at(set.pointerColor)
        for h in hands + [pad] where h.visible {
            var u = QuadU(); h.small += ((h.litRect != nil ? 0.62 : 1) - h.small) * 0.25; let z = 0.036 * h.at * (0.5 + set.pointerSize * 0.13) * h.small; u.size = V4(z, z, 0, 3); u.extra.z = Float(set.pointerStyle); u.color = V4(pc.r, pc.g, pc.b, h.press); u.look.x = h.show
            // while you hold a window the dot belongs to it: it sits on the exact spot you took hold of, so the two can never drift apart
            if let d = h.drag, d.part == .bar || d.part.stretches, d.panel.open { let p = d.panel, k = sizeOf(p), c = curveOf(p); var g = d.grip; if d.part.stretches { g = V2(d.part == .tall ? g.x : p.w / 2 * (g.x < 0 ? -1 : 1), d.part == .side ? g.y : p.h / 2 * (g.y < 0 ? -1 : 1)) }
                let x = g.x * k, a = x * c, at = p.model.move(c > 0.001 ? V3(sinf(a) / c, g.y * k, (1 - cosf(a)) / c + 0.015) : V3(x, g.y * k, 0.015)); h.shown = simd_normalize(at - head.position); out.append(Quad(u: u, model: M4(at: at, facing: head.position), tex: nil)); continue }
            h.shown = simd_dot(h.shown, h.aim) < 0.97 ? h.aim : simd_normalize(h.shown + (h.aim - h.shown) * (mtk.preferredFramesPerSecond > 60 ? 0.38 : 0.62))
            out.append(Quad(u: u, model: M4(at: head.position + h.shown * h.at, facing: head.position), tex: nil))
        }
        return out
    }
    private func rest(_ p: Panel) { p.hot = false; p.barHot = false; p.cornerHot = false; p.closeHot = false; p.wallHot = false; p.hover = nil }
    /// the bar, the close button and the corner handle under a window
    private func bars(_ p: Panel, _ m: M4, _ front: Bool, _ plain: (Panel) -> QuadU, _ out: inout [Quad], _ grow: Float = 1) {
        func part(_ x: Float, _ y: Float, _ z: Float) -> M4 { m * M4(at: V3(x, y, z)) }
        guard p.barred, front, p.closeGlow > 0.02 || p.cornerGlow > 0.02 else { return }
        let y = -p.h * grow / 2 - 0.036, c = curveOf(p) * sizeOf(p)
        func base(_ q: Panel) -> QuadU { var u = plain(q); u.bend.x = 0; return u }
        var b = base(p); let bw: Float = p.barHot ? 0.128 : 0.11; b.size = V4(bw, p.barHot ? 0.0078 : 0.006, 0.004, 0); b.look = V4(p.fade * p.closeGlow * (p.barHot ? 1 : 0.7), p.barHot ? 9 : 6, 0, 1); b.hoverFix.y = 0; out.append(Quad(u: b, model: part(0, y, 0.004), tex: nil))
        func small(_ x: Float, _ art: Canvas, _ hot: Bool) { var c = base(p); let z: Float = hot ? 0.033 : 0.028; c.size = V4(z, z, z / 2, 0); c.look = V4(p.fade * p.closeGlow * (hot ? 1 : 0.8), hot ? 4 : 1, 1, 1); c.hoverFix.y = 0; out.append(Quad(u: c, model: part(x, y, 0.004), tex: art.texture)) }
        if p.id != "setup" { small(-0.1, arc, p.closeHot) }
        if canWall(p) { small(0.1, wallArt, p.wallHot || p.wall != nil) }
        if p.cornerGlow > 0.02, p.gripAt.x == 0 || p.gripAt.y == 0 {   // a soft line along the edge you can pull
            var a = base(p); let up = p.gripAt.y == 0, long: Float = min(0.13, (up ? p.h : p.w) * grow * 0.4); a.size = V4(up ? 0.007 : long, up ? long : 0.007, 0.0035, 0); a.look = V4(p.fade * p.cornerGlow, 9, 0, 1); a.hoverFix.y = 0
            let x = p.gripAt.x * (p.w * grow / 2 + 0.014), t = x * c; out.append(Quad(u: a, model: c > 0.001 ? part(sinf(t) / c, p.gripAt.y * (p.h * grow / 2 + 0.014), (1 - cosf(t)) / c + 0.006) * M4(yaw: -t) : part(x, p.gripAt.y * (p.h * grow / 2 + 0.014), 0.006), tex: nil)); return
        }
        if p.cornerGlow > 0.02, p.id != "keys" || p.cornerHot, p.id != "center", p.id != "setup" { var a = base(p); a.size = V4(0.05, 0.05, 0, 6); a.look.x = p.fade * p.cornerGlow; let s: Float = p.gripAt.x < 0 ? -1 : 1, x = s * (p.w * grow / 2 - 0.016), t = x * c, flip = M4(V4(s, 0, 0, 0), V4(0, 1, 0, 0), V4(0, 0, 1, 0), V4(0, 0, 0, 1)); out.append(Quad(u: a, model: (c > 0.001 ? part(sinf(t) / c, -p.h * grow / 2 + 0.016, (1 - cosf(t)) / c + 0.006) * M4(yaw: -t) : part(x, -p.h * grow / 2 + 0.016, 0.006)) * flip, tex: nil)) }
    }
    func mediaOf(_ p: Panel) -> MTLTexture? { media(p) }
    private func media(_ p: Panel) -> MTLTexture? {
        switch p.id {
        case "web": p.mediaAspect = p.w / p.h; return browser.texture
        case "claude": p.mediaAspect = p.w / p.h; return claude.texture
        case "laptop": p.mediaAspect = laptop.aspect; p.zoom = set.laptopZoom / 10; return laptop.connected ? laptop.texture : p.canvas?.texture
        case "film": return filmStill ?? playerTex?.0
        default: return p.canvas?.texture
        }
    }
    /// the controls button that waits above your open palm, and a light on each fingertip if finger shortcuts are on
    private func palms(_ out: inout [Quad], _ now: Double) {
        let up = hands.first { $0.palm && now - $0.seen < 0.26 }
        orbFade += ((up != nil && helloAt == nil ? 1 : 0) - orbFade) * 0.16
        if let h = up { let tip = simd_normalize(h.tips[0] + h.tips[1] + h.tips[2]), a = angles(tip), t = head.position + direction(a.yaw, a.pitch + 0.085) * 0.6; orbAt = orbFade < 0.05 || simd_length(t - orbAt) > 0.3 ? t : orbAt + (t - orbAt) * 0.2 }
        if orbFade > 0.02 {
            let on = up?.touch ?? -1 >= 0, z: Float = (on ? 0.044 : 0.05) * (0.8 + 0.2 * orbFade); var u = QuadU()
            u.size = V4(z, z, z / 2, 0); u.look = V4(orbFade, on ? 5 : 1, 1, 0.8); u.tint = V4(0.9, 0.93, 1, 0.34); u.extra = V4(1.1, 0, 0, 0); u.hoverFix = V4(0.5, 0, 0, 0)
            out.append(Quad(u: u, model: M4(at: orbAt, facing: head.position), tex: orb.texture))
        }
        // a little watch on the inside of your wrist while your palm is up, and on the back of it once you turn it over
        let over = hands.first { ($0.back || $0.palm) && now - $0.seen < 0.26 }; pillFade += ((over != nil && helloAt == nil ? 1 : 0) - pillFade) * 0.2
        if let h = over {
            let k = h.dir, w = h.joints.count == 21 ? h.joints[0] : simd_normalize(k + V3(0, -0.13, 0)), t = head.position + simd_normalize(w + (w - k) * 0.55) * 0.6; pillAt = pillFade < 0.05 || simd_length(t - pillAt) > 0.3 ? t : pillAt + (t - pillAt) * 0.3
        }
        if pillFade > 0.02 {
            let f = DateFormatter(); f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"; let b = UIDevice.current.batteryLevel, sliding = loudFrom != nil && hands.contains { $0.wristMoved > 0.035 && $0.wristFrom != nil }, t = sliding ? "v\(Int(loud * 50))" : f.string(from: Date()) + (b >= 0 ? "|\(Int((b * 100).rounded()))%" : "") + (taping ? "|rec" : "")
            if t != pillDrawn {
                pillDrawn = t; let q = t.split(separator: "|").map(String.init); pill.draw(width: 420, height: 130) { c in let p = Pen(c, 420, 130, set)
                    if sliding { p.symbol("speaker.wave.2.fill", 74, 65, 44, .white); UIColor(white: 1, alpha: 0.25).setFill(); p.rounded(CGRect(x: 130, y: 55, width: 240, height: 20), 10).fill(); UIColor.white.setFill(); p.rounded(CGRect(x: 130, y: 55, width: max(20, 240 * CGFloat(loud)), height: 20), 10).fill(); return }
                    p.text(q[0], q.count > 1 ? 50 : 210, 65, 58, .semibold, .white, align: q.count > 1 ? 0 : 1); if q.count > 1 { p.text(q[1] == "rec" ? "" : q[1], 370, 65, 42, .medium, UIColor(white: 1, alpha: 0.9), align: 2) }; if taping { p.dot(210, 65, 11, UIColor(red: 1, green: 0.28, blue: 0.24, alpha: 1)) } }
            }
            var u = QuadU(); let k = 0.85 + 0.15 * pillFade; u.size = V4(0.115 * k, 0.0356 * k, 0.0178, 0); u.look = V4(pillFade, 1, 1, 0.5); u.tint = V4(0.9, 0.93, 1, 0.26); u.extra = V4(1.2, 0, 0, 0); u.hoverFix = V4(0.8, 0, 0, 0); u.eye.x = 1; out.append(Quad(u: u, model: M4(at: pillAt, facing: head.position), tex: pill.texture))
        }
        let h = set.shortcuts ? up : nil
        chipFade += ((h != nil ? 1 : 0) - chipFade) * 0.2; if chipFade < 0.02 { return }
        let c = Palette.at(set.accentColor)
        for i in 0..<4 {
            if let h { let t = head.position + h.tips[i] * 0.7; chipAt[i] = simd_length(chipAt[i] - t) > 0.25 ? t : chipAt[i] + (t - chipAt[i]) * 0.45 }
            let on = h?.touch == i; var u = QuadU(); let z: Float = on ? 0.06 : 0.026
            u.size = V4(z, z, 0, 3); u.extra.z = 3; u.color = V4(c.r, c.g, c.b, 0); u.look.x = chipFade * (on ? 1 : 0.75); u.hoverFix = V4(0, 0, 0, 0)
            out.append(Quad(u: u, model: M4(at: chipAt[i], facing: head.position), tex: nil))
        }
    }
    /// three gears that turn against each other as settings opens. The middle one stays and keeps time
    private func gears(_ out: inout [Quad], _ now: Double) {
        guard let p = by["fit"], p.open, page < 0, p.fade > 0.05 else { return }; let t = Float(now - p.openedAt), k = sizeOf(p), away = ramp(t, 0.35, 0.75); if t < 1.3 { p.stale = true }
        for i in 0..<3 {
            let fade = i == 0 ? 1 : 1 - away; if fade < 0.02 { continue }; let z: Float = (i == 0 ? 0.17 + 0.03 * away : 0.115) * k, a = Float(i) * 2.5 + 0.6, r: Float = i == 0 ? 0 : 0.117 * k, speed: Float = t < 0.9 ? 1 - ramp(t, 0.4, 0.9) * 0.94 : 0.06, turn = (i == 0 ? 1 : -1.5) * (min(t, 0.65) * 3.2 * 1 + max(0, t - 0.65) * 0.16 * 1) + Float(i) * 0.3; _ = speed
            var u = QuadU(); u.size = V4(z, z, 0, 4); u.look.x = p.fade * fade * ramp(t, 0, 0.18) * (i == 0 ? 0.92 - 0.3 * away : 0.6); u.extra = V4(0, 0, 0, 0); u.hoverFix = V4(0, 0, 0, 0)
            let c = cosf(turn), s = sinf(turn), spin = M4(V4(c, s, 0, 0), V4(-s, c, 0, 0), V4(0, 0, 1, 0), V4(0, 0, 0, 1)); out.append(Quad(u: u, model: p.model * M4(at: V3(cosf(a) * r, p.h * 0.025 * k + sinf(a) * r, 0.014 + 0.004 * Float(i))) * spin, tex: cog.texture))
        }
    }
    func drawChips() {
        arc.draw(width: 96, height: 96) { c in Pen(c, 96, 96, set).symbol("xmark", 48, 48, 36, .white, weight: .semibold) }
        wallArt.draw(width: 96, height: 96) { c in Pen(c, 96, 96, set).symbol("square.stack.3d.down.right", 48, 48, 38, .white, weight: .medium) }
        cog.draw(width: 300, height: 300) { c in Pen(c, 300, 300, set).symbol("gearshape.fill", 150, 150, 230, .white, weight: .regular) }
        orb.draw(width: 160, height: 160) { c in Pen(c, 160, 160, set).symbol("house.fill", 80, 80, 62, .white, weight: .medium) }
    }
}

/// Small sounds, made on the spot. Soft and short, with a little room around them, and they come from where the window is.
final class Ticks {
    enum Kind { case press, key, open, close, lift, drop, unfold, big, alarm, hello, note(Int) }
    private let engine = AVAudioEngine(), nodes = (0..<4).map { _ in AVAudioPlayerNode() }, format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var made: [String: AVAudioPCMBuffer] = [:], started = false, next = 0
    /// -1 left, 1 right
    var pan: Float = 0
    private func start() {
        if started, engine.isRunning { return }
        if !started {
            for n in nodes { engine.attach(n); engine.connect(n, to: engine.mainMixerNode, format: format) }; started = true
        }
        if AVAudioSession.sharedInstance().category != .playAndRecord { try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers) }
        try? engine.start(); if engine.isRunning { nodes.forEach { $0.play() } }
    }
    /// what each one is made of: pitch, when it starts, how fast it fades, how loud, how softly it begins
    private static func parts(_ k: Kind) -> (Double, [(Double, Double, Double, Double, Double)]) {
        switch k {
        case .press: return (0.09, [(520, 0, 62, 0.10, 0.0015), (1040, 0, 95, 0.045, 0.001), (1830, 0, 190, 0.02, 0.0008)])
        case .key: return (0.05, [(390, 0, 110, 0.09, 0.001), (1250, 0, 240, 0.03, 0.0006)])
        case .open: return (0.5, [(523.25, 0, 11, 0.05, 0.012), (783.99, 0.055, 10, 0.05, 0.012), (1046.5, 0.055, 14, 0.016, 0.014)])
        case .close: return (0.4, [(783.99, 0, 15, 0.04, 0.008), (523.25, 0.05, 13, 0.045, 0.01)])
        case .lift: return (0.16, [(330, 0, 30, 0.08, 0.004), (660, 0.012, 42, 0.03, 0.004)])
        case .drop: return (0.16, [(262, 0, 34, 0.09, 0.002), (524, 0, 60, 0.03, 0.002)])
        case .unfold: return (1.5, [(261.63, 0, 3.4, 0.045, 0.05), (392, 0.09, 3.2, 0.045, 0.05), (523.25, 0.18, 3, 0.045, 0.05), (783.99, 0.27, 3.2, 0.03, 0.05), (1318.5, 0.36, 4, 0.012, 0.05)])
        case .big: return (0.5, [(349.23, 0, 9, 0.07, 0.01), (523.25, 0.04, 9, 0.05, 0.01)])
        case .alarm: return (0.5, [(880, 0, 9, 0.25, 0.004), (1318.5, 0.07, 9, 0.18, 0.004)])
        case .hello: return (3.2, [(130.81, 0, 1.1, 0.06, 0.5), (196, 0.12, 1.1, 0.055, 0.5), (329.63, 0.3, 1.2, 0.045, 0.45), (493.88, 0.55, 1.3, 0.032, 0.45), (739.99, 0.85, 1.5, 0.016, 0.45)])
        case .note(let n): let f = 523.25 * pow(2, [0.0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24][min(10, max(0, n - 1))] / 12); return (0.6, [(f, 0, 8, 0.15, 0.003), (f * 2, 0, 12, 0.05, 0.002)])
        }
    }
    func play(_ k: Kind, volume: Float) {
        if volume < 0.02 { return }; start(); guard engine.isRunning else { return }
        let key = "\(k)"
        if made[key] == nil {
            let (l, all) = Ticks.parts(k)
            if let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount((l + 0.1) * 44100)) {
                b.frameLength = b.frameCapacity; let n = Int(b.frameLength); var w = [Double](repeating: 0, count: n)
                for p in all { let f = 2 * Double.pi * p.0; for i in min(n, Int(p.1 * 44100))..<n { let s = Double(i) / 44100 - p.1; w[i] += sin(f * s) * exp(-s * p.2) * (1 - exp(-s / p.4)) * p.3 } }
                // a small room: a few faint, softer echoes, made part of the sound
                let dry = w; for (d, g) in [(0.019, 0.16), (0.031, 0.13), (0.047, 0.10), (0.068, 0.07), (0.093, 0.045)] { let k = Int(d * 44100); var low = 0.0; if k < n { for i in k..<n { low += (dry[i - k] - low) * 0.3; w[i] += low * g } } }
                for i in 0..<n { b.floatChannelData![0][i] = Float(w[i] * min(1, Double(n - i) / 900)) }
                made[key] = b
            }
        }
        next = (next + 1) % nodes.count; let node = nodes[next]; node.volume = min(1.6, volume * 1.5); node.pan = pan
        if let b = made[key] { node.scheduleBuffer(b, at: nil, options: .interrupts) }
    }
}
