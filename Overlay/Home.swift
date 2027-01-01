import UIKit
import EventKit
import simd

/// The home screen, and the slim bar that rides on the left side of whatever you're using.
extension Stage {
    static let apps: [(String, UInt32, UInt32)] = [("web", 0x5aa9ff, 0x2b62e0), ("claude", 0xf0a583, 0xcf6a48), ("notes", 0xffd76a, 0xf0a42e), ("photo", 0xff9fc4, 0x9a7bff), ("film", 0x8b7bff, 0x4a3fd0), ("play", 0x7fe3c4, 0x1f9e8a), ("today", 0xff8f86, 0xe0453f), ("places", 0x74d6ff, 0x1e8fb8), ("laptop", 0xb9c3d3, 0x6a7789), ("clock", 0x9aa4b5, 0x3a4150), ("board", 0xffb27a, 0xe56b3a), ("planet", 0xe6cf9c, 0x9a7344), ("portal", 0x6d78ff, 0x1c1f5e), ("model", 0x8fe08a, 0x2f9a56), ("zoom", 0xa8b8ff, 0x5566c8)]
    static let railItems = ["home", "web", "claude", "notes", "photo", "film", "play", "controls"]
    /// windows that count as something you're using
    private static let mains = ["home", "web", "claude", "laptop", "notes", "photo", "film", "play", "today", "places", "fit"]
    static func look(_ id: String) -> (String, String) { id == "home" ? ("Home", "house") : actions.first { $0.0 == id }.map { ($0.1, $0.2) } ?? (id, "circle") }

