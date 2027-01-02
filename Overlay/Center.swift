import UIKit
import simd

/// The controls. Look at your palm and pinch to open or close them.
extension Stage {
    /// Laid out like the one on your phone. Point at anything and its name shows at the top.
    func drawCenter(_ p: Pen) {
        let M: CGFloat = 44, g: CGFloat = 22, u = (p.w - M * 2 - g * 3) / 4, top: CGFloat = 112; centerNames = []
        let f = DateFormatter(); f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"; p.text(f.string(from: Date()), M + 8, 62, 46, .medium)
        p.text(centerName.isEmpty ? gear() : centerName, p.w / 2 + 14, 62, centerName.isEmpty ? 24 : 36, centerName.isEmpty ? .regular : .medium, centerName.isEmpty ? p.soft : p.ink, align: 1, max: p.w - 360)
        let b = UIDevice.current.batteryLevel; if b >= 0 { p.text("\(Int((b * 100).rounded()))%", p.w - M - 8, 62, 34, .medium, b <= 0.2 ? UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1) : p.ink, align: 2) }
        func cell(_ c: Int, _ r: Int, _ w: Int = 1, _ h: Int = 1) -> CGRect { CGRect(x: M + CGFloat(c) * (u + g), y: top + CGFloat(r) * (u + g), width: CGFloat(w) * u + CGFloat(w - 1) * g, height: CGFloat(h) * u + CGFloat(h - 1) * g) }
        func round(_ r: CGRect, _ icon: String, _ name: String, _ on: Bool = false, _ a: @escaping () -> Void) {
            p.button(r, "", on: on, size: r.width * 0.38, symbol: icon, radius: r.width / 2) { [weak self] in a(); self?.redraw("center") }
            if let h = p.hits.last { centerNames.append((h.rect, name)) }
        }
        func go(_ a: String) -> () -> Void { { [weak self] in self?.act(a) } }
        // two little groups
        func four(_ c: Int, _ all: [(String, String, Bool, String)]) {
            let r = cell(c, 0, 2, 2), pad: CGFloat = 20, d = (r.width - pad * 3) / 2; p.card(r, 62)
            for (i, q) in all.enumerated() { round(CGRect(x: r.minX + pad + CGFloat(i % 2) * (d + pad), y: r.minY + pad + CGFloat(i / 2) * (d + pad), width: d, height: d), q.0, q.1, q.2, go(q.3)) }
        }
        four(0, [("keyboard", "Keyboard", by["keys"]?.open == true, "keys"), ("pencil.and.scribble", "Write", by["board"]?.open == true, "board"), ("mic", "Voice", voice.on && !captions, "talk"), ("captions.bubble", "Captions", captions, "captions")])
        four(2, [("scope", "Recenter", false, "center"), ("rectangle.3.group", "See all windows", !spread.isEmpty, "all"), ("eye.slash", "Hide all windows", false, "hide"), ("square.grid.2x2", "Home", by["home"]?.open == true, "home")])
        // the four that never leave: brightness, sound, text, windows. Drag like on your phone, or tap the top half for more and the bottom half for less.
        func tall(_ c: Int, _ icon: String, _ name: String, _ k: WritableKeyPath<Settings, Float>, _ lo: Float, _ hi: Float) {
            let r = cell(c, 2, 1, 2), v = CGFloat((set[keyPath: k] - lo) / (hi - lo)), shape = p.rounded(r, u * 0.36)
            p.card(r, u * 0.36); p.c.saveGState(); shape.addClip(); UIColor(white: 1, alpha: 0.92).setFill(); UIBezierPath(rect: CGRect(x: r.minX, y: r.maxY - r.height * v, width: u, height: r.height * v)).fill(); p.c.restoreGState()
            p.symbol(icon, r.midX, r.maxY - u * 0.36, u * 0.3, v > 0.2 ? UIColor(white: 0.14, alpha: 1) : .white)
            for (i, d) in [Float(1), -1].enumerated() {
                let q = CGRect(x: r.minX, y: r.minY + CGFloat(i) * r.height / 2, width: u, height: r.height / 2); centerNames.append((q, name))
                p.hits.append(Hit(rect: q, repeats: false, action: { [weak self] in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] + d * (hi - lo) / 10, lo, hi); self.redrawAll() }, slide: { [weak self] v in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] - v.y * 0.5 * (hi - lo), lo, hi) }))
            }
        }
        tall(0, "sun.max.fill", "Brightness", \.bright, 2, 14); tall(1, "speaker.wave.2.fill", "Sound", \.sounds, 0, 10); tall(2, "textformat.size", "Text size", \.textSize, 7, 20); tall(3, "macwindow", "Window size", \.windowSize, 6, 20)
        round(cell(0, 4), handsOff ? "hand.raised.slash" : "hand.raised", "Hands off", handsOff, go("rest")); round(cell(1, 4), "camera.aperture", "Camera: " + ["natural", "sharp", "smooth"][max(0, min(2, set.picture))]) { [weak self] in guard let self else { return }; self.set.picture = (self.set.picture + 1) % 3; self.centerName = "" }
        round(cell(2, 4), "arrow.counterclockwise", "Fix the screen") { [weak self] in self?.rescue() }; round(cell(3, 4), "gearshape", "Settings", by["fit"]?.open == true, go("fit"))
        round(cell(0, 5), taping ? "stop.circle.fill" : "record.circle", taping ? "Stop recording" : "Record", taping) { [weak self] in self?.record() }; round(cell(1, 5), "camera.fill", "Take a picture") { [weak self] in self?.takePicture() }
        round(cell(2, 5), "plus.magnifyingglass", "Magnifier", by["zoom"]?.open == true, go("zoom")); round(cell(3, 5), "lightbulb.fill", "Add a light") { [weak self] in self?.addLight() }
        var row = 6
        if by["film"]?.open == true {   // what's playing
            let r = cell(0, row, 4); p.card(r, u * 0.36); row += 1; let d = u - 36
            p.text("Video", r.minX + 40, r.midY - 20, 36, .semibold); p.text(player.rate > 0 ? "Playing" : "Paused", r.minX + 40, r.midY + 24, 27, .regular, p.soft)
            for (i, q) in [("gobackward.10", "Back 10 seconds", -10.0), (player.rate > 0 ? "pause.fill" : "play.fill", "Play or pause", 0), ("goforward.10", "Forward 10 seconds", 10)].enumerated() {
                round(CGRect(x: r.maxX - 18 - CGFloat(3 - i) * d - CGFloat(2 - i) * 14, y: r.minY + 18, width: d, height: d), q.0, q.1) { [weak self] in guard let self else { return }; if q.2 == 0 { self.player.rate > 0 ? self.player.pause() : self.player.play() } else { self.skip(q.2) } }
            }
        }
        // what each finger does, if you turned that on
        guard set.shortcuts else { return }
        let y = cell(0, row).minY
        for i in 2..<4 {
            let a = Stage.actions.first { $0.0 == set.fingers[i] } ?? Stage.actions[0], x = M + (CGFloat(i - 2) + 0.5) * (p.w - M * 2) / 2, hot = hands.contains { $0.palm && $0.touch == i }
            p.symbol(a.2, x, y + 26, 40, hot ? p.accent : p.ink); p.text(["Index", "Middle", "Ring", "Pinky"][i], x, y + 78, 24, hot ? .semibold : .regular, hot ? p.accent : p.soft, align: 1)
        }
    }
    /// how tall it needs to be for what's in it
    private func centerSize(_ p: Panel) { p.h = 0.4728 + (by["film"]?.open == true ? 0.0688 : 0) + (set.shortcuts ? 0.04 : 0) }
    /// shows the name of what you're pointing at
    func nameCenter() {
        guard let p = by["center"], p.open else { return }
        let n = p.hover.flatMap { r in centerNames.first { $0.0 == r }?.1 } ?? ""
        if n != centerName { centerName = n; p.repaint(set) }
    }
    /// The emptiest nice spot near where you're looking: beside your windows, not on top of them, and inside your view.
    func quietSpot(_ p: Panel, _ dist: Float) -> V3 {
        let f = angles(head.forward), w = p.w * sizeOf(p) / max(0.01, p.pop) / dist / 2, h = p.h * sizeOf(p) / max(0.01, p.pop) / dist / 2
        let o: [(Float, Float, Float, Float, Float)] = panels.filter { $0 !== p && ($0.open || $0.isDock && dockOn) && !$0.tucked && !["banner", "caption"].contains($0.id) }.map { q in
            let r = q.pos - head.position, d = max(0.3, simd_length(r)), a = angles(r / d), k = sizeOf(q) / max(0.01, q.pop); return (a.yaw, a.pitch, q.w * k / d / 2, q.h * k / d / 2 + (q.barred ? 0.04 : 0), q.isDock ? 1.5 : q.card ? 0.5 : 7)
        }
        var best = direction(f.yaw, clamp(f.pitch, -0.3, 0.3)), least: Float = 1e9
        for i in -9...9 { for j in -4...4 {
            let x = Float(i) * 0.075, y = clamp(f.pitch, -0.35, 0.35) + Float(j) * 0.08, yaw = f.yaw + x; var cost = abs(x) * 0.5 + abs(y - f.pitch) * 1.9 + max(0, abs(x) + w - 0.56) * 22 + max(0, abs(y - f.pitch) + h - 0.53) * 22
            for q in o { let ox = min(w, q.2) * 2, a = max(0, min(ox, w + q.2 + 0.02 - abs(wrap(yaw - q.0)))), b = max(0, min(min(h, q.3) * 2, h + q.3 + 0.02 - abs(y - q.1))); cost += a * b / (4 * w * h) * q.4 }
            if cost < least - 1e-4 { least = cost; best = direction(yaw, y) }
        } }
        return head.position + best * dist
    }
    /// Opens the controls in an empty spot near where you're looking, and leaves them there until you close them. They never follow your hand.
    func toggleCenter() {
        guard let p = by["center"], helloAt == nil else { return }
        if by["setup"]?.open == true { if setupStep == 6 { triedPalm = true; tick(.open); redraw("setup") }; return }
        let f = angles(head.forward), a = angles(simd_normalize(p.pos - head.position)), near = simd_length(p.pos - head.position) < 1.6 && abs(wrap(a.yaw - f.yaw)) < 0.95 && abs(a.pitch - f.pitch) < 0.7
        if p.open, near { p.open = false; tick(.close); return }   // open but behind you: bring it here instead
        centerSize(p); centerName = ""; p.pos = quietSpot(p, 0.96); p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil
        p.open = true; p.repaint(set); tick(.open)
    }
    /// every open window side by side, and back where they were when you press it again
    func seeAll() {
        let o = panels.filter { $0.open && !$0.isDock && $0.wall == nil && $0.parent == nil && !["center", "banner", "caption"].contains($0.id) }
        if !spread.isEmpty { for (id, pos, k) in spread { if let p = by[id], p.open { p.pos = pos; p.scale = k; p.facing = head.position; p.pinAt = nil } }; spread = []; return }
        guard o.count > 1 else { return }
        let f = angles(head.forward).yaw, rows = o.count > 4 ? 2 : 1, per = Int((Float(o.count) / Float(rows)).rounded(.up))
        spread = o.map { ($0.id, $0.pos, $0.scale) }
        for (i, p) in o.enumerated() {
            let r = i / per, n = min(per, o.count - r * per), step: Float = min(0.5, 1.5 / Float(per)), x = (Float(i % per) - Float(n - 1) / 2) * step
            p.scale = clamp(p.scale * (step * 1.5 * 0.86) / (p.w * sizeOf(p) / max(0.01, p.pop)), 0.2, 3)
            p.pos = head.position + direction(f - x, rows == 1 ? 0.06 : 0.24 - Float(r) * 0.4) * 1.5; p.facing = head.position; p.pinAt = nil
        }
    }
    /// the words people say, low in front of you
    func showCaption(_ t: String) {
        guard captions, let p = by["caption"] else { return }
        heardNow = String(t.suffix(110)); heardAt = CACurrentMediaTime()
        if !p.open { p.open = true; place(p) }; p.repaint(set)
    }
    func drawCaption(_ p: Pen) {
        let f = p.font(44, .medium); var lines: [String] = [], l = ""
        for w in heardNow.split(separator: " ") { let t = l.isEmpty ? String(w) : l + " " + w; if p.width(t, f) > p.w - 110, !l.isEmpty { lines.append(l); l = String(w) } else { l = t } }
        lines.append(l); for (i, t) in lines.suffix(2).enumerated() { p.text(t, p.w / 2, p.h / 2 + (CGFloat(i) - (lines.count > 1 ? 0.5 : 0)) * 58, 44, .medium, align: 1) }
    }
    func captionFollows(_ now: Double) {
        guard let p = by["caption"], p.open else { return }
        if now - heardAt > 6 || !captions { p.open = false; return }
        let f = angles(head.forward), a = angles(simd_normalize(p.pos - head.position))
        if abs(wrap(a.yaw - f.yaw)) > 0.3 || abs(a.pitch - f.pitch + 0.3) > 0.2 { p.pos = head.position + direction(f.yaw, f.pitch - 0.3) * 1.2; p.facing = head.position; p.pinAt = nil }
    }
}
