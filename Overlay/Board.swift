import UIKit
import simd

struct Stroke: Codable { var color: Int, width: Float, points: [V2], text: String? = nil }
struct Ink: Codable { var id: String, w: Float, h: Float, strokes: [Stroke] }

/// Writing in the air.
extension Stage {
    private var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ink.json") }
    func saveInk() { if let d = try? JSONEncoder().encode(inks) { try? d.write(to: file) } }
    func loadInk() {
        if let d = try? Data(contentsOf: file), let i = try? JSONDecoder().decode([Ink].self, from: d) { inks = i; i.forEach { hang($0) } }
    }
    /// a note of its own, with the writing on it
    @discardableResult private func hang(_ i: Ink) -> Panel {
        let p = Panel(i.id, "Note", i.w, i.h, px: 1400 * i.w); p.fixedShape = true; p.corner = 0.024
        add(p) { [weak self] q in if let n = self?.inks.first(where: { $0.id == i.id }) { self?.ink(n.strokes, q) } }
        // closing a note throws it away
        p.onClose = { [weak self] in guard let self, !self.quiet else { return }; self.inks.removeAll { $0.id == i.id }; self.saveInk() }
        return p
    }
    func ink(_ s: [Stroke], _ p: Pen) {
        for k in s {
            let c = Palette.at(k.color).ui(), w = CGFloat(k.width), pt = k.points.map { CGPoint(x: CGFloat($0.x) * p.w, y: CGFloat($0.y) * p.h) }
            guard let a = pt.first else { continue }
            if let t = k.text { p.text(t, a.x, a.y, w, .light, c); continue }
            if pt.count < 3 { p.dot(a.x, a.y, w * 0.6, c); continue }
            let b = UIBezierPath(); b.move(to: a)
            for i in 1..<(pt.count - 1) { b.addQuadCurve(to: CGPoint(x: (pt[i].x + pt[i + 1].x) / 2, y: (pt[i].y + pt[i + 1].y) / 2), controlPoint: pt[i]) }
            b.addLine(to: pt[pt.count - 1]); b.lineWidth = w; b.lineCapStyle = .round; b.lineJoinStyle = .round; c.setStroke(); b.stroke()
        }
    }
    func drawBoard(_ p: Pen) {
        if strokes.isEmpty { p.text(pencil ? "Write here. Pinch your other hand to put the ink down." : "Write here. Pinch to put the ink down. End a sum with = and I'll solve it.", p.w / 2, p.h / 2, 40, .light, p.soft, align: 1, max: p.w - 100) }
        ink(strokes, p)
    }
    func drawBoardBar(_ p: Pen) {
        let b = p.h - 28; var x: CGFloat = 20
        func add(_ w: CGFloat, _ t: String, on: Bool = false, _ sym: String? = nil, _ a: @escaping () -> Void) { p.button(CGRect(x: x, y: 14, width: w, height: b), t, on: on, size: 32, symbol: sym, a); x += w + 12 }
        for c in [0, 6, 5, 3, 8] { let at = x + b / 2; add(b, "", on: inkColor == c) { [weak self] in self?.inkColor = c }; p.dot(at, p.h / 2, 20, Palette.at(c).ui()) }
        add(b, "", "lineweight") { [weak self] in guard let self else { return }; self.inkWidth = self.inkWidth < 8 ? 12 : self.inkWidth < 16 ? 22 : 6 }
        add(190, pencil ? "Pencil" : "Fingers", on: pencil) { [weak self] in self?.pencil.toggle(); self?.redraw("board") }
        add(b, "", "function") { [weak self] in self?.solveNow() }
        add(b, "", "arrow.uturn.backward") { [weak self] in guard let self, !self.strokes.isEmpty else { return }; self.strokes.removeLast(); self.sumAt = self.strokes.count; self.redraw("board") }
        add(b, "", "trash") { [weak self] in self?.strokes = []; self?.redraw("board") }
        add(p.w - x - 20, "Leave it here", on: !strokes.isEmpty) { [weak self] in self?.leave() }
    }
    /// cuts the writing out as its own note and hangs it where you wrote it
    func leave() {
        guard let b = by["board"], !strokes.isEmpty else { return }
        let all = strokes.flatMap { $0.points }; var lo = all[0], hi = all[0]; for q in all { lo = pointwiseMin(lo, q); hi = pointwiseMax(hi, q) }
        let pad = V2(0.03 / b.w, 0.03 / b.h); lo = pointwiseMax(V2(0, 0), lo - pad); hi = pointwiseMin(V2(1, 1), hi + pad)
        let small = V2(0.12 / b.w, 0.08 / b.h), mid = (lo + hi) / 2, size = pointwiseMax(hi - lo, small); lo = mid - size / 2
        let i = Ink(id: "ink\(Int(Date().timeIntervalSince1970 * 1000))", w: size.x * b.w, h: size.y * b.h, strokes: strokes.map { s in Stroke(color: s.color, width: s.width, points: s.points.map { ($0 - lo) / size }, text: s.text) })
        inks.append(i); saveInk(); let p = hang(i), k = sizeOf(b)
        p.scale = b.scale; p.open = true; p.pos = b.model.move(V3((mid.x - 0.5) * b.w * k, (0.5 - mid.y) * b.h * k, 0.01)); p.shownPos = p.pos; p.facing = b.facing; p.up = b.up
        if let w = b.wall { p.wall = w; if let r = camera.walls().first(where: { $0.id == w }) { p.onWall = r.place.inverse.move(p.pos) } }
        p.repaint(set); strokes = []; redraw("board"); tick(.big); saveWindows()
    }
    /// true while this hand is over the board, where it writes instead of pointing
    func writes(_ h: Hand, _ other: Hand, _ now: Double) -> Bool {
        guard let b = by["board"], b.open, h.drag == nil, !h.palm, now - h.seen < 0.3 else { if inkHand === h { inkHand = nil }; return false }
        // in pencil mode the other hand only holds the ink down
        if pencil, let w = inkHand, w !== h, now - w.seen < 0.3 { h.visible = false; h.pinched = h.want; return true }
        guard let l = look(h.nib, on: b), abs(l.x) < b.w / 2, abs(l.y) < b.h / 2 else { if inkHand === h { inkHand = nil; inkDown = false }; return false }
        if let w = inkHand, w !== h, now - w.seen < 0.3 { h.visible = false; h.pinched = h.want; return true }
        inkHand = h; let u = V2(l.x / b.w + 0.5, 0.5 - l.y / b.h), down = pencil ? other.want && now - other.seen < 0.3 : h.want
        if down {
            if !inkDown { strokes.append(Stroke(color: inkColor, width: inkWidth, points: [u])); inkDirty = true }
            else if var s = strokes.last, let q = s.points.last, simd_length((u - q) * V2(b.w, b.h)) > 0.0025 { s.points.append(u); strokes[strokes.count - 1] = s; inkDirty = true }
        } else if inkDown { redraw("boardbar") }
        inkDown = down
        if inkDirty, now - inkAt > 1 / 30 { inkAt = now; inkDirty = false; b.repaint(set) }
        h.aim = h.nib; h.at = simd_length(b.shownPos - head.position) - 0.01; h.press = down ? 1 : 0; h.visible = true; h.pinched = h.want; h.aimedAt = -10; h.over = "board"
        return true
    }

