import UIKit
import EventKit
import simd

/// The home screen, and the slim bar that rides on the left side of whatever you're using.
extension Stage {
    static let apps: [(String, UInt32, UInt32)] = [("web", 0x5aa9ff, 0x2b62e0), ("watch", 0xff8a8a, 0xc22a4a), ("music", 0xff8fb0, 0xe02f6b), ("weather", 0x7cc4ff, 0x2f7fe0), ("claude", 0xf0a583, 0xcf6a48), ("notes", 0xffd76a, 0xf0a42e), ("photo", 0xff9fc4, 0x9a7bff), ("film", 0x8b7bff, 0x4a3fd0), ("play", 0x7fe3c4, 0x1f9e8a), ("today", 0xff8f86, 0xe0453f), ("places", 0x74d6ff, 0x1e8fb8), ("laptop", 0xb9c3d3, 0x6a7789), ("clock", 0x9aa4b5, 0x3a4150), ("board", 0xffb27a, 0xe56b3a), ("planet", 0xe6cf9c, 0x9a7344), ("model", 0x8fe08a, 0x2f9a56), ("zoom", 0xa8b8ff, 0x5566c8)]
    static let railItems = ["home", "web", "watch", "music", "weather", "claude", "notes", "photo", "controls"]
    /// windows that count as something you're using
    private static let mains = ["home", "web", "claude", "laptop", "notes", "photo", "film", "play", "today", "places", "fit", "weather", "music", "watch"]
    static func look(_ id: String) -> (String, String) { id == "home" ? ("Home", "house") : actions.first { $0.0 == id }.map { ($0.1, $0.2) } ?? (id, "circle") }

