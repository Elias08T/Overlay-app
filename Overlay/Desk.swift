import EventKit
import UIKit
import simd

/// Home: one clean window in front of you, small cards angled in on both sides, and three setups you can switch between.
extension Stage {
    static let modes: [(name: String, apps: [String])] = [("Chill", ["watch", "music", "web", "photo"]), ("School", ["notes", "today", "web", "claude"]), ("Gaming", ["site:Xbox", "site:GeForce NOW", "play", "site:Chess"])]
    static let cards = ["cweather", "cnotes", "cmusic", "cnext"]
    var onCard: Bool { self.set.sides && helloAt == nil && game.part == .off && !cinemaOn && !handsOff && by["setup"]?.open != true }

    func buildDesk() {
        func add1(_ id: String, _ t: String, _ w: Float, _ h: Float, _ px: Float, _ draw: @escaping (Pen) -> Void) { let p = Panel(id, t, w, h, px: px); p.fixedShape = true; p.corner = 0.034; p.card = true; add(p, draw); p.canvas?.fine = 1; p.parent = by["home"] }
        add1("cweather", "Weather", 0.29, 0.27, 580) { [weak self] p in self?.drawSkyCard(p) }; add1("cnotes", "Notes", 0.29, 0.125, 580) { [weak self] p in self?.drawNoteCard(p) }
        add1("cmusic", "Music", 0.29, 0.27, 580) { [weak self] p in self?.drawTuneCard(p) }; add1("cnext", "Up next", 0.29, 0.125, 580) { [weak self] p in self?.drawNextCard(p) }
        add1("ctabs", "Setups", 0.36, 0.062, 720) { [weak self] p in guard let self else { return }; p.choices(CGRect(x: 0, y: 0, width: p.w, height: p.h), Stage.modes.map { $0.name }, self.mode, size: 42, bare: true) { [weak self] i in self?.turnTo(i) } }
        add1("csearch", "Search", 0.4, 0.062, 800) { [weak self] p in p.symbol("magnifyingglass", 62, p.h / 2, 42, p.ink, weight: .medium); p.text("Search or type anything", 110, p.h / 2, 40, .medium, p.soft, max: p.w - 210); p.symbol("mic.fill", p.w - 62, p.h / 2, 38, self?.voice.on == true ? p.accent : p.soft)
            p.hits.append(Hit(rect: CGRect(x: 0, y: 0, width: p.w - 124, height: p.h), repeats: false) { [weak self] in self?.search() }); p.hits.append(Hit(rect: CGRect(x: p.w - 116, y: 0, width: 110, height: p.h), repeats: false) { [weak self] in self?.voice.toggle(); self?.redraw("csearch") }) }
        by["ctabs"]!.corner = 0.031; by["csearch"]!.corner = 0.031
        let apps = Panel("apps", "All apps", 0.84, 0.52, px: 1500); apps.home = V2(0, 0.06); apps.dist = 1.25; apps.fixedShape = true; apps.corner = 0.04; add(apps) { [weak self] p in self?.drawApps(p) }; apps.canvas?.fine = 1; apps.onClose = { [weak self] in self?.trimApps = false }
    }
    func search() { openApp("web"); browser.home = true; browser.onChange?(); typed = ""; typingTo = "webbar"; show("keys", true); redraw("webbar"); redraw("keys") }
    /// Each setup remembers the windows you left open in it
    func turnTo(_ i: Int) {
        guard i != mode else { return }; let h = by["home"]!, was = states(); if let d = try? JSONEncoder().encode(was) { UserDefaults.standard.set(d, forKey: "mode\(mode)") }
        mode = i; UserDefaults.standard.set(i, forKey: "mode"); let w = UserDefaults.standard.data(forKey: "mode\(i)").flatMap { try? JSONDecoder().decode([WindowState].self, from: $0) } ?? []
        quiet = true; for p in panels where p.open && !p.isDock && p.parent == nil && !["home", "banner", "center"].contains(p.id) { show(p.id, false) }; quiet = false; back = w; _ = h; redraw("home"); redraw("ctabs"); tick(.big)
    }
    /// palm and pinch
    func goHome() {
        guard helloAt == nil else { return }; if by["setup"]?.open == true { if setupStep == 6 { triedPalm = true; tick(.open); redraw("setup") }; return }
        let h = by["home"]!, a = angles(simd_normalize(h.pos - head.position)), f = angles(head.forward), near = abs(wrap(a.yaw - f.yaw)) < 0.7 && abs(a.pitch - f.pitch) < 0.7
        if h.open, near, panels.contains(where: { $0 !== h && $0.open && !$0.isDock && $0.parent == nil && !["banner", "island", "caption", "center"].contains($0.id) }) { show("home", false) } else { openApp("home") }
    }

