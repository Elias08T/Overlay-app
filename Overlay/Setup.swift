import UIKit
import simd

/// The first time through: learn it and set it up, or skip. After that, a quick check that everything is still right.
extension Stage {
    static let steps = ["Hello", "Your eyes", "Your room", "Your hands", "How it behaves", "The look", "Good to know", "Saved"]
    var knows: Bool { UserDefaults.standard.bool(forKey: "setupDone") }

    /// called each time you put the phone in the viewer
    func greet() {
        guard !greeted else { return }; greeted = true
        setupStep = 0
        let o = panels.filter { $0.open && !$0.isDock && $0.parent == nil }.map { $0.id }; savedWindows = states()
        by["setup"]!.open = true; afterSetup = o; quiet = true; o.forEach { show($0, false) }; quiet = false
        by["setup"]!.open = false; helloAt = CACurrentMediaTime(); helloFrom = head; tracing = !knows
        if ink == nil { ink = Ink5.texture(gfx.device) }
        sky.read(); sound.pan = 0; sound.play(.hello, volume: set.sounds / 5)
    }
    /// The word writes itself in glass, draws together into one thin line, and the line unfolds into your home screen. A pinch skips ahead.
    func hello(_ out: inout [Quad], _ now: Double) {
        guard let t0 = helloAt else { gfx.roomLevel = cinemaOn && set.place == 3 ? 0.1 : 1; return }
        let t = Float(now - t0), write: Float = knows ? 1.3 : 2.3, hold = write + (knows ? 0.12 : 0.6), end = hold + 0.5
        gfx.roomLevel = t < hold ? 0.42 : 1
        if t > end || (t > 0.5 && hands.contains { $0.want && now - $0.seen < 0.2 }) { helloAt = nil; arrive(now); return }
        let f = angles(helloFrom.forward), at = head.position + direction(f.yaw, 0.06) * 1.2, go = ramp(t, hold, end), n = clamp((t - 0.25) / (write - 0.25), 0, 1), along = n * n * (3 - 2 * n) * 0.35 + n * 0.65
        guard let ink else { return }
        var u = QuadU(); let w: Float = 0.74 * (1 - 0.35 * go); u.size = V4(w, w * Float(Ink5.h) / Float(Ink5.w) * (1 - 0.86 * go), 0, 11); u.look.x = ramp(t, 0.1, 0.4) * (1 - ramp(t, hold + 0.22, end)); u.extra = V4(0, along * 1.01, Ink5.x(along), 0); u.hover.x = n < 1 ? 1 : 0; u.hoverFix = V4(0, 0, 0, 0)
        out.append(Quad(u: u, model: M4(at: at, facing: head.position), tex: ink))
    }
    /// home, or setup the first time, opening out of the hello
    private func arrive(_ now: Double) {
        if knows { by["setup"]!.open = false; afterSetup = []; tracing = false; dockAt = head.position; by["dock"]!.home.x = angles(head.forward).yaw; back = savedWindows; savedWindows = [] }
        let p = by[knows ? "home" : "setup"]!; quiet = true; if p.id == "home" { show("home", true) } else { p.open = true; place(p); p.repaint(set) }; quiet = false
        let f = angles(helloFrom.forward); p.pos = head.position + direction(f.yaw, 0.06) * 1.2; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil
        p.unfoldAt = now; p.pop = 1; p.popSpeed = 0; p.fade = 1; frontId = p.id; tick(.unfold)
    }
    /// how far a window has opened: how tall it is, how far its sides are still folded in, and how much of what's on it shows
    func unfold(_ p: Panel, _ u: inout QuadU, _ now: Double) {
        guard let t0 = p.unfoldAt else { return }; let t = Float(now - t0); if t > 1.25 { p.unfoldAt = nil; p.openedAt = now; return }
        func spring(_ t: Float, _ k: Float, _ bounce: Float) -> Float { t <= 0 ? 0 : 1 - expf(-k * t) * (cosf(bounce * t) + k / bounce * sinf(bounce * t)) }
        let tall = clamp(spring(t, 9, 5), 0, 1.02), side = spring(t - 0.22, 7.5, 6.5)
        u.size.y = max(0.012, p.h * tall); u.size.z = min(u.size.z, u.size.y / 2); let a = 1.62 * (1 - side); u.more.x = abs(a) < 0.002 ? 0.002 : a; u.more.y = 1 - ramp(t, 0.5, 0.95); u.look.x = ramp(t, 0, 0.12)
    }
    func ramp(_ t: Float, _ a: Float, _ b: Float) -> Float { let x = clamp((t - a) / max(0.001, b - a), 0, 1); return x * x * (3 - 2 * x) }

