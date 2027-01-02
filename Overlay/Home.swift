import UIKit
import EventKit
import simd

/// The home screen, and the slim bar that rides on the left side of whatever you're using.
extension Stage {
    static let apps: [(String, UInt32, UInt32)] = [("web", 0x5aa9ff, 0x2b62e0), ("watch", 0xff8a8a, 0xc22a4a), ("music", 0xff8fb0, 0xe02f6b), ("weather", 0x7cc4ff, 0x2f7fe0), ("claude", 0xf0a583, 0xcf6a48), ("notes", 0xffd76a, 0xf0a42e), ("photo", 0xff9fc4, 0x9a7bff), ("film", 0x8b7bff, 0x4a3fd0), ("play", 0x7fe3c4, 0x1f9e8a), ("today", 0xff8f86, 0xe0453f), ("places", 0x74d6ff, 0x1e8fb8), ("laptop", 0xb9c3d3, 0x6a7789), ("clock", 0x9aa4b5, 0x3a4150), ("board", 0xffb27a, 0xe56b3a), ("planet", 0xe6cf9c, 0x9a7344), ("model", 0x8fe08a, 0x2f9a56), ("zoom", 0xa8b8ff, 0x5566c8)]
    static let railItems = ["home", "web", "watch", "music", "weather", "claude", "notes", "photo", "controls"]
    /// windows that count as something you're using
    private static let mains = ["home", "web", "claude", "laptop", "notes", "photo", "film", "play", "today", "places", "fit", "weather", "music", "watch", "apps"]
    static func look(_ id: String) -> (String, String) { id == "home" ? ("Home", "house") : id == "apps" ? ("All apps", "square.grid.2x2") : actions.first { $0.0 == id }.map { ($0.1, $0.2) } ?? (id, "circle") }