    // MARK: keeping windows apart
    struct Patch { var yaw: Float, pitch: Float, w: Float, h: Float }
    /// how much of your view a window takes up, and where
    func patch(_ p: Panel) -> Patch {
        let r = p.pos - head.position, d = max(0.3, simd_length(r)), a = angles(r / d), k = sizeOf(p) / max(0.01, p.pop); return Patch(yaw: a.yaw, pitch: a.pitch, w: atanf(p.w * k / 2 / d), h: atanf(p.h * k / 2 / d))
    }
    func touching(_ a: Patch, _ b: Patch, _ gap: Float) -> Bool { abs(wrap(a.yaw - b.yaw)) < a.w + b.w + gap && abs(a.pitch - b.pitch) < a.h + b.h + gap }
    private static let loose = ["banner", "caption", "center", "keys", "setup", "signin", "ask", "score", "lens", "board", "tools", "lamp0", "lamp1", "lamp2", "lamp3", "wlaptop", "wweb"]
    private func roomy() -> [Panel] { panels.filter { $0.open && !$0.isDock && $0.parent == nil && !Stage.loose.contains($0.id) } }
    /// the closest empty place for a window
    private func spotFor(_ q: Patch, _ taken: [Patch]) -> Patch {
        var best = q, least: Float = 1e9; let f = angles(head.forward).yaw
        for i in 0...64 { for s in [Float(1), -1] { for y in [q.pitch, 0.05, 0.42, -0.34] {
            var c = q; c.yaw = wrap(q.yaw + Float(i) * 0.045 * s); c.pitch = y; let cost = Float(i) * 0.045 + abs(y - q.pitch) * 1.3 + max(0, abs(wrap(c.yaw - f)) - 0.9) * 0.6
            if cost < least, !taken.contains(where: { touching(c, $0, 0.05) }) { least = cost; best = c }
        } } }
        return best
    }
    /// The window you just opened, moved or stretched stays where it is. Anything it would cover slides out of the way
    func tidy(_ p: Panel) {
        guard !Stage.loose.contains(p.id), p.parent == nil, !p.isDock, spread.isEmpty, !cinemaOn else { return }
        var taken = [patch(p)]; let all = roomy().filter { $0 !== p }; taken += all.filter { $0.wall != nil }.map { patch($0) }
        for q in all.filter({ $0.wall == nil }).sorted(by: { abs(wrap(patch($0).yaw - taken[0].yaw)) < abs(wrap(patch($1).yaw - taken[0].yaw)) }) {
            let a = patch(q); if !taken.contains(where: { touching(a, $0, 0.01) }) { taken.append(a); continue }
            let b = spotFor(a, taken); q.pos = head.position + direction(b.yaw, b.pitch) * simd_length(q.pos - head.position); q.facing = head.position; q.pinAt = nil; taken.append(b)
        }
    }
    /// something small finds its own empty place beside what's open
    func slip(_ p: Panel) {
        let a = patch(p), t = roomy().filter { $0 !== p }.map { patch($0) }; guard t.contains(where: { touching(a, $0, 0.03) }) else { return }
        let b = spotFor(a, t); p.pos = head.position + direction(b.yaw, b.pitch) * p.dist; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil
    }

