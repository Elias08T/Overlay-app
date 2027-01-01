import UIKit
import simd

/// The first time through: learn it and set it up, or skip. After that, a quick check that everything is still right.
extension Stage {
    static let steps = ["Hello", "Your eyes", "Your room", "Your hands", "How it behaves", "The look", "Good to know", "Saved"]
    var knows: Bool { UserDefaults.standard.bool(forKey: "setupDone") }

    /// called each time you put the phone in the viewer
    func greet() {
        guard !greeted else { return }; greeted = true
        setupStep = knows ? -1 : 0
        let o = panels.filter { $0.open && !$0.isDock && $0.parent == nil }.map { $0.id }; savedWindows = states()
        by["setup"]!.open = true; afterSetup = o; quiet = true; o.forEach { show($0, false) }; quiet = false
        by["setup"]!.open = false; helloAt = CACurrentMediaTime(); helloFrom = head; tracing = !knows
        helloArt[0].draw(width: 1500, height: 560) { c in
            let f = UIFont.systemFont(ofSize: 360, weight: .ultraLight), d = f.fontDescriptor.withDesign(.serif)?.withSymbolicTraits(.traitItalic), g = d.map { UIFont(descriptor: $0, size: 360) } ?? f
            let t = "hello" as NSString, a: [NSAttributedString.Key: Any] = [.font: g, .foregroundColor: UIColor.white], z = t.size(withAttributes: a)
            t.draw(at: CGPoint(x: 750 - z.width / 2, y: 280 - z.height / 2), withAttributes: a)
        }
        helloArt[1].draw(width: 1500, height: 560) { c in
            let p = Pen(c, 1500, 560, set); p.text(knows ? "Welcome back to" : "Welcome to", 750, 160, 76, .light, UIColor(white: 1, alpha: 0.8), align: 1); p.text("Overlay", 750, 320, 210, .ultraLight, .white, align: 1)
        }
        sound.play(.hello, volume: set.sounds / 5)
    }
    /// hello, drawn across the air, then the name, then the setup opens. A pinch skips ahead.
    func hello(_ out: inout [Quad], _ now: Double) {
        guard let t0 = helloAt else { gfx.roomLevel = cinemaOn && set.place == 3 ? 0.1 : 1; return }
        let t = Float(now - t0), end: Float = knows ? 5.4 : 8.2
        gfx.roomLevel = 0.3 + 0.7 * ramp(t, end - 1.6, end)
        if t > end || (t > 1.2 && hands.contains { $0.want && now - $0.seen < 0.2 }) {
            helloAt = nil; let p = by["setup"]!; p.open = true; place(p); p.repaint(set); tick(.open); return
        }
        let k: Float = knows ? 0.62 : 1, f = angles(helloFrom.forward), at = head.position + direction(f.yaw, 0.06) * 1.6
        func line(_ c: Canvas, _ a: Float, _ wipe: Float, _ lift: Float) {
            guard a > 0.004 else { return }
            var u = QuadU(); u.size = V4(1.15, 1.15 * 560 / 1500, 0, 4); u.look.x = a; u.extra = V4(0, 1, wipe, 0)
            out.append(Quad(u: u, model: M4(at: at + V3(0, lift, 0), facing: head.position), tex: c.texture))
        }
        line(helloArt[0], ramp(t, 0.3 * k, 1 * k) * (1 - ramp(t, 3.6 * k, 4.4 * k)), 1.25 * ramp(t, 0.4 * k, 2.6 * k), 0.02 * ramp(t, 3.4 * k, 4.4 * k))
        line(helloArt[1], ramp(t, 4.5 * k, 5.6 * k) * (1 - ramp(t, 7.3 * k, 8 * k)), 2, -0.02 * (1 - ramp(t, 4.5 * k, 5.9 * k)))
    }
    private func ramp(_ t: Float, _ a: Float, _ b: Float) -> Float { let x = clamp((t - a) / max(0.001, b - a), 0, 1); return x * x * (3 - 2 * x) }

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