    /// fine lines over your fingers, so you learn where the phone thinks your hand is
    func trace(_ out: inout [Quad], _ now: Double) {
        guard tracing || set.outline else { return }
        let c = Palette.at(set.accentColor)
        for h in hands where now - h.seen < 0.2 && h.joints.count == 21 {
            let lead = h.speed * h.lead(shownTime)
            let p = h.joints.map { head.position + simd_normalize($0 + lead) * 0.6 }
            func stroke(_ a: Int, _ b: Int) {
                let d = p[b] - p[a], l = simd_length(d); guard l > 0.001, l < 0.3 else { return }
                let m = (p[a] + p[b]) / 2, z = simd_normalize(head.position - m), x = d / l, y = simd_normalize(simd_cross(z, x))
                var u = QuadU(); u.size = V4(l + 0.004, 0.004, 0.002, 0); u.look = V4(0.9, 5, 0, 1); u.tint = V4(c.r, c.g, c.b, 0); u.extra = V4(0, 0, 0, 0); u.hoverFix = V4(0, 0, 0, 0)
                out.append(Quad(u: u, model: M4(V4(x.x, x.y, x.z, 0), V4(y.x, y.y, y.z, 0), V4(z.x, z.y, z.z, 0), V4(m.x, m.y, m.z, 1)), tex: nil))
            }
            for f in 0..<5 { stroke(0, 1 + f * 4); for j in 0..<3 { stroke(1 + f * 4 + j, 2 + f * 4 + j) } }
            stroke(5, 9); stroke(9, 13); stroke(13, 17)
        }
    }
    private func toStep(_ n: Int) { setupStep = n; practice = 0; triedPalm = false }
    private func finish() {
        UserDefaults.standard.set(true, forKey: "setupDone"); set.save(); tracing = false
        by["setup"]!.open = false; afterSetup = []; use(savedWindows); savedWindows = []; dockAt = head.position; by["dock"]!.home.x = angles(head.forward).yaw; saveWindows(); tick(.close); emptyAt = CACurrentMediaTime()
        // once after this version arrives, show what the hands do now
        if !UserDefaults.standard.bool(forKey: "seenHands2") { if setupStep < 0 { show("guide", true) }; UserDefaults.standard.set(true, forKey: "seenHands2") }
    }