    // MARK: the cards beside your window
    func layCards() {
        let f = front, on = onCard && f != nil && f!.wall == nil && f!.unfoldAt == nil
        for id in Stage.cards { let c = by[id]!; let same = ["cweather": "weather", "cnotes": "notes", "cmusic": "music", "cnext": "today"][id]!
            let v = on && by[same]!.open == false; if v, c.parent !== f { c.parent = f }; if c.open != v { c.open = v; if v { c.repaint(set); c.openedAt = CACurrentMediaTime() } } }
        let h = by["home"]!, t = h.open && helloAt == nil && h.unfoldAt == nil; for id in ["ctabs", "csearch"] { let c = by[id]!; if c.open != t { c.open = t; if t { c.repaint(set) } } }
    }
    /// gone for now if another window wants the space
    func cardHidden(_ c: Panel) -> Bool {
        guard let p = c.parent else { return true }; if ["ctabs", "csearch"].contains(c.id) { return false }
        let a = patch(c); return panels.contains { $0 !== p && $0.parent == nil && $0.open && !$0.isDock && !$0.lamp && !["banner", "caption", "tools"].contains($0.id) && touching(a, patch($0), -0.01) }
    }
    func rideCard(_ c: Panel, _ p: Panel) {
        c.scale = 1; let m = p.model, k = sizeOf(p), ck = sizeOf(c), up = p.up0(m), z = V3(m.columns.2.x, m.columns.2.y, m.columns.2.z)
        if c.id == "ctabs" || c.id == "csearch" {
            let y = c.id == "ctabs" ? p.h * k / 2 + 0.03 + c.h * ck / 2 : -(p.h * k / 2 + 0.075 * k + c.h * ck / 2); c.pos = p.shownPos + up * y + z * 0.01; c.shownPos = c.pos; c.facing = c.pos + z; c.up = up; return
        }
        // around you on the same circle as the window, each turned to face you
        let eye = p.facing, r = p.shownPos - eye, flat = max(0.4, (r.x * r.x + r.z * r.z).squareRoot()), a = angles(simd_normalize(V3(r.x, 0, r.z))).yaw, left = c.id == "cweather" || c.id == "cnotes", top = c.id == "cweather" || c.id == "cmusic"
        let half = curveOf(p) > 0.001 ? p.w * k / 2 / flat : atanf(p.w * k / 2 / flat), yaw = a + (left ? 1 : -1) * (half + (left && p.id != "home" ? 0.1 : left ? 0.095 : 0.055) + c.w * ck / 2 / flat)
        let big = by["cweather"]!.h * ck, low = by["cnotes"]!.h * ck, all = big + low + 0.02, y = top ? all / 2 - big / 2 : -all / 2 + low / 2
        c.pos = V3(eye.x, p.shownPos.y + y, eye.z) + direction(yaw, 0) * flat; c.shownPos = c.pos; c.facing = V3(eye.x, c.pos.y, eye.z); c.up = V3(0, 1, 0)
    }
    private func whole(_ p: Pen, _ id: String) { p.hits.append(Hit(rect: CGRect(x: 0, y: 0, width: p.w, height: p.h), repeats: false) { [weak self] in self?.openApp(id) }) }
    private func drawSkyCard(_ p: Pen) {
        whole(p, "weather"); let w = UIColor.white
        if let t = sky.temp { p.text(sky.place.isEmpty ? "Here" : sky.place, 44, 62, 40, .semibold, w, max: 490); p.text(deg(t), 38, 190, 168, .light, w); p.text(Sky.look(sky.code, sky.bright).0, 44, p.h - 112, 44, .semibold, w, max: 490); if let d = sky.days.first { p.text("High \(deg(d.high))   Low \(deg(d.low))", 44, p.h - 54, 36, .medium, UIColor(white: 1, alpha: 0.9), max: 490) } }
        else { p.symbol("location.circle", 86, 96, 76, w); p.text("Weather", 44, p.h - 118, 50, .semibold, w); p.text("Open it to turn it on", 44, p.h - 58, 36, .medium, UIColor(white: 1, alpha: 0.9), max: 490) }
    }
    private func drawNoteCard(_ p: Pen) {
        whole(p, "notes"); let l = note.split(separator: "\n").prefix(2).map(String.init); p.text("Notes", 40, 48, 34, .semibold, p.accent); if l.isEmpty { p.text("Nothing written yet", 40, p.h * 0.56, 42, .medium, max: 500) }
        for (i, t) in l.enumerated() { p.text(String(t.prefix(34)), 40, 112 + CGFloat(i) * 62, 40, i == 0 ? .semibold : .regular, i == 0 ? p.ink : p.soft, max: 500) }
    }
    private func drawTuneCard(_ p: Pen) {
        whole(p, "music"); let w = UIColor.white, k = CGFloat(0.034 * 2000 * (0.25 + Double(set.round) * 0.15)), r = CGRect(x: 0, y: 0, width: p.w, height: p.h)
        if let c = tunes.cover, !tunes.title.isEmpty {
            p.photo(r, k, c, shade: 0.9); p.text(tunes.title, 40, p.h - 214, 44, .semibold, w, max: 500); p.text(tunes.by, 40, p.h - 162, 34, .medium, UIColor(white: 1, alpha: 0.85), max: 500)
            for (i, s) in ["backward.fill", tunes.playing ? "pause.fill" : "play.fill", "forward.fill"].enumerated() { let q = CGRect(x: p.w / 2 - 225 + CGFloat(i) * 150, y: p.h - 128, width: 150, height: 104); p.symbol(s, q.midX, q.midY, i == 1 ? 62 : 44, w); p.hits.append(Hit(rect: q, repeats: false) { [weak self] in i == 1 ? self?.tunes.toggle() : self?.tunes.skip(i - 1) }) }
        } else { p.symbol("music.note", 92, 100, 84, p.accent, weight: .medium); p.text("Music", 44, p.h - 118, 50, .semibold); p.text("From your phone", 44, p.h - 58, 36, .medium, p.soft, max: 490) }
    }
    private func drawNextCard(_ p: Pen) {
        whole(p, "today"); p.text("Up next", 40, 48, 34, .semibold, p.accent)
        if let e = day.events.first { e.color.setFill(); p.rounded(CGRect(x: 40, y: 92, width: 9, height: 116), 4).fill(); p.text(e.title, 70, 120, 42, .semibold, max: 470); p.text(e.when, 70, 178, 34, .regular, p.soft, max: 470) } else { p.text("Nothing coming up", 40, p.h * 0.56, 42, .medium, max: 500) }
    }