        if setupStep < 0 {   // welcome back
            p.text("Welcome back", L, 100, 58, .light); say("This is how you left it. Still good?", 170)
            let theme = Stage.match(set), rows = [("Look", theme), ("Eye spacing", "\(Int(set.eyeGap)) of 8"), ("Aim with", ["Fingertips", "Looking", "Trackpad"][min(2, max(0, set.aim))]), ("Pinch", "ease \(Int(set.easyPinch)) of 10"), ("Camera", set.lens == 1 ? "Seated, wider" : "Walk around"), ("Text", "size \(Int(set.textSize))")]
            for (i, r) in rows.enumerated() { let x = i % 2 == 0 ? L : mid + 20, y = 262 + CGFloat(i / 2) * 120; p.text(r.0, x, y, 28, .regular, p.soft); p.text(r.1, x, y + 46, 40, .medium, max: mid - 110) }
            p.button(CGRect(x: L, y: low, width: 400, height: 96), "Change something", size: 34) { [weak self] in self?.toStep(1) }
            p.button(CGRect(x: R - 400, y: low, width: 400, height: 96), "All good", on: true, size: 36) { [weak self] in self?.finish() }
            return
        }
        for i in 1..<Stage.steps.count { p.dot(R - CGFloat(Stage.steps.count - 1 - i) * 30 - 8, 92, i == setupStep ? 9 : 5, i <= setupStep ? p.accent : p.soft) }
        p.text(Stage.steps[min(setupStep, Stage.steps.count - 1)], L, 96, 56, .light)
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
            pick(376, "Bottom bar", \.dock, ["Always", "Look down", "Off"])
            say("Walk around pins windows to your room, so you can move past them.", 512); say("Seated shows more at once, but windows turn with you.", 558)
            p.button(CGRect(x: L, y: 600, width: 520, height: 84), set.holdStill ? "Hold still to press: on" : "Hold still to press: off", on: set.holdStill, size: 31) { [weak self] in self?.set.holdStill.toggle() }
            back(); next()
        case 5:
            for (i, t) in Theme.all.enumerated() {
                let w = (R - L - 40) / 3, r = CGRect(x: L + CGFloat(i % 3) * (w + 20), y: 156 + CGFloat(i / 3) * 140, width: w, height: 122)
                p.button(r, "", on: Stage.match(set) == t.name, radius: 30) { [weak self] in guard let self else { return }; t.apply(&self.set); self.drawChips(); self.redrawAll() }
                p.text(t.name, r.minX + 30, r.minY + 42, 36); for (j, c) in [t.glass, t.button, t.pointer, t.accent].enumerated() { p.dot(r.minX + 42 + CGFloat(j) * 42, r.minY + 88, 13, Palette.at(c).ui()) }
            }
            dial(450, "Text size", \.textSize, 7, 20, "Smaller", "Bigger"); dial(556, "Window size", \.windowSize, 6, 20, "Smaller", "Bigger")
            say("Every color and shape can be changed one by one in Settings.", 688); back(); next()
        case 6:
            p.text(triedPalm ? "That's it. Same again closes them." : "Try it. Look at your open palm, then pinch.", L, 196, 42, .medium, triedPalm ? p.accent : p.ink, max: R - L)
            say("That opens your controls. They stay where they open until you close them.", 258)
            for (i, l) in [("Hold the bar under a window", "move it"), ("Pull a corner", "change its size"), ("The square beside the bar", "lay it flat on a wall"), ("Pinch and drag a page", "scroll it")].enumerated() { let y = 350 + CGFloat(i) * 82; p.text(l.0, L, y, 36, .medium); p.text(l.1, R, y, 33, .regular, p.soft, align: 2) }
            back(); next()
        default:
            p.text("It's all saved on this phone.", L, 230, 42, .medium); say("Next time it checks with you first, so you won't redo this.", 310); say("Change anything in Settings, More, Run setup again.", 358)
            back(); p.button(CGRect(x: R - 400, y: low, width: 400, height: 96), "Start", on: true, size: 36) { [weak self] in self?.finish() }
        }
    }
    /// which theme your colors are, or your own mix
    static func match(_ s: Settings) -> String {
        Theme.all.first { $0.glass == s.glassColor && $0.button == s.buttonColor && $0.pointer == s.pointerColor && $0.text == s.textColor && $0.accent == s.accentColor }?.name ?? "Your own mix"
    }
}