    func drawSetup(_ p: Pen) {
        let L: CGFloat = 70, R = p.w - 70, mid = p.w / 2, low = p.h - 150
        func next(_ t: String = "Next") { p.button(CGRect(x: R - 300, y: low, width: 300, height: 96), t, on: true, size: 36) { [weak self] in guard let self else { return }; self.toStep(self.setupStep + 1) } }
        func back() { p.button(CGRect(x: L, y: low, width: 200, height: 96), "Back", size: 34) { [weak self] in guard let self else { return }; self.toStep(max(0, self.setupStep - 1)) } }
        func dial(_ y: CGFloat, _ t: String, _ k: WritableKeyPath<Settings, Float>, _ lo: Float, _ hi: Float, _ a: String, _ b: String) {
            p.text(t, L, y + 44, 38, .medium)
            p.button(CGRect(x: 470, y: y, width: 190, height: 88), a, size: 32) { [weak self] in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] - 1, lo, hi) }
            p.slider(690, y + 44, 210, CGFloat((set[keyPath: k] - lo) / (hi - lo)))
            p.button(CGRect(x: 930, y: y, width: 190, height: 88), b, size: 32) { [weak self] in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] + 1, lo, hi) }
        }
        func pick(_ y: CGFloat, _ t: String, _ k: WritableKeyPath<Settings, Int>, _ o: [String], _ then: ((Int) -> Void)? = nil) {
            p.text(t, L, y + 44, 38, .medium); let w = (R - 470) / CGFloat(o.count)
            for (i, v) in o.enumerated() { p.button(CGRect(x: 470 + CGFloat(i) * w, y: y, width: w - 12, height: 88), v, on: set[keyPath: k] == i, size: 32) { [weak self] in self?.set[keyPath: k] = i; then?(i) } }
        }
        func say(_ t: String, _ y: CGFloat) { p.text(t, L, y, 32, .regular, p.soft, max: R - L) }

        for i in 1..<Stage.steps.count { p.dot(R - CGFloat(Stage.steps.count - 1 - i) * 30 - 8, 92, i == setupStep ? 9 : 5, i <= setupStep ? p.accent : p.soft) }
        p.text(Stage.steps[max(0, min(setupStep, Stage.steps.count - 1))], L, 96, 56, .light)
        switch setupStep {
        case 0:
            p.text("Hold a hand up in front of you.", L, 230, 42, .medium); p.text("The dot sits at your fingertips. Put it on a button,", L, 300, 38, max: R - L); p.text("then tap your thumb and finger together.", L, 352, 38)
            say("Two minutes to set it up around you, and it remembers.", 450)
            p.button(CGRect(x: L, y: low, width: 260, height: 96), "Skip", size: 34) { [weak self] in self?.finish() }
            p.button(CGRect(x: R - 400, y: low, width: 400, height: 96), "Set it up", on: true, size: 36) { [weak self] in self?.toStep(1) }
        case 1:
            // a target that only looks single when the spacing is right
            let y: CGFloat = 268; p.accent.setStroke(); for r in [70, 40] as [CGFloat] { let o = UIBezierPath(ovalIn: CGRect(x: mid - r, y: y - r, width: r * 2, height: r * 2)); o.lineWidth = 4; o.stroke() }; p.dot(mid, y, 10, p.ink)
            p.text("Change this until you see one circle, not two.", mid, 388, 36, .medium, align: 1)
            dial(440, "Eye spacing", \.eyeGap, 0, 8, "Closer", "Wider"); dial(548, "World size", \.roomSize, 7, 14, "Smaller", "Bigger")
            say("Blurry? Move the lenses on your viewer. Bent lines? Settings, Comfort, Match your lenses.", 678); back(); next()
        case 2:
            let n = camera.walls().count
            p.text("Turn slowly and look at each wall.", L, 230, 42, .medium); p.text(camera.lensNow == .wide ? "Walls need the Walk lens." : n == 0 ? "Looking for walls" : n == 1 ? "Found 1 wall or ceiling" : "Found \(n) walls and ceilings", L, 320, 46, .medium, p.accent)
            say("Windows can then lie flat on them. Stay in one clear spot.", 410); say("Keep away from stairs, and watch for pets at your feet.", 458); back(); next()
        case 3:
            dial(186, "Dot size", \.pointerSize, 1, 24, "Smaller", "Bigger"); dial(304, "Pinch", \.easyPinch, 0, 10, "Stricter", "Easier")
            say("Presses by itself? Make it stricter. Misses you? Make it easier.", 436)
            let done = practice >= 3
            p.text(done ? "Nice. That's working." : "Try it. Pinch each one.", L, 556, 38, .medium)
            for i in 0..<3 { let x: CGFloat = [640, 800, 960][i]; p.button(CGRect(x: x, y: 500, width: 110, height: 110), "", on: practice > i, size: 40, symbol: practice > i ? "checkmark" : "circle") { [weak self] in guard let self else { return }; if self.practice == i { self.practice += 1 } } }
            say("The lines over your hand turn off after setup. Turn them back on in Settings, Hands.", 660); back(); next()
        case 4:
            pick(160, "Aim with", \.aim, ["Fingertips", "Looking", "Trackpad"])
            pick(268, "Camera", \.lens, ["Walk around", "Seated, wider"]) { [weak self] i in self?.change(to: i == 0 ? .walk : .wide) }
            p.text("Start in", L, 420, 38, .medium); for (i, m) in Stage.modes.enumerated() { let w = (R - 470) / 3; p.button(CGRect(x: 470 + CGFloat(i) * w, y: 376, width: w - 12, height: 88), m.name, on: mode == i, size: 32) { [weak self] in self?.mode = i; UserDefaults.standard.set(i, forKey: "mode"); self?.redraw("home") } }
            say("Walk around pins windows to your room, so you can move past them.", 512); say("Seated shows more at once, but windows turn with you.", 558)
            p.button(CGRect(x: L, y: 600, width: 520, height: 84), set.holdStill ? "Hold still to press: on" : "Hold still to press: off", on: set.holdStill, size: 31) { [weak self] in self?.set.holdStill.toggle() }
            back(); next()
        case 5:
            for (i, t) in Theme.all.prefix(6).enumerated() {
                let w = (R - L - 40) / 3, r = CGRect(x: L + CGFloat(i % 3) * (w + 20), y: 156 + CGFloat(i / 3) * 140, width: w, height: 122)
                p.button(r, "", on: Stage.match(set) == t.name, radius: 30) { [weak self] in guard let self else { return }; t.apply(&self.set); self.drawChips(); self.redrawAll() }
                p.text(t.name, r.minX + 30, r.minY + 42, 36); for (j, c) in [t.glass, t.button, t.pointer, t.accent].enumerated() { p.dot(r.minX + 42 + CGFloat(j) * 42, r.minY + 88, 13, Palette.at(c).ui()) }
            }
            dial(450, "Text size", \.textSize, 7, 20, "Smaller", "Bigger"); dial(556, "Window size", \.windowSize, 6, 20, "Smaller", "Bigger")
            say("Every color and shape can be changed one by one in Settings.", 688); back(); next()
        case 6:
            p.text(triedPalm ? "That's it. Same again closes them." : "Try it. Look at your open palm, then pinch.", L, 196, 42, .medium, triedPalm ? p.accent : p.ink, max: R - L)
            say("That takes you home. Turn your hand over and pinch for your controls.", 258)
            for (i, l) in [("Pinch and drag a window", "move it from anywhere"), ("Pull any edge or corner", "stretch it that way"), ("The square beside the bar", "lay it flat on a wall"), ("Look just under a window", "its buttons come out")].enumerated() { let y = 350 + CGFloat(i) * 82; p.text(l.0, L, y, 36, .medium); p.text(l.1, R, y, 33, .regular, p.soft, align: 2) }
            back(); next()
        default:
            p.text("It's all saved on this phone.", L, 230, 42, .medium); say("Next time it checks with you first, so you won't redo this.", 310); say("Change anything in Settings, More, Run setup again.", 358)
            back(); p.button(CGRect(x: R - 400, y: low, width: 400, height: 96), "Start", on: true, size: 36) { [weak self] in self?.finish() }
        }
    }
    /// which theme your colors are, or your own mix
    static func match(_ s: Settings) -> String {
        Theme.all.first { $0.glass == s.glassColor && $0.button == s.buttonColor && $0.pointer == s.pointerColor && $0.text == s.textColor && $0.accent == s.accentColor && $0.edge == s.edge && abs($0.blur - s.glassBlur) < 0.1 }?.name ?? "Your own mix"
    }
}
