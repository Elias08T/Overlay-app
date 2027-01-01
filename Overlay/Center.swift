import UIKit
import simd

/// The controls. Look at your palm and pinch to open or close them.
extension Stage {
    func drawCenter(_ p: Pen) {
        let g: CGFloat = 24, M: CGFloat = 60, u = (p.w - M * 2 - g * 3) / 4
        let f = DateFormatter(); f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"; p.text(f.string(from: Date()), M, 76, 76, .light)
        f.setLocalizedDateFormatFromTemplate("EEEMMMd"); p.text(f.string(from: Date()), p.w - M, 58, 30, .regular, p.soft, align: 2)
        p.text(gear(), M, 146, 24, .regular, p.soft, max: p.w - M * 2)
        let b = UIDevice.current.batteryLevel; if b >= 0 { p.text("\(Int((b * 100).rounded()))%", p.w - M, 100, 30, .medium, b <= 0.2 ? UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1) : p.ink, align: 2) }
        // the four that never leave: brightness, text, windows, sound. Press the top half for more, the bottom half for less.
        func tall(_ c: Int, _ icon: String, _ name: String, _ k: WritableKeyPath<Settings, Float>, _ lo: Float, _ hi: Float) {
            let r = CGRect(x: M + CGFloat(c) * (u + g), y: 170, width: u, height: 330), v = CGFloat((set[keyPath: k] - lo) / (hi - lo)), shape = p.rounded(r, u * 0.34)
            UIColor(white: 1, alpha: 0.14).setFill(); shape.fill()
            p.c.saveGState(); shape.addClip(); UIColor(white: 1, alpha: 0.9).setFill(); UIBezierPath(rect: CGRect(x: r.minX, y: r.maxY - r.height * v, width: u, height: r.height * v)).fill(); p.c.restoreGState()
            p.symbol(icon, r.midX, r.maxY - u * 0.34, u * 0.27, v > 0.22 ? UIColor(white: 0.12, alpha: 1) : .white)
            p.text(name, r.midX, r.maxY + 26, 26, .regular, p.soft, align: 1)
            // drag it like a slider, or tap the top half for more and the bottom half for less
            for (i, d) in [Float(1), -1].enumerated() { p.hits.append(Hit(rect: CGRect(x: r.minX, y: r.minY + CGFloat(i) * r.height / 2, width: u, height: r.height / 2), repeats: false, action: { [weak self] in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] + d * (hi - lo) / 10, lo, hi); self.redrawAll() }, slide: { [weak self] v in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] - v.y * 0.5 * (hi - lo), lo, hi) })) }
        }
        tall(0, "sun.max", "Brightness", \.bright, 2, 14); tall(1, "textformat.size", "Text", \.textSize, 7, 20); tall(2, "macwindow", "Windows", \.windowSize, 6, 20); tall(3, "speaker.wave.2", "Sound", \.sounds, 0, 10)
        let d: CGFloat = 164
        func round(_ c: Int, _ r: Int, _ icon: String, _ name: String, on: Bool = false, _ a: @escaping () -> Void) {
            let x = M + CGFloat(c) * (u + g) + (u - d) / 2, y = 572 + CGFloat(r) * 222
            p.button(CGRect(x: x, y: y, width: d, height: d), "", on: on, size: 56, symbol: icon, radius: d / 2) { [weak self] in a(); self?.redraw("center") }
            p.text(name, x + d / 2, y + d + 24, 25, .regular, p.soft, align: 1, max: u + 18)
        }
        func go(_ a: String) -> () -> Void { { [weak self] in self?.act(a) } }
        round(0, 0, "keyboard", "Keyboard", on: by["keys"]?.open == true, go("keys")); round(1, 0, "pencil.and.scribble", "Write", on: by["board"]?.open == true, go("board")); round(2, 0, "plus.magnifyingglass", "Zoom", on: by["zoom"]?.open == true, go("zoom")); round(3, 0, handsOff ? "hand.raised.slash" : "hand.raised", "Hands off", on: handsOff, go("rest"))
        round(0, 1, "rectangle.3.group", "See all", on: !spread.isEmpty, go("all")); round(1, 1, "eye.slash", "Hide all", go("hide")); round(2, 1, "scope", "Recenter", go("center")); round(3, 1, "camera.aperture", camera.lensNow == .walk ? "Walk" : "Wide", on: camera.lensNow == .wide, go("lens"))
        round(0, 2, "captions.bubble", "Captions", on: captions, go("captions")); round(1, 2, "mic", "Voice", on: voice.on && !captions, go("talk")); round(2, 2, "slider.horizontal.3", "Settings", on: by["fit"]?.open == true, go("fit")); round(3, 2, "arrow.counterclockwise", "Fix screen") { [weak self] in self?.rescue() }
        // what each finger does, if you turned that on
        guard set.shortcuts else { return }
        let y = p.h - 88; UIColor(white: 1, alpha: 0.14).setFill(); UIBezierPath(rect: CGRect(x: M, y: y - 60, width: p.w - M * 2, height: 2)).fill()
        for i in 2..<4 {
            let a = Stage.actions.first { $0.0 == set.fingers[i] } ?? Stage.actions[0], x = M + (CGFloat(i - 2) + 0.5) * (p.w - M * 2) / 2, hot = hands.contains { $0.palm && $0.touch == i }
            p.symbol(a.2, x, y - 14, 40, hot ? p.accent : p.ink); p.text(["Index", "Middle", "Ring", "Pinky"][i], x, y + 40, 24, hot ? .semibold : .regular, hot ? p.accent : p.soft, align: 1)
        }
    }
    /// Opens the controls in front of you and leaves them there until you close them. They never follow your hand.
    func toggleCenter() {
        guard let p = by["center"], helloAt == nil else { return }
        if by["setup"]?.open == true { if setupStep == 6 { triedPalm = true; tick(.open); redraw("setup") }; return }
        let f = angles(head.forward), a = angles(simd_normalize(p.pos - head.position)), near = simd_length(p.pos - head.position) < 1.6 && abs(wrap(a.yaw - f.yaw)) < 0.6 && abs(a.pitch - f.pitch) < 0.5
        if p.open, near { p.open = false; tick(.close); return }   // open but behind you: bring it here instead
        p.h = set.shortcuts ? 0.475 : 0.43
        p.pos = head.position + direction(f.yaw, clamp(f.pitch, -0.3, 0.3)) * 0.78; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil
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
