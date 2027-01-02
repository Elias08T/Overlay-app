import UIKit
import simd

/// Shows the page itself to each eye, instead of a copy of it. Video plays at full speed and full sharpness, and players that won't be copied can still be watched, because nothing is copied.
final class EyePair: UIView {
    override class var layerClass: AnyClass { CAReplicatorLayer.self }
    let box = UIView(), dot = UIView()
    private(set) var on = false
    private let stencil = CAShapeLayer()
    private var twin: CAReplicatorLayer { layer as! CAReplicatorLayer }
    override init(frame: CGRect) {
        super.init(frame: frame); isUserInteractionEnabled = false; addSubview(box); twin.instanceCount = 1
        dot.bounds = CGRect(x: 0, y: 0, width: 14, height: 14); dot.layer.cornerRadius = 7; dot.backgroundColor = .white; dot.layer.shadowOpacity = 0.5; dot.layer.shadowRadius = 4; dot.layer.shadowOffset = CGSize(width: 0, height: 0); dot.isHidden = true; box.addSubview(dot)
    }
    required init?(coder: NSCoder) { nil }
    func off(_ deck: UIView, _ size: CGSize) {
        guard on else { return }; on = false; box.layer.mask = nil; alpha = 1; isHidden = false; twin.instanceCount = 1; box.clipsToBounds = false; box.frame = bounds; dot.isHidden = true
        deck.transform = .identity; deck.layer.cornerRadius = 0; deck.frame = CGRect(origin: .zero, size: size)
    }
    /// m: where the page goes for the left eye. apart: how far over the right eye's one is
    func show(_ deck: UIView, _ size: CGSize, _ m: CGAffineTransform, _ at: CGPoint, apart: CGVector, half: CGFloat, round: CGFloat, dot d: CGPoint?, press: CGFloat, hole: CGPath?) {
        on = true; CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        let left = max(0, half - apart.dx); box.clipsToBounds = true; box.frame = CGRect(x: left, y: 0, width: half - left, height: bounds.height)
        if deck.bounds.size != size { deck.bounds = CGRect(origin: .zero, size: size) }
        deck.center = CGPoint(x: at.x - left, y: at.y); deck.transform = m; deck.layer.cornerRadius = round; deck.layer.masksToBounds = true
        if let hole {
            var over = CGAffineTransform(translationX: -left, y: 0); stencil.frame = box.bounds; stencil.path = hole.copy(using: &over).map { CGPath(rect: box.bounds, transform: nil).subtracting($0, using: .winding) }; if box.layer.mask == nil { box.layer.mask = stencil }
        } else if box.layer.mask != nil { box.layer.mask = nil }
        twin.instanceCount = 2; twin.instanceTransform = CATransform3DMakeTranslation(apart.dx, apart.dy, 0)
        if let d { dot.isHidden = false; dot.center = CGPoint(x: d.x - left, y: d.y); dot.transform = CGAffineTransform(scaleX: 1 - press * 0.35, y: 1 - press * 0.35); box.bringSubviewToFront(dot) } else { dot.isHidden = true }
    }
}

