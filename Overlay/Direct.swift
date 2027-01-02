import UIKit
import simd

/// Shows the page itself to each eye, instead of a copy of it. Video plays at full speed and full sharpness, and players that won't be copied can still be watched, because nothing is copied.
final class EyePair: UIView {
    override class var layerClass: AnyClass { CAReplicatorLayer.self }
    let box = UIView(), dot = UIView()
    private(set) var on = false
    private var twin: CAReplicatorLayer { layer as! CAReplicatorLayer }
    override init(frame: CGRect) {
        super.init(frame: frame); isUserInteractionEnabled = false; addSubview(box); twin.instanceCount = 1
        dot.bounds = CGRect(x: 0, y: 0, width: 14, height: 14); dot.layer.cornerRadius = 7; dot.backgroundColor = .white; dot.layer.shadowOpacity = 0.5; dot.layer.shadowRadius = 4; dot.layer.shadowOffset = CGSize(width: 0, height: 0); dot.isHidden = true; box.addSubview(dot)
    }
    required init?(coder: NSCoder) { nil }
    func off(_ deck: UIView, _ size: CGSize) {
        guard on else { return }; on = false; twin.instanceCount = 1; box.clipsToBounds = false; box.frame = bounds; dot.isHidden = true
        deck.transform = .identity; deck.layer.cornerRadius = 0; deck.frame = CGRect(origin: .zero, size: size)
    }
    /// m: where the page goes for the left eye. apart: how far over the right eye's one is
    func show(_ deck: UIView, _ size: CGSize, _ m: CGAffineTransform, _ at: CGPoint, apart: CGVector, half: CGFloat, round: CGFloat, dot d: CGPoint?, press: CGFloat) {
        on = true; CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        let left = max(0, half - apart.dx); box.clipsToBounds = true; box.frame = CGRect(x: left, y: 0, width: half - left, height: bounds.height)
        if deck.bounds.size != size { deck.bounds = CGRect(origin: .zero, size: size) }
        deck.center = CGPoint(x: at.x - left, y: at.y); deck.transform = m; deck.layer.cornerRadius = round; deck.layer.masksToBounds = true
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
    var directOK: Bool {
        guard set.direct, split, helloAt == nil, signView == nil, ready, let p = by["web"], p.open, p.isMedia, p.fade > 0.97, p.unfoldAt == nil, browser.live, game.part == .off, gfx.photoMix < 0.02 else { return false }
        let a = patch(p); return !panels.contains { $0 !== p && $0.open && !$0.lamp && !$0.tucked && !$0.isDock && $0.parent !== p && $0.fade > 0.05 && touching(a, patch($0), 0) }
    }
    func runDirect() {
        guard let p = by["web"] else { return }; let d = browser.deck, n = browser.now
        direct = directOK; guard direct else { if pair.on { pair.off(d, n); view.insertSubview(pair, belowSubview: mtk) }; return }
        let size = mtk.bounds.size, m = p.model, k = sizeOf(p), x = p.w * k / 2, y = p.h * k / 2
        guard let c = onScreen(m.move(V3(0, 0, 0)), -1, size), let c2 = onScreen(m.move(V3(0, 0, 0)), 1, size), let l = onScreen(m.move(V3(-x, 0, 0)), -1, size), let r = onScreen(m.move(V3(x, 0, 0)), -1, size), let t = onScreen(m.move(V3(0, y, 0)), -1, size), let b = onScreen(m.move(V3(0, -y, 0)), -1, size) else { pair.isHidden = true; return }
        let ex = (r - l) / Float(n.width), ey = (b - t) / Float(n.height); pair.isHidden = false
        let h = (hands + [pad]).first { $0.visible && $0.over == "web" }, at = h.flatMap { onScreen(head.position + $0.aim * $0.at, -1, size) }
        pair.show(d, n, CGAffineTransform(a: CGFloat(ex.x), b: CGFloat(ex.y), c: CGFloat(ey.x), d: CGFloat(ey.y), tx: 0, ty: 0), CGPoint(x: CGFloat(c.x), y: CGFloat(c.y)), apart: CGVector(dx: CGFloat(c2.x - c.x), dy: CGFloat(c2.y - c.y)), half: size.width / 2, round: 26, dot: at.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }, press: CGFloat(h?.press ?? 0))
        if pair.layer.zPosition != 0 || view.subviews.firstIndex(of: pair).map({ $0 < (view.subviews.firstIndex(of: mtk) ?? 0) }) == true { view.insertSubview(pair, aboveSubview: mtk) }
    }
    /// puts a page back where it lives when it isn't on the sign-in screen
    func seat(_ b: Browser) { b.deck.transform = .identity; b.deck.frame = CGRect(origin: .zero, size: b.now); if b === browser { pair.box.insertSubview(b.deck, at: 0) } else { view.insertSubview(b.deck, at: 0) } }
}