    func buildHome() {
        let home = Panel("home", "Home", 0.46, 0.43, px: 920); home.home = V2(0, 0.06); home.dist = 1.2; home.fixedShape = true; add(home) { [weak self] p in self?.drawHome(p) }
        home.onOpen = { [weak self] in if EKEventStore.authorizationStatus(for: .event) == .fullAccess { self?.day.read() }; self?.sky.read(); self?.tunes.read(ask: false); self?.guide.read(); self?.dressSky() }
        home.corner = 0.04; home.canvas?.fine = 1
        let rail = Panel("rail", "Apps", 0.062, 0.45, px: 198); rail.fixedShape = true; rail.corner = 0.031; add(rail) { [weak self] p in self?.drawRail(p) }; rail.parent = home; rail.side = true
    }
    /// what you touched last, as long as it's still open
    var front: Panel? {
        if let p = by[frontId], p.open { return p }
        return Stage.mains.compactMap { by[$0] }.first { $0.open }
    }
    func touched(_ p: Panel) { let q = p.side ? nil : p.parent ?? p; if let q, Stage.mains.contains(q.id), frontId != q.id { frontId = q.id; redraw("rail") } }
    static func isMain(_ p: Panel) -> Bool { mains.contains(p.id) }
    func layRail(_ now: Double) {
        guard let r = by["rail"] else { return }
        let on = set.rail && helloAt == nil && game.part == .off && !cinemaOn && !handsOff && by["setup"]?.open != true
        if on, let f = front { if r.parent !== f { r.parent = f; r.repaint(set) }; r.wakeAt = f.id == "home" ? now : r.wakeAt; if !r.open { r.open = true; r.repaint(set) } } else if r.open { r.open = false }
        // look at it with your dot for a moment and the names come out
        if r.hot { railAt = railAt ?? now; railLeft = now } else if now - railLeft > 0.5 { railAt = nil }
        let wide: Float = railAt.map { now - $0 > 0.35 } == true ? 0.205 : 0.062
        if r.w != wide { r.w = wide; r.repaint(set) }
        // nothing left open: home comes back
        if let t = emptyAt, now - t > 0.45 {
            emptyAt = nil
            if homeComes, helloAt == nil, game.part == .off, by["setup"]?.open != true, !panels.contains(where: { $0.open && !$0.isDock && $0.parent == nil && !["banner", "caption", "center"].contains($0.id) }) { show("home", true) }
        }
    }
    /// keeps the bar at the left edge, following the curve of the window
    func rideSide(_ c: Panel, _ p: Panel) {
        let m = p.model, k = sizeOf(p); c.scale = min(1.15, p.scale); let ck = sizeOf(c), cv = curveOf(p)
        let X = V3(m.columns.0.x, m.columns.0.y, m.columns.0.z), Z = V3(m.columns.2.x, m.columns.2.y, m.columns.2.z), s = -(p.w * k / 2 + (0.02 + c.w0) * ck) + c.w * ck / 2, t = s * cv
        let at = cv > 0.001 ? X * (sinf(t) / cv) + Z * ((1 - cosf(t)) / cv) : X * s, n = cv > 0.001 ? Z * cosf(t) - X * sinf(t) : Z
        c.pos = p.shownPos + at + n * 0.03; c.shownPos = c.pos; c.facing = c.pos + n; c.up = p.up0(m)
    }
    /// opens an app, or brings it back in front of you if it's already open. Coming from home, it takes home's place
    func openApp(_ id: String) {
        guard let p = by[id] else { act(id); return }
        let h = by["home"]!, from = h.open && id != "home"
        if !p.open { show(id, true) }
        if p.wall == nil {
            let a = angles(simd_normalize(p.pos - head.position)), f = angles(head.forward)
            if from { let d = direction(angles(simd_normalize(h.pos - head.position)).yaw, p.home.y); p.pos = head.position + d * p.dist; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil }
            else if abs(wrap(a.yaw - f.yaw)) > 0.5 || abs(a.pitch - f.pitch) > 0.5 { p.pos = head.position + direction(f.yaw, clamp(p.home.y, -0.4, 0.4)) * p.dist; p.facing = head.position; p.pinAt = nil }
        }
        if from, let c = h.canvas, c.width > 0 {   // it grows out of the icon you pressed
            let q = h.hitRect, m = h.model, z = sizeOf(h), u = V3((Float(q.midX) / Float(c.width) - 0.5) * h.w * z, (0.5 - Float(q.midY) / Float(c.height)) * h.h * z, 0.02)
            p.shownPos = m.move(u); p.pop = 0.16; p.popSpeed = 2
        }
        frontId = id; if from { show("home", false) }; tidy(p); redraw("rail"); saveWindows()
    }
    func drawRail(_ p: Pen) {
        let n = Stage.railItems.count, d: CGFloat = 138, pad = (198 - d) / 2, step = (p.h - pad * 2 - d) / CGFloat(n - 1), wide = p.w > 300
        for (i, id) in Stage.railItems.enumerated() {
            let q = Stage.look(id), y = pad + CGFloat(i) * step, here = id == "controls" ? by["center"]?.open == true : front?.id == id, r = CGRect(x: pad, y: y, width: wide ? p.w - pad * 2 : d, height: d)
            let open = by[id]?.open == true && !here
            if here { UIColor(white: 1, alpha: 0.94).setFill(); p.rounded(r, d / 2).fill() }
            p.symbol(q.1, pad + d / 2, y + d / 2, 60, here ? UIColor(white: 0.1, alpha: 1) : p.ink)
            if wide { p.text(q.0, pad + d + 14, y + d / 2, 50, .medium, here ? UIColor(white: 0.1, alpha: 1) : p.ink, max: p.w - pad * 2 - d - 30) }
            if open { p.dot(pad + 2, y + d / 2, 6, p.accent) }
            p.hits.append(Hit(rect: r.insetBy(dx: -8, dy: -4), repeats: false) { [weak self] in guard let self else { return }; if id == "controls" { self.toggleCenter() } else { self.openApp(id) }; self.redraw("rail") })
        }
    }
}