extension Stage {
    /// where a spot in the room lands on the phone's screen for one eye, in points, lenses included
    func onScreen(_ q: V3, _ k: Float, _ size: CGSize) -> V2? {
        let W = Float(size.width), H = Float(size.height), c = (head * gfx.turn * M4(at: V3(k * 0.032, 0, 0))).inverse.move(q); guard c.z < -0.1 else { return nil }
        let th = Renderer.halfView(set, true), t = V2(c.x / -c.z, c.y / c.z); var b = t; let k1 = set.lensFix * 0.034, k2 = set.lensFix * 0.03
        for _ in 0..<5 { let r = b.x * b.x + b.y * b.y; b = t / (1 + k1 * r + k2 * r * r) }
        let u = H / 2 / th; return V2((k < 0 ? W / 4 : W * 3 / 4) + Renderer.shift(set, k, 1) + b.x * u, H / 2 + b.y * u)
    }
    /// Any page that's showing is the page itself, never a copy
    var directOK: Bool { guard split, helloAt == nil, signView == nil, ready, let p = by["web"], p.isMedia, p.fade > 0.02, p.unfoldAt == nil, game.part == .off, gfx.testGrid == false else { return false }; return true }
    /// Whatever is closer to you than the page gets a hole in the page to show through
    private func holes(_ p: Panel, _ size: CGSize, _ apart: CGVector) -> CGPath? {
        var out: CGPath?; let mine = simd_length(p.shownPos - head.position), a = patch(p)
        func cut(_ m: M4, _ w: Float, _ h: Float, _ round: Float) {
            let r = min(round, min(w, h) / 2)
            for k in [Float(-1), 1] {   // its true outline, as each eye sees it
                let path = CGMutablePath(); var first = true
                for (c, turn) in [(V2(1, 1), Float(0)), (V2(-1, 1), 1), (V2(-1, -1), 2), (V2(1, -1), 3)] { for s in 0...4 {
                    let t = (turn + Float(s) / 4) * .pi / 2; guard var q = onScreen(m.move(V3(c.x * (w / 2 - r) + cosf(t) * r, c.y * (h / 2 - r) + sinf(t) * r, 0)), k, size) else { return }
                    if k > 0 { q = q - V2(Float(apart.dx), Float(apart.dy)) }; let at = CGPoint(x: CGFloat(q.x), y: CGFloat(q.y)); if first { path.move(to: at); first = false } else { path.addLine(to: at) }
                } }
                path.closeSubpath(); out = out.map { $0.union(path, using: .winding) } ?? path
            }
        }
        for q in panels where q !== p && !q.isDock && q.fade > 0.35 && !q.lamp && simd_length(q.shownPos - head.position) < mine + 0.02 && touching(a, patch(q), 0) { let k = sizeOf(q); cut(q.model, q.w * k, q.h * k, q.corner * k * (0.25 + set.round * 0.15)) }
        if orbFade > 0.1 { cut(M4(at: orbAt, facing: head.position), 0.05, 0.05, 0.025) }; if pillFade > 0.1 { cut(M4(at: pillAt, facing: head.position), 0.115, 0.036, 0.018) }
        return out
    }
    func runDirect() {
        guard let p = by["web"] else { return }; let d = browser.deck, n = browser.now
        guard direct else { if pair.on { pair.off(d, n); view.insertSubview(pair, belowSubview: mtk) }; gfx.inStep = false; holed = false; return }
        let size = mtk.bounds.size, m = p.model, k = sizeOf(p), x = p.w * k / 2, y = p.h * k / 2; gfx.inStep = true
        guard simd_dot(simd_normalize(p.shownPos - head.position), head.forward) > 0.2, let c = onScreen(m.move(V3(0, 0, 0)), -1, size), let c2 = onScreen(m.move(V3(0, 0, 0)), 1, size), let l = onScreen(m.move(V3(-x, 0, 0)), -1, size), let r = onScreen(m.move(V3(x, 0, 0)), -1, size), let t = onScreen(m.move(V3(0, y, 0)), -1, size), let b = onScreen(m.move(V3(0, -y, 0)), -1, size) else { pair.isHidden = true; return }
        let ex = (r - l) / Float(n.width), ey = (b - t) / Float(n.height), apart = CGVector(dx: CGFloat(c2.x - c.x), dy: CGFloat(c2.y - c.y)); pair.isHidden = false; pair.alpha = CGFloat(min(1, p.fade))
        let h = (hands + [pad]).first { $0.visible && $0.over == "web" && !($0 === pad && padInGame) }, at = h.flatMap { onScreen(head.position + $0.aim * $0.at, -1, size) }
        let hole = holes(p, size, apart); holed = hole != nil
        pair.show(d, n, CGAffineTransform(a: CGFloat(ex.x), b: CGFloat(ex.y), c: CGFloat(ey.x), d: CGFloat(ey.y), tx: 0, ty: 0), CGPoint(x: CGFloat(c.x), y: CGFloat(c.y)), apart: apart, half: size.width / 2, round: CGFloat(p.corner * (0.25 + set.round * 0.15) / p.w) * n.width, dot: at.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }, press: CGFloat(h?.press ?? 0), hole: hole)
        if view.subviews.firstIndex(of: pair).map({ $0 < (view.subviews.firstIndex(of: mtk) ?? 0) }) == true { view.insertSubview(pair, aboveSubview: mtk) }
    }
    /// puts a page back where it lives when it isn't on the sign-in screen
    func seat(_ b: Browser) { b.deck.transform = .identity; b.deck.frame = CGRect(origin: .zero, size: b.now); if b === browser { pair.box.insertSubview(b.deck, at: 0) } else { view.insertSubview(b.deck, at: 0) } }
}