    // MARK: getting your screen back
    /// puts every size, the brightness and the colors back to ones you can read, and brings the windows in front of you
    func rescue() {
        let d = Settings()
        set.textSize = d.textSize; set.windowSize = d.windowSize; set.bright = d.bright; set.glassDark = max(4, d.glassDark); set.pointerSize = max(set.pointerSize, d.pointerSize); set.roomSize = d.roomSize
        set.color = d.color; set.warm = d.warm; set.edgeFade = min(set.edgeFade, d.edgeFade); set.textColor = 0; set.glassColor = 0; set.pointerColor = 0; set.buttonColor = 0; set.accentColor = d.accentColor; set.dock = 0; set.dockHeight = d.dockHeight
        handsOff = false; around = false; spread = []
        for p in panels where p.id != "model" { p.scale = 1; if p.wall == nil, !p.fixedShape { p.w = p.w0; p.h = p.h0 }; if p.wall != nil { free(p); p.pos = head.position + simd_normalize(p.pos - head.position) * 1.25; p.facing = head.position; p.pinAt = nil } }
        recenter(); redrawAll(); banner("checkmark.circle", "Your screen is back to normal", "Nothing you wrote was changed.")
    }
    /// both palms up for three seconds does it without needing to see or press anything
    func bothPalms(_ now: Double) {
        if hands.allSatisfy({ $0.palm && now - $0.seen < 0.3 }), helloAt == nil { if let t = palmsAt { if now - t > 3 { palmsAt = now + 9999; rescue() } } else { palmsAt = now } } else { palmsAt = nil }
    }
}