    func buildHome() {
        let home = Panel("home", "Home", 0.84, 0.52, px: 1500); home.home = V2(0, 0.06); home.dist = 1.2; home.fixedShape = true; add(home) { [weak self] p in self?.drawHome(p) }
        home.onOpen = { [weak self] in if EKEventStore.authorizationStatus(for: .event) == .fullAccess { self?.day.read() }; self?.sky.read(); self?.tunes.read(ask: false); self?.guide.read(); self?.dressSky() }
        home.onClose = { [weak self] in self?.trimApps = false }; home.corner = 0.04; home.canvas?.fine = 1
        let rail = Panel("rail", "Apps", 0.062, 0.45, px: 198); rail.fixedShape = true; rail.corner = 0.031; add(rail) { [weak self] p in self?.drawRail(p) }; rail.parent = home; rail.side = true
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
        if from, let c = h.canvas, c.width > 0 {   // it grows out of the icon you pressed
            let q = h.hitRect, m = h.model, z = sizeOf(h), u = V3((Float(q.midX) / Float(c.width) - 0.5) * h.w * z, (0.5 - Float(q.midY) / Float(c.height)) * h.h * z, 0.02)
            p.shownPos = m.move(u); p.pop = 0.16; p.popSpeed = 2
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
    /// Mostly pictures and things that are happening now: the sky outside, something to watch, your music, what's next. Apps are underneath.
    func drawHome(_ p: Pen) {
        let M: CGFloat = 46, now = Date(), f = DateFormatter(), again: () -> Void = { [weak self] in self?.redraw("home") }; f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"
        let clock = f.string(from: now); p.text(clock, M + 4, 78, 76, .medium); let cw0 = p.width(clock, p.font(76, .medium)); f.setLocalizedDateFormatFromTemplate("EEEMMMMd"); p.text(f.string(from: now), M + cw0 + 28, 84, 30, .medium, p.soft, max: 250)
        let sr = CGRect(x: 548, y: 42, width: 404, height: 74); p.card(sr, 37, 1.2); p.symbol("magnifyingglass", sr.minX + 40, sr.midY, 28, p.soft); p.text("Search or type anything", sr.minX + 72, sr.midY, 28, .regular, p.soft, max: 310)
        p.hits.append(Hit(rect: sr, repeats: false) { [weak self] in guard let self else { return }; self.openApp("web"); self.browser.home = true; self.browser.onChange?(); self.typed = ""; self.typingTo = "webbar"; self.show("keys", true); self.redraw("webbar"); self.redraw("keys") })
        let b = UIDevice.current.batteryLevel, tr = CGRect(x: 972, y: 42, width: b >= 0 ? 386 : 482, height: 74)
        p.choices(tr, ["Home", "Web", "More"], homePage, size: 27) { [weak self] i in self?.homePage = i; self?.trimApps = false; self?.dressSky() }
        if b >= 0 { p.text("\(Int((b * 100).rounded()))%", p.w - M - 4, 79, 30, .semibold, b <= 0.2 ? UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1) : p.ink, align: 2) }
        if homePage == 2 { drawStore(p); return }
        if homePage == 1 { let a = CGRect(x: M, y: 146, width: p.w - M * 2, height: p.h - 146 - 40); p.card(a, 54); drawMine(p, a); return }
        func go(_ r: CGRect, _ id: String) { p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.openApp(id) }) }
        // the sky outside
        let w1 = CGRect(x: M, y: 146, width: 410, height: 320), k = by["home"].map { CGFloat($0.w) / p.w } ?? 0
        by["home"]?.skyIn = V4(Float((w1.midX - p.w / 2) * k), Float((w1.midY - p.h / 2) * k), Float(w1.width * k), Float(w1.height * k))
        if let t = sky.temp { let n = Sky.look(sky.code, sky.bright); p.text(sky.place.isEmpty ? "Here" : sky.place, w1.minX + 32, w1.minY + 46, 29, .semibold, .white, max: 340); p.text(deg(t), w1.minX + 26, w1.minY + 140, 128, .light, .white); p.text(n.0, w1.minX + 32, w1.maxY - 78, 31, .semibold, .white, max: 340); if let d = sky.days.first { p.text("High \(deg(d.high))   Low \(deg(d.low))", w1.minX + 32, w1.maxY - 38, 25, .medium, UIColor(white: 1, alpha: 0.85), max: 340) } }
        else { p.symbol("location.circle", w1.minX + 60, w1.minY + 66, 54, .white); p.text("Weather", w1.minX + 32, w1.maxY - 78, 34, .semibold, .white); p.text("Open it to turn it on", w1.minX + 32, w1.maxY - 38, 25, .medium, UIColor(white: 1, alpha: 0.85)) }
        go(w1, "weather")
        // the page you left, or something for tonight
        let w2 = CGRect(x: w1.maxX + 22, y: 146, width: 580, height: 320), on = browser.tabs.indices.contains(browser.at) && browser.web.url != nil
        func title(_ small: String, _ big: String) { p.text(small, w2.minX + 32, w2.maxY - 84, 25, .medium, UIColor(white: 1, alpha: 0.85), max: 510); p.text(big, w2.minX + 32, w2.maxY - 42, 38, .bold, .white, max: 510) }
        if on { p.photo(w2, 52, browser.shots[ObjectIdentifier(browser.web)] ?? Art.image("Night lake"), shade: 0.85); title("Pick up where you left off", browser.name(browser.at)); p.hits.append(Hit(rect: w2, repeats: false) { [weak self] in guard let self else { return }; self.browser.home = false; self.browser.onChange?(); self.openApp("web") }) }
        else if let s = tonight { p.photo(w2, 52, guide.back(s).flatMap { Pics.all.get($0, 1000, again) } ?? Pics.all.get(s.big, 900, again) ?? Art.image("Theater"), shade: 0.85); title(guide.new.contains(s) ? "New today" : "A favorite", s.name); p.hits.append(Hit(rect: w2, repeats: false) { [weak self] in self?.watchTab = 0; self?.watchOn = s; self?.openApp("watch") }) }
        else { p.photo(w2, 52, Art.image("Theater"), shade: 0.8); title("Shows and free films", "Find something to watch"); go(w2, "watch") }
        if !back.isEmpty {   // everything you had open last time, where it was
            let n = back.count; p.button(CGRect(x: w2.maxX - 356, y: w2.minY + 24, width: 332, height: 68), n == 1 ? "Bring back 1 window" : "Bring back \(n) windows", on: true, size: 26) { [weak self] in guard let self else { return }; let w = self.back; self.back = []; self.use(w); self.show("home", false); self.emptyAt = nil; self.saveWindows(); self.tick(.unfold) }
        }
        // your music
        let w3 = CGRect(x: w2.maxX + 22, y: 146, width: p.w - M - w2.maxX - 22, height: 320)
        if let c = tunes.cover, !tunes.title.isEmpty {
            p.photo(w3, 52, c, shade: 0.9); p.text(tunes.title, w3.minX + 28, w3.maxY - 124, 31, .semibold, .white, max: w3.width - 56); p.text(tunes.by, w3.minX + 28, w3.maxY - 88, 24, .medium, UIColor(white: 1, alpha: 0.8), max: w3.width - 56); go(w3, "music")
            for (i, s) in ["backward.fill", tunes.playing ? "pause.fill" : "play.fill", "forward.fill"].enumerated() { let q = CGRect(x: w3.minX + 22 + CGFloat(i) * 78, y: w3.maxY - 72, width: 62, height: 58); p.symbol(s, q.midX, q.midY, i == 1 ? 38 : 27, .white); p.hits.append(Hit(rect: q, repeats: false) { [weak self] in i == 1 ? self?.tunes.toggle() : self?.tunes.skip(i - 1) }) }
        } else { p.glowCard(w3, 52, RGB(hex: 0xff7aa8), RGB(hex: 0x7a4dff)); p.symbol("music.note", w3.minX + 62, w3.minY + 70, 56, .white); p.text("Music", w3.minX + 30, w3.maxY - 78, 34, .semibold, .white); p.text("From your phone", w3.minX + 30, w3.maxY - 38, 25, .medium, UIColor(white: 1, alpha: 0.85), max: w3.width - 60); go(w3, "music") }
        // what's next, your notes, and where to sit
        let y = w1.maxY + 20, h: CGFloat = 148, n1 = CGRect(x: M, y: y, width: 410, height: h), n2 = CGRect(x: n1.maxX + 22, y: y, width: 360, height: h); p.card(n1, 44); p.card(n2, 44); go(n1, "today"); go(n2, "notes")
        p.text("Up next", n1.minX + 30, y + 36, 24, .medium, p.soft); p.text("Notes", n2.minX + 30, y + 36, 24, .medium, p.soft)
        if let e = day.events.first { e.color.setFill(); p.rounded(CGRect(x: n1.minX + 30, y: y + 62, width: 6, height: 62), 3).fill(); p.text(e.title, n1.minX + 52, y + 77, 30, .semibold, max: 320); p.text(e.when, n1.minX + 52, y + 112, 24, .regular, p.soft, max: 320) } else { p.text("Nothing coming up", n1.minX + 30, y + 92, 30, .medium, max: 340) }
        let lines = note.split(separator: "\n").prefix(2); if lines.isEmpty { p.text("Nothing written yet", n2.minX + 30, y + 92, 30, .medium, max: 300) }; for (i, l) in lines.enumerated() { p.text(String(l.prefix(40)), n2.minX + 30, y + 76 + CGFloat(i) * 37, 27, .medium, max: 300) }
        let sx = n2.maxX + 22, pw = (p.w - M - sx - 3 * 14) / 4
        for (i, t) in Stage.watch.enumerated() {
            let r = CGRect(x: sx + CGFloat(i) * (pw + 14), y: y, width: pw, height: h); p.photo(r, 40, Art.image(t), shade: 0.75); p.text(t, r.midX, r.maxY - 26, 23, .semibold, .white, align: 1, max: pw - 16)
            if set.place == i { p.dot(r.maxX - 28, r.minY + 28, 15, .white); p.symbol("checkmark", r.maxX - 28, r.minY + 28, 16, UIColor(white: 0.1, alpha: 1), weight: .semibold) }
            p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.set.place = i })
        }
        // apps
        let a = CGRect(x: M, y: y + h + 20, width: p.w - M * 2, height: p.h - y - h - 20 - 36), c = 9, cw = a.width / CGFloat(c), ch = (a.height - 16) / 2; p.card(a, 48, 0.8)
        for (i, q) in Stage.apps.enumerated() {
            let x = a.minX + (CGFloat(i % c) + 0.5) * cw, top = a.minY + 14 + CGFloat(i / c) * ch, d: CGFloat = 80, r = CGRect(x: x - d / 2, y: top, width: d, height: d)
            p.orb(r, RGB(hex: q.1), RGB(hex: q.2)); p.symbol(Stage.look(q.0).1, x, r.midY, 36, .white, weight: .medium); p.text(Stage.look(q.0).0, x, r.maxY + 17, 22, .medium, align: 1, max: cw - 10)
            p.hits.append(Hit(rect: CGRect(x: x - cw / 2 + 6, y: top - 4, width: cw - 12, height: ch - 2), repeats: false) { [weak self] in self?.openApp(q.0) })
        }
    }
}