    // MARK: what's on home
    /// an app or a site, drawn in your icon style
    func icon(_ p: Pen, _ id: String, _ r: CGRect, _ size: CGFloat, _ again: @escaping () -> Void) {
        let name: String
        if id.hasPrefix("site:"), let a = WebApp.all.first(where: { $0.name == String(id.dropFirst(5)) }) { name = a.name; p.site(r, a.name, a.url, a.a, a.b, again); p.hits.append(Hit(rect: r.insetBy(dx: -18, dy: -10), repeats: false) { [weak self] in self?.openWeb(a) }) }
        else { let q = Stage.apps.first { $0.0 == id }, k = Stage.look(id); name = k.0; p.app(r, k.1, q?.1 ?? 0xb9c3d3, q?.2 ?? 0x6a7789); p.hits.append(Hit(rect: r.insetBy(dx: -18, dy: -10), repeats: false) { [weak self] in self?.openApp(id) }) }
        if set.iconNames { p.text(name, r.midX, r.maxY + size * 0.95, size, .medium, align: 1, max: r.width + 46) }
    }
    func drawHome(_ p: Pen) {
        let M: CGFloat = 46, again: () -> Void = { [weak self] in self?.redraw("home") }, now = Date(), f = DateFormatter(), hr = Calendar.current.component(.hour, from: now); f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"
        p.text(hr < 5 ? "Good night" : hr < 12 ? "Good morning" : hr < 18 ? "Good afternoon" : "Good evening", M, 86, 62, .semibold, max: 560); p.text(f.string(from: now), p.w - M, 86, 50, .medium, p.soft, align: 2)
        let r = CGRect(x: M, y: 152, width: p.w - M * 2, height: 420), w = UIColor.white
        func words(_ small: String, _ big: String, _ go: String, _ a: @escaping () -> Void) {
            p.text(small, r.minX + 44, r.maxY - 138, 36, .medium, UIColor(white: 1, alpha: 0.9), max: 480); p.text(big, r.minX + 44, r.maxY - 76, 56, .bold, w, max: 510)
            let b = CGRect(x: r.maxX - 232, y: r.maxY - 124, width: 192, height: 84); UIColor(white: 1, alpha: 0.95).setFill(); p.rounded(b, 42).fill(); p.text(go, b.midX, b.midY, 40, .semibold, UIColor(white: 0.1, alpha: 1), align: 1, max: 160); p.hits.append(Hit(rect: r, repeats: false, action: a))
        }
        if !back.isEmpty { p.photo(r, 56, Art.image("Morning") ?? Art.image("Night lake"), shade: 0.8); words("From last time", back.count == 1 ? "1 window" : "\(back.count) windows", "Bring back") { [weak self] in guard let self else { return }; let w = self.back; self.back = []; self.use(w); self.show("home", false); self.emptyAt = nil; self.saveWindows(); self.tick(.unfold) } }
        else if mode == 1 {
            p.photo(r, 56, Art.image("Morning") ?? Art.image("Night lake"), shade: 0.8); if let e = day.events.first { words(e.when, e.title, "Open") { [weak self] in self?.openApp("today") } } else { words("Nothing due on your calendar", "Write something", "Notes") { [weak self] in self?.openApp("notes"); self?.show("keys", true) } }
        } else if mode == 2 {
            p.glowCard(r, 56, RGB(hex: 0x63c76a), RGB(hex: 0x123f52)); p.symbol("gamecontroller.fill", r.maxX - 180, r.minY + 140, 190, UIColor(white: 1, alpha: 0.2)); words("Xbox cloud, with a controller", "Fortnite", "Play") { [weak self] in if let a = WebApp.all.first { self?.openWeb(a) } }
        } else if browser.tabs.indices.contains(browser.at), browser.web.url != nil {
            p.photo(r, 56, browser.shots[ObjectIdentifier(browser.web)] ?? Art.image("Night lake"), shade: 0.9); words("Pick up where you left off", browser.name(browser.at), "Open") { [weak self] in guard let self else { return }; self.browser.home = false; self.browser.onChange?(); self.openApp("web") }
        } else if let s = tonight {
            p.photo(r, 56, guide.back(s).flatMap { Pics.all.get($0, 1000, again) } ?? Pics.all.get(s.big, 900, again) ?? Art.image("Theater"), shade: 0.9); words(guide.new.contains(s) ? "New today" : "A favorite", s.name, "Look") { [weak self] in self?.watchTab = 0; self?.watchOn = s; self?.openApp("watch") }
        } else { p.photo(r, 56, Art.image("Theater"), shade: 0.8); words("Shows and free films", "Find something", "Watch") { [weak self] in self?.openApp("watch") } }
        let n = Stage.modes[mode].apps, d: CGFloat = 112, cw = (p.w - M * 2) / 5; for (i, id) in n.enumerated() { icon(p, id, CGRect(x: M + (CGFloat(i) + 0.5) * cw - d / 2, y: 626, width: d, height: d), 32, again) }
        let a = CGRect(x: M + 4.5 * cw - d / 2, y: 626, width: d, height: d); p.app(a, "square.grid.2x2.fill", 0xaeb7c6, 0x5f6a7c); if set.iconNames { p.text("All apps", a.midX, a.maxY + 30, 32, .medium, align: 1) }; p.hits.append(Hit(rect: a.insetBy(dx: -18, dy: -10), repeats: false) { [weak self] in self?.homePage = 0; self?.openApp("apps") })
    }
    /// every app, the sites you added, and the ones you can add
    func drawApps(_ p: Pen) {
        let M: CGFloat = 46, again: () -> Void = { [weak self] in self?.redraw("apps") }
        p.choices(CGRect(x: p.w / 2 - 420, y: 40, width: 840, height: 78), ["Apps", "Yours", "Get more", "Widgets", "Icons"], homePage, size: 30) { [weak self] i in self?.homePage = i; self?.trimApps = false }
        switch homePage {
        case 0: let c = 6, cw = (p.w - M * 2) / CGFloat(c), d: CGFloat = set.iconBig ? 138 : 116, ch = (p.h - 160) / 3; for (i, q) in Stage.apps.enumerated() { icon(p, q.0, CGRect(x: M + (CGFloat(i % c) + 0.5) * cw - d / 2, y: 160 + CGFloat(i / c) * ch + 10, width: d, height: d), 32, again) }
        case 1: drawMine(p, CGRect(x: M, y: 146, width: p.w - M * 2, height: p.h - 186))
        case 2: drawStore(p)
        case 3: drawWidgetRoom(p)
        default: drawIconRoom(p)
        }
    }
    /// icons the way you like them
    private func drawIconRoom(_ p: Pen) {
        let L: CGFloat = 70; var y: CGFloat = 160; for (i, id) in ["web", "music", "notes", "weather", "photo", "play", "today"].enumerated() { let d: CGFloat = set.iconBig ? 138 : 116, q = Stage.apps.first { $0.0 == id }!; p.app(CGRect(x: L + CGFloat(i) * 196, y: y, width: d, height: d), Stage.look(id).1, q.1, q.2) }
        y = 340; func row(_ t: String, _ k: WritableKeyPath<Settings, Int>, _ o: [String]) { p.text(t, L, y + 42, 40, .medium); let w = (p.w - L - 400) / CGFloat(o.count); for (i, v) in o.enumerated() { p.button(CGRect(x: 400 + CGFloat(i) * w, y: y, width: w - 14, height: 84), v, on: set[keyPath: k] == i, size: 34) { [weak self] in self?.set[keyPath: k] = i; self?.redrawAll() } }; y += 108 }
        row("Style", \.iconStyle, ["Color", "Dark", "Clear", "Tinted"]); row("Shape", \.iconShape, ["Round", "Rounded square"])
        p.text("Tint", L, y + 42, 40, .medium); let cw = (p.w - L - 400) / CGFloat(Palette.colors.count); for (i, c) in Palette.colors.enumerated() { let x = 400 + (CGFloat(i) + 0.5) * cw; p.dot(x, y + 42, 33, c.ui()); if set.iconTint == i { p.ink.setStroke(); let o = UIBezierPath(ovalIn: CGRect(x: x - 42, y: y, width: 84, height: 84)); o.lineWidth = 5; o.stroke() }; p.hits.append(Hit(rect: CGRect(x: x - cw / 2, y: y - 6, width: cw, height: 96), repeats: false) { [weak self] in self?.set.iconTint = i; self?.set.iconStyle = 3; self?.redrawAll() }) }; y += 108
        p.button(CGRect(x: L, y: y + 6, width: 420, height: 84), set.iconBig ? "Large icons" : "Small icons", on: set.iconBig, size: 34) { [weak self] in self?.set.iconBig.toggle(); self?.redrawAll() }; p.button(CGRect(x: L + 440, y: y + 6, width: 420, height: 84), set.iconNames ? "Names on" : "Names off", on: set.iconNames, size: 34) { [weak self] in self?.set.iconNames.toggle(); self?.redrawAll() }
    }
}