    func buildHome() {
        let home = Panel("home", "Home", 0.84, 0.52, px: 1500); home.home = V2(0, 0.06); home.dist = 1.2; home.fixedShape = true; add(home) { [weak self] p in self?.drawHome(p) }
        home.onOpen = { [weak self] in if EKEventStore.authorizationStatus(for: .event) == .fullAccess { self?.day.read() }; self?.show("hometabs", true) }
        let tabs = Panel("hometabs", "Tabs", 0.4, 0.056, px: 760); tabs.fixedShape = true; tabs.corner = 0.028; add(tabs) { [weak self] p in self?.drawTabs(p) }; tabs.parent = home; tabs.lift = 0.02
        home.onClose = { [weak self] in self?.show("hometabs", false); self?.trimApps = false }
        let rail = Panel("rail", "Apps", 0.062, 0.4, px: 198); rail.fixedShape = true; rail.corner = 0.031; add(rail) { [weak self] p in self?.drawRail(p) }; rail.parent = home; rail.side = true
    }
    /// what you touched last, as long as it's still open
    var front: Panel? {
        if let p = by[frontId], p.open { return p }
        return Stage.mains.compactMap { by[$0] }.first { $0.open }
    }
    func touched(_ p: Panel) { let q = p.side ? nil : p.parent ?? p; if let q, Stage.mains.contains(q.id), frontId != q.id { frontId = q.id; redraw("rail") } }
    func layRail(_ now: Double) {
        guard let r = by["rail"] else { return }
        let on = set.rail && helloAt == nil && game.part == .off && !cinemaOn && !handsOff && by["setup"]?.open != true
        if on, let f = front { if r.parent !== f { r.parent = f; r.repaint(set) }; if !r.open { r.open = true; r.repaint(set) } } else if r.open { r.open = false }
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
        frontId = id; if from { show("home", false) }; redraw("rail"); saveWindows()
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
    func drawHome(_ p: Pen) {
        let M: CGFloat = 46, now = Date(), f = DateFormatter(); f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"
        p.text(f.string(from: now), M + 8, 84, 84, .light); f.setLocalizedDateFormatFromTemplate("EEEEMMMMd"); p.text(f.string(from: now), M + 262, 88, 32, .regular, p.soft, max: 330)
        p.button(CGRect(x: 690, y: 42, width: 560, height: 84), "", radius: 42) { [weak self] in
            guard let self else { return }; self.openApp("web"); self.browser.home = true; self.browser.onChange?(); self.typed = ""; self.typingTo = "webbar"; self.show("keys", true); self.redraw("webbar"); self.redraw("keys")
        }
        p.symbol("magnifyingglass", 742, 84, 34, p.soft); p.text("Search or type an address", 782, 84, 31, .regular, p.soft)
        let b = UIDevice.current.batteryLevel; if b >= 0 { p.text("\\(Int((b * 100).rounded()))%", p.w - M - 10, 84, 36, .medium, b <= 0.2 ? UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1) : p.ink, align: 2) }
        if homePage == 2 { drawStore(p); return }
        // apps
        let a = CGRect(x: M, y: 152, width: 916, height: 560), cw = a.width / 5, ch: CGFloat = 181; p.card(a, 54); if homePage == 1 { drawMine(p, a) }
        for (i, q) in (homePage == 0 ? Stage.apps : []).enumerated() {
            let x = a.minX + (CGFloat(i % 5) + 0.5) * cw, y = a.minY + 20 + CGFloat(i / 5) * ch, d: CGFloat = 112, r = CGRect(x: x - d / 2, y: y, width: d, height: d)
            p.orb(r, RGB(hex: q.1), RGB(hex: q.2)); p.symbol(Stage.look(q.0).1, x, r.midY, 50, .white, weight: .regular); p.text(Stage.look(q.0).0, x, r.maxY + 26, 28, .regular, align: 1, max: cw - 12)
            p.hits.append(Hit(rect: CGRect(x: x - cw / 2 + 12, y: y - 8, width: cw - 24, height: ch - 12), repeats: false) { [weak self] in self?.openApp(q.0) })
        }
        // a picture card on top, then what's next and your notes
        let x = a.maxX + 22, w = p.w - M - x, hero = CGRect(x: x, y: 152, width: w, height: 250), hour = Calendar.current.component(.hour, from: now)
        p.photo(hero, 48, Art.image(hour >= 19 || hour < 5 ? "Night lake" : "Morning"))
        let going = browser.tabs.indices.contains(browser.at) && browser.web.url != nil
        p.text(going ? "Pick up where you left off" : hour < 5 || hour >= 18 ? "Good evening" : hour < 12 ? "Good morning" : "Good afternoon", hero.minX + 32, hero.maxY - 84, going ? 27 : 40, going ? .regular : .semibold, .white, max: w - 64)
        p.text(going ? browser.name(browser.at) : "What do you want to do?", hero.minX + 32, hero.maxY - 42, going ? 36 : 28, going ? .semibold : .regular, .white, max: w - 64)
        p.hits.append(Hit(rect: hero, repeats: false) { [weak self] in guard let self else { return }; if going { self.browser.home = false; self.browser.onChange?() }; self.openApp("web") })
        func tile(_ r: CGRect, _ t: String, _ id: String) { p.card(r, 40); p.text(t, r.minX + 28, r.minY + 34, 25, .medium, p.soft); p.symbol("chevron.right", r.maxX - 32, r.minY + 34, 20, p.soft); p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.openApp(id) }) }
        let up = CGRect(x: x, y: 420, width: w, height: 138), no = CGRect(x: x, y: 574, width: w, height: 138)
        tile(up, "Up next", "today"); tile(no, "Notes", "notes")
        if let e = day.events.first { e.color.setFill(); p.rounded(CGRect(x: up.minX + 28, y: up.minY + 60, width: 6, height: 60), 3).fill(); p.text(e.title, up.minX + 50, up.minY + 74, 31, .medium, max: w - 84); p.text(e.when, up.minX + 50, up.minY + 109, 25, .regular, p.soft, max: w - 84) } else { p.text("Nothing coming up", up.minX + 28, up.minY + 88, 32, .regular, max: w - 60) }
        let lines = note.split(separator: "\n").prefix(2); if lines.isEmpty { p.text("Nothing written yet", no.minX + 28, no.minY + 88, 32, .regular, max: w - 60) }
        for (i, l) in lines.enumerated() { p.text(String(l.prefix(40)), no.minX + 28, no.minY + 73 + CGFloat(i) * 38, 28, .regular, max: w - 60) }
        // where to watch, and quick buttons
        let s = CGRect(x: M, y: 734, width: 868, height: 148), pw = (s.width - 48) / 4
        for (i, t) in Stage.watch.enumerated() {
            let r = CGRect(x: s.minX + CGFloat(i) * (pw + 16), y: s.minY, width: pw, height: s.height); p.photo(r, 40, Art.image(t), shade: 0.7); p.text(t, r.minX + 22, r.maxY - 28, 27, .semibold, .white)
            if set.place == i { UIColor(white: 1, alpha: 0.95).setStroke(); let o = p.rounded(r.insetBy(dx: 2, dy: 2), 38); o.lineWidth = 5; o.stroke(); p.dot(r.maxX - 28, r.minY + 28, 15, .white); p.symbol("checkmark", r.maxX - 28, r.minY + 28, 16, UIColor(white: 0.1, alpha: 1), weight: .semibold) }
            p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.set.place = i })
        }
        let q = CGRect(x: s.maxX + 22, y: 734, width: p.w - M - s.maxX - 22, height: 148); p.card(q, 48)
        let all: [(String, String)] = [("keyboard", "keys"), ("scope", "center"), ("rectangle.3.group", "all"), ("mic", "talk"), ("switch.2", "controls"), ("gearshape", "fit")] + (homePage == 1 && !myApps.isEmpty ? [(trimApps ? "checkmark" : "minus.circle", "trim")] : []), qs = (q.width - 24) / CGFloat(all.count)
        for (i, k) in all.enumerated() { let d: CGFloat = min(88, qs - 8); p.button(CGRect(x: q.minX + 12 + (CGFloat(i) + 0.5) * qs - d / 2, y: q.midY - d / 2, width: d, height: d), "", on: k.1 == "talk" && voice.on || k.1 == "trim" && trimApps, size: 38, symbol: k.0, radius: d / 2) { [weak self] in if k.1 == "trim" { self?.trimApps.toggle() } else { k.1 == "fit" ? self?.openApp("fit") : self?.act(k.1) } } }
    }
}