extension Pen {
    /// the outline every icon shares
    func iconPath(_ r: CGRect) -> UIBezierPath { s.iconShape == 0 ? UIBezierPath(ovalIn: r) : rounded(r, r.width * 0.255) }
    /// the plate under an icon for the style you picked: color, dark, clear glass, or one tint for all of them
    func plate(_ r: CGRect, _ a: RGB, _ b: RGB) {
        let p = iconPath(r), t = Palette.at(s.iconTint); func fade(_ u: UIColor, _ v: UIColor) { guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [u.cgColor, v.cgColor] as CFArray, locations: [0, 1]) else { return }; c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: []) }
        c.saveGState(); p.addClip()
        switch s.iconStyle { case 1: fade(UIColor(white: 0.24, alpha: 1), UIColor(white: 0.09, alpha: 1)); case 2: fade(UIColor(white: 1, alpha: 0.34), UIColor(white: 1, alpha: 0.14)); case 3: fade(t.ui(0.5), t.ui(0.26)); default: fade(a.ui(), b.ui()) }
        // light catching the top edge
        fade(UIColor(white: 1, alpha: 0.2), UIColor(white: 1, alpha: 0)); c.restoreGState(); UIColor(white: 1, alpha: 0.3).setStroke(); let o = iconPath(r.insetBy(dx: 1, dy: 1)); o.lineWidth = 2; o.stroke()
    }
    func app(_ r: CGRect, _ symbol: String, _ a: UInt32, _ b: UInt32) {
        plate(r, RGB(hex: a), RGB(hex: b)); let col: UIColor = s.iconStyle == 1 ? RGB(hex: a).ui() : s.iconStyle == 3 ? Palette.at(s.iconTint).ui() : .white; self.symbol(symbol, r.midX, r.midY, r.width * 0.46, col, weight: .medium)
    }
}
