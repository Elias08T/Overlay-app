import UIKit
import simd

/// What goes inside each window.
extension Stage {
    static let planets: [(String, RGB, RGB, Float, Bool)] = [("Saturn", RGB(hex: 0xe8d3a2), RGB(hex: 0xb08d5a), 0, true), ("Earth", RGB(hex: 0x3f7a45), RGB(hex: 0x1d4f8f), 1, false), ("Moon", RGB(hex: 0xa9a7a2), RGB(hex: 0x5e5c59), 2, false), ("Mars", RGB(hex: 0xc8663a), RGB(hex: 0x6d2f1c), 2, false), ("Jupiter", RGB(hex: 0xe2c7a0), RGB(hex: 0xa4643e), 0, false), ("Neptune", RGB(hex: 0x3f6fe0), RGB(hex: 0x2648a8), 0, false)]

    func build() {
        // browser: the page, with its bar above
        let web = Panel("web", "Browser", 1.02, 0.605, px: 1400); web.home = V2(0, 0.04); web.dist = 1.52; web.corner = 0.03
        add(web) { [weak self] p in self?.drawWebStart(p) }
        web.onOpen = { [weak self] in guard let self else { return }; self.by["web"]!.isMedia = !self.browser.home; self.typingTo = self.browser.home ? "webbar" : "web"; self.show("webbar", true); self.browser.rest(false) }
        web.onClose = { [weak self] in self?.webMore = false; self?.browser.rest(true); self?.show("webbar", false); if self?.typingTo.hasPrefix("web") == true { self?.typingTo = "notes" } }
        web.onTap = { [weak self] u in guard let self, !self.browser.home else { return }; self.typingTo = "web"; self.browser.tap(u); self.redraw("keys"); self.redraw("webbar") }
        web.onScroll = { [weak self] d in guard let self, !self.browser.home else { return }; self.browser.scroll(V2(d.x, d.y), at: self.by["web"]!.scrollAt) }
        let sg = Panel("signin", "Sign in", 0.56, 0.3, px: 1120); sg.home = V2(0, 0.04); sg.dist = 1.05; sg.fixedShape = true; add(sg) { [weak self] p in self?.drawSignIn(p) }
        let ak = Panel("ask", "Question", 0.5, 0.27, px: 1000); ak.home = V2(0, 0.02); ak.dist = 1.02; ak.fixedShape = true; add(ak) { [weak self] p in
            guard let self, let a = self.asking else { return }; p.text(a.0, p.w / 2, 82, 44, .semibold, align: 1, max: p.w - 90)
            var line = "", y: CGFloat = 158; let f = p.font(32, .regular); for w in a.1.prefix(260).split(whereSeparator: { $0 == " " || $0 == "\n" }) { let t = line.isEmpty ? String(w) : line + " " + w; if p.width(t, f) > p.w - 110, !line.isEmpty { p.text(line, p.w / 2, y, 32, .regular, p.soft, align: 1, max: p.w - 90); y += 44; line = String(w); if y > p.h - 170 { line = ""; break } } else { line = t } }
            if !line.isEmpty { p.text(line, p.w / 2, y, 32, .regular, p.soft, align: 1, max: p.w - 90) }
            let w: CGFloat = 340, by = p.h - 124; if let no = a.3 { p.button(CGRect(x: p.w / 2 - w - 10, y: by, width: w, height: 94), no, size: 34) { [weak self] in self?.answer(false) }; p.button(CGRect(x: p.w / 2 + 10, y: by, width: w, height: 94), a.2, on: true, size: 34) { [weak self] in self?.answer(true) } } else { p.button(CGRect(x: p.w / 2 - w / 2, y: by, width: w, height: 94), a.2, on: true, size: 34) { [weak self] in self?.answer(true) } }
        }
        ak.onClose = { [weak self] in self?.answer(false) }
        let bar = Panel("webbar", "Address", 0.78, 0.07, px: 1220); bar.home = V2(0, 0.34); bar.dist = 1.25; bar.corner = 0.035; bar.fixedShape = true
        add(bar) { [weak self] p in self?.drawWebBar(p) }

        let cl = Panel("claude", "Claude", 1.02, 0.605, px: 1400); cl.home = V2(0, 0.05); cl.dist = 1.52; cl.corner = 0.03
        add(cl) { p in p.text("Opening Claude", p.w / 2, p.h / 2, 48, .light, align: 1) }
        cl.onOpen = { [weak self] in guard let self else { return }; if self.claude.web.url == nil { self.claude.go("https://claude.ai/new") }; self.typingTo = "claude"; self.show("claudebar", true) }
        cl.onClose = { [weak self] in self?.show("claudebar", false); if self?.typingTo == "claude" { self?.typingTo = "notes" } }
        cl.onTap = { [weak self] u in self?.typingTo = "claude"; self?.claude.tap(u); self?.redraw("keys") }
        cl.onScroll = { [weak self] d in if let self { self.claude.scroll(d, at: self.by["claude"]!.scrollAt) } }
        let cb = Panel("claudebar", "Claude bar", 0.72, 0.075, px: 1120); cb.home = V2(0.02, 0.35); cb.dist = 1.25; cb.corner = 0.037; cb.fixedShape = true
        add(cb) { [weak self] p in
            guard let self else { return }; let b = p.h - 24
            p.button(CGRect(x: 16, y: 12, width: b, height: b), "", size: 34, symbol: "arrow.clockwise") { [weak self] in self?.claude.web.reload() }
            p.button(CGRect(x: 28 + b, y: 12, width: 420, height: b), "Show Claude my view", size: 34) { [weak self] in self?.showClaude() }
            p.button(CGRect(x: 460 + b, y: 12, width: 230, height: b), "New chat", size: 34) { [weak self] in self?.claude.go("https://claude.ai/new") }
            p.button(CGRect(x: 702 + b, y: 12, width: 160, height: b), "Send", size: 34) { [weak self] in self?.claude.enter() }
            p.button(CGRect(x: p.w - 16 - b, y: 12, width: b, height: b), "", on: self.by["keys"]?.open == true, size: 34, symbol: "keyboard") { [weak self] in self?.show("keys") }
        }
        let zoom = Panel("zoom", "Zoom", 0.5, 0.36); zoom.dist = 1.0; zoom.home = V2(0, 0.02); zoom.zoom = 2.5; add(zoom)
        zoom.onTap = { [weak zoom] _ in guard let z = zoom else { return }; z.zoom = z.zoom < 2.9 ? 3.5 : z.zoom < 4.5 ? 5 : 2 }
        zoom.onScroll = { [weak zoom] d in guard let z = zoom else { return }; z.zoom = clamp(z.zoom * expf(d.y * 1.4), 1.2, 8) }
        let model = Panel("model", "3D print", 0.4, 0.24, px: 900); model.dist = 0.9; model.home = V2(0, -0.08); model.fixedShape = true
        add(model) { p in p.text("No 3D file yet", p.w / 2, p.h * 0.42, 50, .medium, align: 1); p.text("Add an STL from the start screen.", p.w / 2, p.h * 0.6, 34, .regular, p.soft, align: 1) }
        model.onOpen = { [weak self] in self?.show("modelbar", true) }; model.onClose = { [weak self] in self?.show("modelbar", false) }
        let mb = Panel("modelbar", "3D print bar", 0.62, 0.17, px: 1240); mb.dist = 0.9; mb.home = V2(0, 0.28); mb.fixedShape = true
        add(mb) { [weak self] p in
            guard let self, let m = self.by["model"] else { return }
            let s = self.solid?.size ?? V3(0, 0, 0), mm = s * 1000
            p.text(self.solid?.name ?? "No file", 50, 62, 40, .semibold, max: 560)
            p.text(String(format: "%.0f × %.0f × %.0f mm, shown at %.0f%%", mm.x, mm.z, mm.y, m.scale * 100), 50, 118, 32, .regular, p.soft, max: 760)
            p.button(CGRect(x: p.w - 250, y: 36, width: 200, height: 84), "Next file", size: 32) { [weak self] in guard let self, !self.solids.isEmpty else { return }; self.solidAt = (self.solidAt + 1) % self.solids.count; self.openSolid(show: false) }
            p.button(CGRect(x: 50, y: 206, width: 230, height: 92), "Real size", on: abs(m.scale - 1) < 0.001, size: 34) { [weak self] in m.scale = 1; self?.redraw("modelbar") }
            p.button(CGRect(x: 296, y: 206, width: 230, height: 92), "On the floor", size: 34) { [weak self] in self?.standOnFloor() }
            p.text("Layers", 566, 252, 34, .regular, p.soft)
            p.button(CGRect(x: 696, y: 206, width: 110, height: 92), "", size: 32, symbol: "minus", repeats: true) { [weak self] in guard let self else { return }; self.slice = max(0.02, self.slice - 0.03) }
            p.slider(834, 252, 220, CGFloat(self.slice))
            p.button(CGRect(x: 1082, y: 206, width: 110, height: 92), "", size: 32, symbol: "plus", repeats: true) { [weak self] in guard let self else { return }; self.slice = min(1, self.slice + 0.03) }
        }
        let places = Panel("places", "Places", 0.62, 0.53, px: 1240); places.home = V2(0, 0.06); places.fixedShape = true
        add(places) { [weak self] p in
            guard let self else { return }
            p.text(self.going == nil ? "Go somewhere" : "On the way. The first trip takes a moment.", 56, 78, 46, .light, max: p.w - 440)
            if self.around { p.button(CGRect(x: p.w - 380, y: 36, width: 330, height: 84), "Back to my room", on: true, size: 32) { [weak self] in self?.setAround(false) } }
            for (i, q) in Stage.places.enumerated() {
                let w = (p.w - 112 - 40) / 3, r = CGRect(x: 56 + CGFloat(i % 3) * (w + 20), y: 146 + CGFloat(i / 3) * 270, width: w, height: 250)
                p.button(r, "", on: self.going == i, radius: 40) { [weak self] in self?.goTo(i) }
                p.symbol(q.1, r.midX, r.midY - 34, 74, i == 2 ? UIColor(red: 0.85, green: 0.45, blue: 0.3, alpha: 1) : p.ink); p.text(q.0, r.midX, r.maxY - 52, 33, .regular, align: 1, max: w - 30)
            }
            p.text("Photos: P. Horálek/ESO, T. Matsopoulos/ESO (CC BY 4.0), NASA/JPL-Caltech/MSSS/ASU. Planets: Solar System Scope (CC BY 4.0)", 56, p.h - 68, 23, .regular, p.soft, max: p.w - 112)
        }
        let setup = Panel("setup", "Setup", 0.6, 0.43, px: 1200); setup.home = V2(0, 0.05); setup.dist = 1.15; setup.fixedShape = true; add(setup) { [weak self] p in self?.drawSetup(p) }
        let ctr = Panel("center", "Controls", 0.3, 0.4728, px: 840); ctr.fixedShape = true; ctr.corner = 0.048; add(ctr) { [weak self] p in self?.drawCenter(p) }
        let cap = Panel("caption", "Captions", 0.62, 0.11, px: 1240); cap.home = V2(0, -0.3); cap.dist = 1.2; cap.corner = 0.03; cap.fixedShape = true; add(cap) { [weak self] p in self?.drawCaption(p) }
        let board = Panel("board", "Write", 0.95, 0.56, px: 1330); board.home = V2(0, 0.06); board.dist = 0.95; board.corner = 0.02; board.fixedShape = true; add(board) { [weak self] p in self?.drawBoard(p) }
        board.onOpen = { [weak self] in self?.show("boardbar", true) }; board.onClose = { [weak self] in self?.show("boardbar", false) }
        let bbar = Panel("boardbar", "Ink", 0.94, 0.075, px: 1410); bbar.home = V2(0, -0.37); bbar.dist = 0.9; bbar.corner = 0.037; bbar.fixedShape = true; add(bbar) { [weak self] p in self?.drawBoardBar(p) }
        let portal = Panel("portal", "Portal", 0.9, 0.6); portal.home = V2(0, 0.06); portal.dist = 1.5; portal.corner = 0.03; add(portal); portal.onTap = { [weak self] _ in self?.nextPlanet() }
        let today = Panel("today", "Today", 0.42, 0.42, px: 900); today.home = V2(-0.3, 0.06); today.onOpen = { [weak self] in self?.day.read() }; add(today) { [weak self] p in self?.drawToday(p) }
        let bn = Panel("banner", "Banner", 0.5, 0.082, px: 1250); bn.home = V2(0, 0.3); bn.dist = 0.95; bn.corner = 0.041; bn.fixedShape = true
        add(bn) { [weak self] p in
            guard let q = self?.say else { return }
            p.symbol(q.0, 92, p.h / 2, 52, p.accent); p.text(q.1, 170, q.2.isEmpty ? p.h / 2 : p.h * 0.34, 42, .semibold, max: p.w - 230); p.text(q.2, 170, p.h * 0.69, 33, .regular, p.soft, max: p.w - 230)
        }
        let lap = Panel("laptop", "Laptop", 0.98, 0.56, px: 1200); lap.home = V2(0, 0.05); lap.dist = 1.3; lap.corner = 0.016
        add(lap) { [weak self] p in self?.drawLaptop(p) }
        lap.isMedia = true
        lap.onOpen = { [weak self] in self?.laptop.listen(); self?.typingTo = "laptop" }
        lap.onClose = { [weak self] in if self?.typingTo == "laptop" { self?.typingTo = "notes" } }
        var held = false
        lap.onPointer = { [weak self] u, down in
            guard let self, self.laptop.connected, let l = self.by["laptop"] else { return }
            // undo the fit and zoom, so the spot matches the laptop's own screen
            var t = u - V2(0.5, 0.5); let sa = l.w / l.h, ca = self.laptop.aspect; if ca > sa { t.y *= ca / sa } else { t.x *= sa / ca }
            let z = l.zoom; if z > 1.01, !down { l.pan += (V2(0.5, 0.5) + (u - V2(0.5, 0.5)) * 1.3 - l.pan) * 0.06 }
            let pan = simd_clamp(l.pan, V2(repeating: 0.5 / z), V2(repeating: 1 - 0.5 / z)), q = t / z + pan
            guard q.x >= 0, q.x <= 1, q.y >= 0, q.y <= 1 else { return }
            self.typingTo = "laptop"
            self.laptop.point(q, now: CACurrentMediaTime(), force: down != held)
            if down != held { held = down; self.laptop.press(down) }
        }
        let film = Panel("film", "Video", 0.98, 0.55, px: 1000); film.home = V2(0, 0.06); film.dist = 1.52; film.corner = 0.016; film.isMedia = true
        add(film) { [weak self] p in p.text(self?.playerOut == nil ? "No video yet" : "Loading", p.w / 2, p.h * 0.45, 46, .medium, align: 1); p.text("Add one from the start screen.", p.w / 2, p.h * 0.55, 30, .regular, p.soft, align: 1) }
        film.fixedShape = true; film.onOpen = { [weak self] in self?.player.play(); self?.show("filmbar", true) }; film.onClose = { [weak self] in self?.keepPlace(); self?.player.pause(); self?.show("filmbar", false) }
        film.onTap = { [weak self] _ in guard let q = self?.player else { return }; q.rate > 0 ? q.pause() : q.play() }

        let fb = Panel("filmbar", "Video bar", 0.9, 0.075, px: 1400); fb.corner = 0.037; fb.fixedShape = true; add(fb) { [weak self] p in self?.drawFilmBar(p) }
        let play = Panel("play", "Play", 0.68, 0.45, px: 1240); play.home = V2(0, 0.06); play.fixedShape = true; add(play) { [weak self] p in self?.drawPlay(p) }
        let score = Panel("score", "Score", 0.5, 0.25, px: 900); score.fixedShape = true; score.corner = 0.05; score.onClose = { [weak self] in self?.stopGame() }; add(score) { [weak self] p in self?.drawScore(p) }
        let lens = Panel("lens", "Lenses", 1.0, 0.86, px: 1300); lens.home = V2(0, 0); lens.dist = 1.0; lens.corner = 0.02; lens.fixedShape = true; add(lens) { [weak self] p in self?.drawLens(p) }

        let notes = Panel("notes", "Notes", 0.5, 0.38, px: 1000); notes.home = V2(0, 0.06); notes.onOpen = { [weak self] in self?.typingTo = "notes" }
        add(notes) { [weak self] p in self?.drawNotes(p) }; notes.onTap = { [weak self] _ in self?.typingTo = "notes"; self?.redraw("keys") }
        let photo = Panel("photo", "Photos", 0.56, 0.44, px: 1100); photo.home = V2(0, 0.06); add(photo) { [weak self] p in self?.drawPhotos(p) }
        let clock = Panel("clock", "Clock", 0.36, 0.27, px: 800); clock.home = V2(0.26, 0.08); add(clock) { [weak self] p in self?.drawClock(p) }
        let planet = Panel("planet", "Planet", 0.34, 0.34); planet.isPlanet = true; planet.fixedShape = true; planet.home = V2(-0.22, 0.03); planet.dist = 1.0; add(planet); planet.onTap = { [weak self] _ in self?.nextPlanet() }
        let keys = Panel("keys", "Keyboard", 0.76, 0.345, px: 1500); keys.home = V2(0, -0.26); keys.dist = 0.95; keys.corner = 0.03; keys.fastPress = true
        // opens right under what you're typing into
        keys.onOpen = { [weak self] in
            guard let self, let k = self.by["keys"], let t = self.by[self.typingTo == "webbar" ? "web" : self.typingTo], t.open, t.wall == nil, simd_length(t.pos - self.head.position) < 2.5 else { return }
            let a = angles(simd_normalize(t.pos - self.head.position)), d = simd_length(t.pos - self.head.position), low = atan2f(t.h * self.sizeOf(t) / max(0.01, t.pop) / 2, d)
            k.pos = self.head.position + direction(a.yaw, clamp(a.pitch - low - 0.24, -0.75, 0.2)) * k.dist; k.shownPos = k.pos; k.facing = self.head.position
        }
        add(keys) { [weak self] p in self?.drawKeys(p) }
        let fit = Panel("fit", "Settings", 0.6, 0.61, px: 1200); fit.home = V2(0, 0.05); fit.fixedShape = true; fit.onOpen = { [weak self] in self?.page = -1; self?.deep = false }; add(fit) { [weak self] p in self?.drawSettings(p) }
        let guide = Panel("guide", "Your hands", 0.54, 0.44, px: 1080); guide.home = V2(0, 0.08); guide.fixedShape = true; add(guide) { [weak self] p in self?.drawGuide(p) }
        let dock = Panel("dock", "Dock", 1.0, 0.1, px: 1800); dock.isDock = true; dock.corner = 0.05; dock.fixedShape = true; add(dock) { [weak self] p in self?.drawDock(p) }
        dock.repaint(set); buildHome(); buildWeather(); buildMusic(); buildWatch(); buildWidgets(); buildLights(); buildDesk(); dressSky()
        for (c, p) in [("webbar", "web"), ("claudebar", "claude"), ("modelbar", "model"), ("filmbar", "film"), ("boardbar", "board")] { by[c]!.parent = by[p] }
    }

    private func drawDock(_ p: Pen) {
        let items = Stage.actions.prefix(12), s = p.w / CGFloat(items.count)
        for (i, a) in items.enumerated() {
            let x = (CGFloat(i) + 0.5) * s, on = by[a.0]?.open == true
            p.symbol(a.2, x, p.h * 0.37, 50, on ? p.accent : p.ink)
            p.text(a.1, x, p.h * 0.76, 28 * CGFloat(0.8 + set.textSize / 60), .regular, p.soft, align: 1, max: s - 6)
            if on { p.dot(x, p.h - 13, 4.5, p.accent) }
            p.hits.append(Hit(rect: CGRect(x: CGFloat(i) * s, y: 0, width: s, height: p.h), repeats: false) { [weak self] in self?.show(a.0) })
        }
    }
    /// what you see before a page: the tabs you have open, as pictures, and the sites you like
    private func drawWebStart(_ p: Pen) {
        if !browser.home {
            p.text(browser.address, p.w / 2, p.h / 2 - 20, 44, .medium, p.soft, align: 1, max: p.w - 200); let v = CGFloat(browser.coming ?? 0.1), w: CGFloat = 300
            p.ink.withAlphaComponent(0.18).setFill(); p.rounded(CGRect(x: p.w / 2 - w / 2, y: p.h / 2 + 40, width: w, height: 6), 3).fill(); p.ink.setFill(); p.rounded(CGRect(x: p.w / 2 - w / 2, y: p.h / 2 + 40, width: max(8, w * v), height: 6), 3).fill(); return
        }
        let M: CGFloat = 76, again: () -> Void = { [weak self] in self?.redraw("web") }, open = browser.tabs.indices.filter { browser.tabs[$0].url != nil }; var y: CGFloat = 56
        if !open.isEmpty {
            p.text("Open tabs", M, y + 14, 34, .semibold); let g: CGFloat = 24, w = (p.w - M * 2 - g * 4) / 5, h = w * 0.62
            for (n, i) in open.enumerated() {
                let r = CGRect(x: M + CGFloat(n) * (w + g), y: y + 54, width: w, height: h)
                if let s = browser.shots[ObjectIdentifier(browser.tabs[i])] { p.photo(r, 24, s, shade: 0) } else { p.card(r, 24) }
                p.text(browser.name(i), r.minX + 6, r.maxY + 28, 24, .medium, max: w - 12)
                p.hits.append(Hit(rect: CGRect(x: r.minX, y: r.minY, width: w, height: h + 44), repeats: false) { [weak self] in guard let self, self.browser.tabs.indices.contains(i) else { return }; self.browser.turn(to: i); self.browser.home = false; self.typingTo = "web"; self.browser.onChange?() })
                let c = CGRect(x: r.maxX - 54, y: r.minY + 10, width: 44, height: 44); UIColor(white: 0.08, alpha: 0.72).setFill(); UIBezierPath(ovalIn: c).fill(); p.symbol("xmark", c.midX, c.midY, 18, .white, weight: .semibold); p.hits.append(Hit(rect: c, repeats: false) { [weak self] in self?.browser.close(i) })
            }
            y += h + 142
        } else if !browser.lastTime.isEmpty {
            p.text("Last time", M, y + 14, 34, .semibold); let g: CGFloat = 24, w = (p.w - M * 2 - g * 3) / 4
            for (n, q) in browser.lastTime.prefix(4).enumerated() { let r = CGRect(x: M + CGFloat(n) * (w + g), y: y + 50, width: w, height: 92); p.card(r, 28); p.text(q[0], r.midX, r.midY, 26, .medium, align: 1, max: w - 40); p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.browser.open(q[1]); self?.typingTo = "web" }) }
            y += 190
        } else { y = 104 }
        p.text("Favorites", M, y + 14, 34, .semibold)
        do { let r = CGRect(x: p.w - M - 230, y: y - 18, width: 230, height: 64); p.text("Clear browser", r.maxX, r.midY, 27, .regular, p.soft, align: 2); p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.ask("Clear the browser?", "This closes every tab, forgets where you've been and signs you out of every site, Claude too.", "Clear", "Keep it") { if $0 { self?.browser.forget() } } }) }
        let all = myApps.map { ($0.name, $0.url, $0.a, $0.b) } + Browser.start.enumerated().map { let k = Stage.apps[[0, 6, 4, 8, 3, 9, 13, 1, 12, 10][$0.offset % 10]]; return ($0.element.0, $0.element.2, k.1, k.2) }
        let n = 8, cw = (p.w - M * 2 + 20) / CGFloat(n), d: CGFloat = 104, rows = open.isEmpty && browser.lastTime.isEmpty ? 3 : 2
        for (i, q) in all.prefix(n * rows).enumerated() {
            let x = M - 10 + (CGFloat(i % n) + 0.5) * cw, r = CGRect(x: x - d / 2, y: y + 58 + CGFloat(i / n) * 178, width: d, height: d)
            p.site(r, q.0, q.1, q.2, q.3, again); p.text(q.0, x, r.maxY + 28, 25, .regular, align: 1, max: cw - 12)
            p.hits.append(Hit(rect: CGRect(x: x - cw / 2 + 6, y: r.minY - 8, width: cw - 12, height: 160), repeats: false) { [weak self] in self?.browser.open(q.1); self?.typingTo = "web" })
        }
    }
    private func drawToday(_ p: Pen) {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEEMMMMd"); p.text(f.string(from: Date()), 56, 74, 46, .medium, max: p.w - 260)
        let b = UIDevice.current.batteryLevel; if b >= 0 { p.text("\(Int((b * 100).rounded()))%", p.w - 56, 74, 34, .regular, p.soft, align: 2) }
        let size = 34 * CGFloat(set.textSize / 10), row = size * 2.9, n = max(1, Int((p.h - 150) / row))
        if !day.allowed { p.text("Calendar is off for Overlay.", 56, 170, 34, .regular, p.soft, max: p.w - 112); p.text("Turn it on in the iPhone's Settings.", 56, 220, 34, .regular, p.soft, max: p.w - 112); return }
        if day.events.isEmpty { p.text("Nothing else in the next week", 56, 180, 36, .regular, p.soft, max: p.w - 112) }
        for (i, e) in day.events.prefix(n).enumerated() { let y = 150 + row * CGFloat(i); e.color.setFill(); p.rounded(CGRect(x: 56, y: y + 6, width: 7, height: row - 26), 4).fill(); p.text(e.title, 84, y + row * 0.27, size, .medium, max: p.w - 140); p.text(e.when, 84, y + row * 0.62, size * 0.82, .regular, p.soft, max: p.w - 140) }
    }
    /// back, the address, your tabs. Everything else waits behind the three dots
    private func drawWebBar(_ p: Pen) {
        let b = p.h - 20, go = !browser.home, typing = typingTo == "webbar"; var x: CGFloat = 10, right = p.w - 10
        func plain(_ r: CGRect, _ s: String, on: Bool = false, dim: Bool = false, _ a: @escaping () -> Void) {
            if on { UIColor(white: 1, alpha: 0.94).setFill(); p.rounded(r, b / 2).fill() }
            p.symbol(s, r.midX, r.midY, 31, on ? UIColor(white: 0.1, alpha: 1) : dim ? p.soft.withAlphaComponent(0.35) : p.ink, weight: .medium); p.hits.append(Hit(rect: r, repeats: false, action: a))
        }
        func left(_ s: String, dim: Bool = false, _ a: @escaping () -> Void) { plain(CGRect(x: x, y: 10, width: b, height: b), s, dim: dim, a); x += b + 2 }
        func end(_ s: String, on: Bool = false, _ a: @escaping () -> Void) { right -= b; plain(CGRect(x: right, y: 10, width: b, height: b), s, on: on, a); right -= 4 }
        left("chevron.left", dim: !go) { [weak self] in self?.browser.back() }
        if browser.canForward { left("chevron.right") { [weak self] in self?.browser.forward() } }
        end("ellipsis", on: webMore) { [weak self] in self?.webMore.toggle() }
        end("square.on.square", on: !go) { [weak self] in guard let self else { return }; if self.browser.home, self.browser.web.url != nil { self.browser.home = false; self.typingTo = "web" } else { self.browser.home = true; self.typingTo = "webbar" }; self.browser.onChange?() }
        if webMore {
            let site = thisSite
            end("keyboard", on: by["keys"]?.open == true) { [weak self] in self?.show("keys") }
            end("textformat.size") { [weak self] in guard let self, !self.browser.home else { return }; self.banner("textformat.size", "Page size \(self.browser.bigger())%", "Overlay remembers it for this site.") }
            end("popcorn", on: cinemaOn) { [weak self] in self?.cinema() }
            end("person.crop.circle") { [weak self] in guard let self, !self.browser.home else { return }; self.askToSignIn(self.browser) }
            end(site.map { myApps.contains($0) } ?? false ? "star.fill" : "star") { [weak self] in if let a = self?.thisSite { self?.toggleApp(a) } }
        }
        let r = CGRect(x: x + 6, y: 10, width: right - x - 8, height: b), t = typing && !typed.isEmpty ? typed : go && !typing ? browser.address : "Search or type anything", tc = typing ? UIColor(white: 0.1, alpha: 1) : go ? p.ink : p.soft
        if typing { UIColor(white: 1, alpha: 0.94).setFill(); p.rounded(r, b / 2).fill() } else { p.card(r, b / 2, 1.2) }
        p.hits.append(Hit(rect: CGRect(x: r.minX, y: r.minY, width: r.width - (go ? b : 0), height: b), repeats: false) { [weak self] in self?.typingTo = "webbar"; self?.typed = ""; self?.show("keys", true); self?.redraw("keys") })
        p.text(t, r.midX, r.midY, 30, .medium, tc, align: 1, max: r.width - b * 2)
        if go, !typing { let tw = min(r.width - b * 2, p.width(t, p.font(30, .medium))); p.symbol(browser.web.url?.scheme == "https" ? "lock.fill" : "exclamationmark.triangle", r.midX - tw / 2 - 24, r.midY, 20, p.soft)
            plain(CGRect(x: r.maxX - b, y: 10, width: b, height: b), browser.coming != nil ? "xmark" : "arrow.clockwise") { [weak self] in guard let w = self?.browser.web else { return }; w.isLoading ? w.stopLoading() : { _ = w.reload() }() }
            if let v = browser.coming { p.c.saveGState(); p.rounded(r, b / 2).addClip(); p.accent.setFill(); UIBezierPath(rect: CGRect(x: r.minX, y: r.maxY - 5, width: r.width * CGFloat(v), height: 5)).fill(); p.c.restoreGState() } }
    }
    private func drawLaptop(_ p: Pen) {
        p.c.setFillColor(UIColor(red: 0.07, green: 0.08, blue: 0.1, alpha: 1).cgColor); p.c.fill(CGRect(x: 0, y: 0, width: p.w, height: p.h))
        let a = Laptop.address
        p.text("Connect your laptop", p.w / 2, p.h * 0.2, 54, .light, .white, align: 1)
        p.text(a.isEmpty ? "Join your Wi-Fi first" : a, p.w / 2, p.h * 0.42, 74, .medium, Palette.at(set.accentColor).ui(), align: 1)
        p.text("Code  " + laptop.pin, p.w / 2, p.h * 0.56, 54, .regular, .white, align: 1)
        p.text("Open Overlay Laptop on the laptop and type these in.", p.w / 2, p.h * 0.74, 32, .regular, UIColor(white: 1, alpha: 0.7), align: 1)
        p.text("Only use this on your own Wi-Fi.", p.w / 2, p.h * 0.82, 28, .regular, UIColor(white: 1, alpha: 0.5), align: 1)
    }
    private func drawNotes(_ p: Pen) {
        p.text("Notes", 56, 66, 30, .medium, p.soft)
        let size = 36 * CGFloat(set.textSize / 10), f = p.font(size), lh = f.lineHeight * 1.2; var lines: [String] = []
        for para in note.components(separatedBy: "\n") {
            var l = ""
            for w in para.split(separator: " ", omittingEmptySubsequences: false).map(String.init) { let t = l.isEmpty ? w : l + " " + w; if p.width(t, f) > p.w - 112, !l.isEmpty { lines.append(l); l = w } else { l = t } }
            lines.append(l)
        }
        let room = max(1, Int((p.h - 130) / lh)), v = lines.suffix(room)
        if note.isEmpty { p.text("Type or talk", 56, 120 + lh / 2, size, .regular, p.soft) }
        for (i, l) in v.enumerated() { p.text(l, 56, 120 + lh * (CGFloat(i) + 0.5), size) }
        if let l = v.last { p.accent.setFill(); UIBezierPath(rect: CGRect(x: 59 + p.width(l, f), y: 120 + lh * CGFloat(v.count - 1) + lh * 0.14, width: 4, height: lh * 0.72)).fill() }
        p.button(CGRect(x: p.w - 190, y: 34, width: 140, height: 64), "Clear", size: 28) { [weak self] in self?.note = ""; UserDefaults.standard.set("", forKey: "note") }
    }
    private func drawPhotos(_ p: Pen) {
        guard let t = photoThumb else { p.text("No photos yet", p.w / 2, p.h * 0.45, 48, .regular, align: 1); p.text("Add some from the start screen.", p.w / 2, p.h * 0.54, 32, .regular, p.soft, align: 1); return }
        let r = CGRect(x: 30, y: 30, width: p.w - 60, height: p.h - 178), k = max(r.width / t.size.width, r.height / t.size.height), s = CGSize(width: t.size.width * k, height: t.size.height * k)
        p.c.saveGState(); UIBezierPath(roundedRect: r, cornerRadius: 28).addClip(); t.draw(in: CGRect(x: r.midX - s.width / 2, y: r.midY - s.height / 2, width: s.width, height: s.height)); p.c.restoreGState()
        let y = p.h - 118
        p.button(CGRect(x: 30, y: y, width: 90, height: 88), "", size: 36, symbol: "chevron.left") { [weak self] in self?.step(-1) }
        p.button(CGRect(x: 136, y: y, width: 90, height: 88), "", size: 36, symbol: "chevron.right") { [weak self] in self?.step(1) }
        p.button(CGRect(x: p.w / 2 - 195, y: y, width: 390, height: 88), around ? "Back to my room" : "Put it around me", on: around, size: 35) { [weak self] in guard let self else { return }; self.setAround(!self.around) }
        p.button(CGRect(x: p.w - 200, y: y, width: 170, height: 88), "Remove", size: 32) { [weak self] in self?.removePhoto() }
    }
    private func drawClock(_ p: Pen) {
        let z = min(p.w / 800, p.h / 600), d = Date(), f = DateFormatter(); f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"
        p.text(f.string(from: d), p.w / 2, p.h * 0.33, 205 * z, .ultraLight, align: 1)
        f.setLocalizedDateFormatFromTemplate("EEEEMMMMd"); p.text(f.string(from: d), p.w / 2, p.h * 0.57, 38 * z, .regular, p.soft, align: 1)
        let left = Int(ceil(max(0, timerEnds.map { $0 - CACurrentMediaTime() } ?? timerLength))), t = String(format: "%d:%02d", left / 60, left % 60), y = p.h * 0.72
        p.button(CGRect(x: p.w / 2 - 340 * z, y: y, width: 130 * z, height: 100 * z), "", size: 36 * z, symbol: "minus") { [weak self] in guard let self else { return }; self.timerLength = max(60, self.timerLength - 60) }
        p.button(CGRect(x: p.w / 2 - 190 * z, y: y, width: 380 * z, height: 100 * z), (timerEnds != nil ? "Stop  " : "Timer  ") + t, on: timerEnds != nil, size: 38 * z) { [weak self] in guard let self else { return }; self.timerEnds = self.timerEnds == nil ? CACurrentMediaTime() + self.timerLength : nil }
        p.button(CGRect(x: p.w / 2 + 210 * z, y: y, width: 130 * z, height: 100 * z), "", size: 36 * z, symbol: "plus") { [weak self] in guard let self else { return }; self.timerLength = min(7200, self.timerLength + 60) }
    }
    private func drawKeys(_ p: Pen) {
        let g: CGFloat = 14, top: CGFloat = 112, kh = (p.h - top - 30 - 3 * g) / 4, kw = (p.w - 60 - 9 * g) / 10, rows = symbols ? ["1234567890", "-/:;()$&@\"", ".,?!'+=#"] : ["qwertyuiop", "asdfghjkl", "zxcvbnm"], fs = min(54, kh * 0.46)
        for (i, r) in rows.enumerated() {
            let n = CGFloat(r.count), x0 = (p.w - (n * kw + (n - 1) * g)) / 2
            for (j, c) in r.enumerated() { let t = caps && !symbols ? String(c).uppercased() : String(c); p.button(CGRect(x: x0 + CGFloat(j) * (kw + g), y: top + CGFloat(i) * (kh + g), width: kw, height: kh), t, size: fs, radius: 24) { [weak self] in self?.type(t) } }
        }
        let y3 = top + 2 * (kh + g), y4 = top + 3 * (kh + g), s = fs * 0.72
        if !symbols { p.button(CGRect(x: 30, y: y3, width: kw * 1.25, height: kh), "", on: caps, size: s, symbol: "shift", radius: 24) { [weak self] in self?.caps.toggle() } }
        p.button(CGRect(x: p.w - 30 - kw * 1.25, y: y3, width: kw * 1.25, height: kh), "", size: s, symbol: "delete.left", repeats: true, radius: 24) { [weak self] in self?.erase() }
        p.button(CGRect(x: 30, y: y4, width: kw * 1.4, height: kh), symbols ? "abc" : "123", size: s, radius: 24) { [weak self] in self?.symbols.toggle() }
        p.button(CGRect(x: 30 + kw * 1.4 + g, y: y4, width: kw, height: kh), "", on: voice.on, size: s, symbol: "mic", radius: 24) { [weak self] in self?.voice.toggle() }
        let to = ["notes": "Notes", "web": "Page", "claude": "Claude", "webbar": "Address", "watch": "Search", "laptop": "Laptop"][typingTo] ?? "Notes"
        p.button(CGRect(x: 30 + kw * 2.4 + g * 2, y: y4, width: kw * 1.6, height: kh), to, size: s * 0.8, radius: 24) { [weak self] in guard let self else { return }; let all = ["notes", "web", "webbar", "claude", "laptop", "watch"].filter { $0 == "notes" || self.by[$0]?.open == true }; self.typingTo = all[((all.firstIndex(of: self.typingTo) ?? 0) + 1) % all.count]; self.redraw("webbar") }
        p.button(CGRect(x: 30 + kw * 4 + g * 3, y: y4, width: p.w - 60 - kw * 7 - g * 5, height: kh), "space", size: s, radius: 24) { [weak self] in self?.type(" ") }
        p.button(CGRect(x: p.w - 30 - kw * 3 - g, y: y4, width: kw * 1.7, height: kh), "return", size: s, radius: 24) { [weak self] in self?.enterKey() }
        p.button(CGRect(x: p.w - 30 - kw * 1.3, y: y4, width: kw * 1.3, height: kh), "", size: s, symbol: "keyboard.chevron.compact.down", radius: 24) { [weak self] in self?.show("keys", false) }
        drawWords(p, top - 36)
    }
    private func drawGuide(_ p: Pen) {
        p.text("Your hands", 60, 88, 52, .light)
        for (i, l) in [("Reach toward something", "the dot sits at your fingertips"), ("Pinch", "press what's lit up"), ("Drag a page", "scroll it. Hold still first to move it"), ("Pinch and drag a window", "move it from anywhere"), ("Pull any edge or corner", "stretch it that way"), ("Look just under a window", "close it, or put it on the wall"), ("Look at your palm, pinch", "go home"), ("Turn that hand over, pinch", "open your controls"), ("On the keyboard", "tap with one finger")].enumerated() { let y = 156 + CGFloat(i) * 62; p.text(l.0, 60, y, 36, .medium); p.text(l.1, p.w - 60, y, 32, .regular, p.soft, align: 2) }
        p.button(CGRect(x: p.w / 2 - 150, y: p.h - 138, width: 300, height: 90), "Got it", on: true) { [weak self] in UserDefaults.standard.set(true, forKey: "seenGuide"); self?.show("guide", false) }
    }

    // MARK: settings
    static let gearPages: [(String, String, UInt32)] = [("Themes", "paintpalette.fill", 0xff9fc4), ("Glass", "square.on.square", 0x9fd0ff), ("Picture", "camera.aperture", 0xffd28a), ("Room", "sofa.fill", 0x9fe6c0), ("Comfort", "eyeglasses", 0xc4b0ff), ("Hands", "hand.raised.fill", 0xffb59a), ("More", "ellipsis", 0xc7d2e2)]
    /// The gears turn, and the buttons swing out of them. Pick one and you get just that, with the rarer things behind Fine tuning
    private func drawGears(_ p: Pen) {
        let t = CGFloat(CACurrentMediaTime() - by["fit"]!.openedAt), c = CGPoint(x: p.w / 2, y: p.h * 0.475), n = Stage.gearPages.count
        for (i, q) in Stage.gearPages.enumerated() {
            let z = max(0, min(1, (t - 0.38 - CGFloat(i) * 0.045) / 0.42)), e = 1 - pow(1 - z, 3); if e < 0.01 { continue }
            let a = (CGFloat(i) / CGFloat(n) - (1 - e) * 0.22) * 2 * .pi, far = p.w * 0.345 * e, d = 196 * (0.5 + 0.5 * e), r = CGRect(x: c.x + sin(a) * far - d / 2, y: c.y - cos(a) * far - d / 2, width: d, height: d)
            p.c.saveGState(); p.c.setAlpha(e); p.holo(r, RGB(hex: q.2), CGFloat(i) / CGFloat(n)); p.symbol(q.1, r.midX, r.midY, d * 0.36, .white, weight: .regular); p.text(q.0, r.midX, r.maxY + 34, 36, .medium, align: 1); p.c.restoreGState()
            if z >= 1 { p.hits.append(Hit(rect: r.insetBy(dx: -10, dy: -10), repeats: false) { [weak self] in self?.page = i; self?.deep = false }) }
        }
    }
    private func drawSettings(_ p: Pen) {
        if page < 0 { drawGears(p); return }
        p.button(CGRect(x: 44, y: 38, width: 84, height: 84), "", size: 34, symbol: "chevron.left") { [weak self] in self?.page = -1 }; p.text(Stage.gearPages[min(page, Stage.gearPages.count - 1)].0, 160, 82, 56, .semibold)
        if page < 6 { p.button(CGRect(x: p.w - 350, y: 42, width: 300, height: 76), deep ? "Basics" : "Fine tuning", on: deep, size: 32) { [weak self] in self?.deep.toggle() } }
        var y: CGFloat = 178; let L: CGFloat = 60, X: CGFloat = 470, row: CGFloat = deep || page == 6 ? 84 : 112
        func name(_ t: String) { p.text(t, L, y + 38, 36) }
        func slide(_ t: String, _ k: WritableKeyPath<Settings, Float>, _ lo: Float, _ hi: Float, _ st: Float = 1) {
            name(t); p.slider(X, y + 38, 400, CGFloat((set[keyPath: k] - lo) / (hi - lo)))
            p.hits.append(Hit(rect: CGRect(x: X - 20, y: y, width: 440, height: 74), repeats: false, action: {}, slide: { [weak self] v in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] + v.x * 1.1 * (hi - lo), lo, hi) }))
            p.button(CGRect(x: 920, y: y, width: 100, height: 74), "", size: 30, symbol: "minus") { [weak self] in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] - st, lo, hi); self.redrawAll() }
            p.button(CGRect(x: 1036, y: y, width: 100, height: 74), "", size: 30, symbol: "plus") { [weak self] in guard let self else { return }; self.set[keyPath: k] = clamp(self.set[keyPath: k] + st, lo, hi); self.redrawAll() }
            y += row
        }
        func choose(_ t: String, _ k: WritableKeyPath<Settings, Int>, _ o: [String], _ then: ((Int) -> Void)? = nil) {
            name(t); let w = (1136 - X) / CGFloat(o.count)
            for (i, v) in o.enumerated() { p.button(CGRect(x: X + CGFloat(i) * w, y: y, width: w - 10, height: 74), v, on: set[keyPath: k] == i, size: 30) { [weak self] in guard let self else { return }; self.set[keyPath: k] = i; then?(i); self.drawChips(); self.redrawAll() } }
            y += row
        }
        func yes(_ t: String, _ k: WritableKeyPath<Settings, Bool>, _ o: [String] = ["Off", "On"]) {
            name(t); let w = (1136 - X) / 2
            for (i, v) in o.enumerated() { p.button(CGRect(x: X + CGFloat(i) * w, y: y, width: w - 10, height: 74), v, on: set[keyPath: k] == (i == 1), size: 30) { [weak self] in self?.set[keyPath: k] = i == 1; self?.redrawAll() } }
            y += row
        }
        switch page {
        case 0:
            if !deep { for (i, t) in Theme.all.enumerated() {
                let w = (p.w - 120 - 40) / 3, r = CGRect(x: 60 + CGFloat(i % 3) * (w + 20), y: y + CGFloat(i / 3) * 196, width: w, height: 172)
                p.button(r, "", on: Stage.match(set) == t.name, radius: 44) { [weak self] in guard let self else { return }; t.apply(&self.set); self.drawChips(); self.redrawAll() }
                p.text(t.name, r.minX + 34, r.minY + 58, 40, .medium, Stage.match(set) == t.name ? UIColor(white: 0.1, alpha: 1) : nil)
                for (j, c) in [t.glass, t.accent].enumerated() { p.dot(r.minX + 54 + CGFloat(j) * 52, r.minY + 122, 18, Palette.at(c).ui()) }
            }; return }
            p.text("Color each part yourself", L, y + 22, 32, .regular, p.soft); y += 66
            let parts: [(String, WritableKeyPath<Settings, Int>)] = [("Glass", \.glassColor), ("Buttons", \.buttonColor), ("Pointer", \.pointerColor), ("Text", \.textColor), ("Accent", \.accentColor)], w = (p.w - 120) / 5
            for (i, q) in parts.enumerated() { p.button(CGRect(x: 60 + CGFloat(i) * w, y: y, width: w - 12, height: 82), q.0, on: pick == i, size: 32) { [weak self] in self?.pick = i }; p.dot(60 + CGFloat(i) * w + w / 2, y + 100, 9, Palette.at(set[keyPath: q.1]).ui()) }
            y += 132; let k = parts[pick].1, n = Palette.colors.count, cw = (p.w - 120) / CGFloat(n)
            for (i, c) in Palette.colors.enumerated() {
                let x = 60 + (CGFloat(i) + 0.5) * cw; p.dot(x, y + 44, 34, c.ui())
                UIColor(white: 1, alpha: 0.3).setStroke(); let o = UIBezierPath(ovalIn: CGRect(x: x - 34, y: y + 10, width: 68, height: 68)); o.lineWidth = 1.5; o.stroke()
                if set[keyPath: k] == i { p.ink.setStroke(); let r = UIBezierPath(ovalIn: CGRect(x: x - 44, y: y, width: 88, height: 88)); r.lineWidth = 5; r.stroke() }
                p.hits.append(Hit(rect: CGRect(x: x - cw / 2, y: y - 8, width: cw, height: 104), repeats: false) { [weak self] in guard let self else { return }; self.set[keyPath: k] = i; self.drawChips(); self.redrawAll() })
            }
            y += 112; choose("Font", \.font, ["System", "Round", "Serif", "Code"])
        case 1:
            if !deep { slide("Text size", \.textSize, 7, 20); slide("Window size", \.windowSize, 6, 20); slide("Darker glass", \.glassDark, 0, 9); slide("Frosted", \.glassBlur, 0, 10); slide("Edge shine", \.rim, 0, 10); yes("Match the room's light", \.blend); yes("Side cards", \.sides); return }
            slide("Edge bend", \.bend, 0, 10); slide("Roundness", \.round, 0, 10); slide("Shadow", \.shadow, 0, 10)
            choose("Button shape", \.buttonShape, ["Round", "Soft", "Square"]); choose("Button fill", \.buttonFill, ["Thin line", "Soft", "Solid"]); yes("Stick to walls", \.walls); yes("Window shape", \.freeShape, ["Keep", "Any"])
        case 2:
            if !deep {
                choose("The room looks", \.picture, ["Natural", "Sharp", "Smooth"]); p.text(["Most light and least grain. Best in a dim room.", "4K. Best in a bright room, with a shorter view.", "Twice the pictures a second, with more grain."][max(0, min(2, set.picture))], X, y - 4, 29, .regular, p.soft, max: 680); y += 54
                slide("Brightness", \.bright, 2, 14); slide("Color", \.color, 0, 18, 2); slide("Warmth", \.warm, 0, 10); slide("Crisp edges", \.sharp, 0, 10); return
            }
            let n = Look.all.count, lw = (p.w - 120) / CGFloat(n)
            for (i, k) in Look.all.enumerated() { p.button(CGRect(x: 60 + CGFloat(i) * lw, y: y, width: lw - 12, height: 82), k.name, on: k.on(set), size: 30) { [weak self] in guard let self else { return }; k.apply(&self.set); self.redrawAll() } }
            y += 110
            slide("Smooth the grain", \.grain, 0, 10); slide("Text clarity", \.crisp, 0, 10); slide("Contrast", \.contrast, 6, 14)
            yes("Learn its grain", \.learn); yes("Catch up when I turn", \.catchUp); yes("Blend pictures", \.steady); yes("HDR camera, try it", \.hdr); yes("Extra smooth", \.smooth) 
        case 3:
            if !deep { slide("Dim my room", \.dimRoom, 0, 10); name("Lights in my room"); p.button(CGRect(x: X, y: y, width: 656, height: 74), "Add a light", on: true, size: 30) { [weak self] in self?.addLight() }; y += row; choose("Watch in", \.place, Stage.watch); yes("Night light in the dark", \.nightLight); yes("Stick to walls", \.walls); return }
            slide("Edge fade", \.edgeFade, 0, 5)
            choose("Camera", \.lens, ["Walk around", "Seated, wider"]) { [weak self] i in self?.change(to: i == 0 ? .walk : .wide) }
            yes("Past the camera", \.fill, ["Soft edge", "Remembered room"]); yes("Real things in front", \.solid, ["Ignore", "Cover windows"])
            p.text("Walk around pins windows to your room, so you can move past them.", L, y + 24, 28, .regular, p.soft)
            p.text("Seated shows more at once, but windows turn with you instead of staying put.", L, y + 64, 28, .regular, p.soft)
            p.text("\(camera.note). Drawing \(Int(fps)) fps, hands \(Int(handLag * 1000)) ms, grain \(String(format: "%.1f", camera.grain * 100))\(easeBy > 0 ? ", easing off while it's hot" : "")", L, y + 124, 28, .regular, p.soft)
        case 4:
            if !deep { slide("Eye spacing", \.eyeGap, 0, 8); slide("World size", \.roomSize, 7, 16, 0.5); slide("Camera to eye", \.cameraOff, 0, 20, 2); p.text("Seeing double? Change eye spacing one step at a time.", L, y + 20, 32, .regular, p.soft); p.text("If your hand and the dot don't line up, change camera to eye.", L, y + 68, 32, .regular, p.soft); p.button(CGRect(x: 60, y: y + 130, width: 520, height: 92), "Match my lenses", on: true, size: 34) { [weak self] in self?.show("fit", false); self?.show("lens", true) }; p.button(CGRect(x: 604, y: y + 130, width: 520, height: 92), "Lens photo grid", size: 34) { [weak self] in self?.show("fit", false); self?.gridSince = CACurrentMediaTime() }; return }
            slide("Curved screens", \.curve, 0, 10); slide("Screen glow", \.glow, 0, 10); slide("Bottom bar height", \.dockHeight, 0, 10); yes("Side bar", \.rail); choose("Bottom bar", \.dock, ["Always", "Look down", "Off"])
        case 5:
            if !deep { slide("Easier pinch", \.easyPinch, 0, 10); slide("Dot size", \.pointerSize, 1, 24); choose("Dot", \.pointerStyle, ["Dot", "Ring", "Cross", "Glow"]); yes("Hold still to press", \.holdStill); yes("Taps I can feel", \.taps); return }
            choose("Aim with", \.aim, ["Fingertips", "Looking", "Trackpad"]); if set.aim == 2 { slide("Dot speed", \.dotSpeed, 1, 10) }
            yes("Lines over my hand", \.outline)
            p.text("Extra gestures. They're off so they can't get in the way.", L, y + 22, 28, .regular, p.soft); y += 54
            yes("Flip wrist to recenter", \.flipBack); yes("Draw a zoom box", \.airZoom); yes("Palm finger shortcuts", \.shortcuts)
            if set.shortcuts {
                for (i, n) in ["Ring", "Pinky"].enumerated() {
                    let f = i + 2, x: CGFloat = i == 0 ? 60 : 610, all = Stage.actions.map { $0.0 }, at = all.firstIndex(of: set.fingers[f]) ?? 0
                    p.text(n, x, y + 38, 32)
                    func turn(_ d: Int) -> () -> Void { { [weak self] in self?.set.fingers[f] = all[(at + d + all.count) % all.count]; self?.drawChips() } }
                    p.button(CGRect(x: x + 128, y: y, width: 74, height: 74), "", size: 26, symbol: "chevron.left", turn(-1)); p.text(Stage.actions[at].1, x + 318, y + 38, 30, .medium, align: 1, max: 210); p.button(CGRect(x: x + 434, y: y, width: 74, height: 74), "", size: 26, symbol: "chevron.right", turn(1))
                }
            }
        default:
            slide("Sounds", \.sounds, 0, 10); slide("Laptop zoom", \.laptopZoom, 10, 30, 2); yes("Clock", \.clock24, ["12 hour", "24 hour"]); yes("Ball of light", \.orb)
            name("Its voice"); p.button(CGRect(x: X, y: y, width: 656, height: 74), Speaker.voices.isEmpty ? "Standard" : Speaker.voices[max(0, min(set.voiceAt, Speaker.voices.count - 1))].name, size: 30) { [weak self] in guard let self else { return }; self.set.voiceAt = (self.set.voiceAt + 1) % max(1, Speaker.voices.count); self.speaker.say("This is how I sound.", self.set.voiceAt) }; y += row
            name("Listening"); p.button(CGRect(x: X, y: y, width: 656, height: 74), voice.on ? "Listening. Say open notes" : "Start listening", on: voice.on, size: 30) { [weak self] in self?.voice.toggle() }; y += row
            p.text("Try: open browser, close clock, recenter, hide all, layout one, search for anything.", L, y + 18, 27, .regular, p.soft); y += 58
            name("Layouts")
            for n in 1...3 { p.button(CGRect(x: X + CGFloat(n - 1) * 130, y: y, width: 118, height: 74), "\(n)", on: hasLayout(n), size: 34) { [weak self] in guard let self else { return }; if self.saving || !self.hasLayout(n) { self.saveLayout(n); self.saving = false } else { self.useLayout(n) } } }
            p.button(CGRect(x: X + 400, y: y, width: 256, height: 74), saving ? "Pick a number" : "Save over", on: saving, size: 30) { [weak self] in self?.saving.toggle() }; y += row
            p.text("Voice uses the microphone, so it can cut off a call with Claude.", L, y + 18, 27, .regular, p.soft); y += 40
            p.text("Your windows also come back by themselves next time you open the app.", L, y + 18, 27, .regular, p.soft); y += 64
            p.button(CGRect(x: 60, y: y + 100, width: 420, height: 80), "Run setup again", size: 31) { [weak self] in guard let self else { return }; self.show("fit", false); self.greeted = false; UserDefaults.standard.set(false, forKey: "setupDone"); self.greet() }
            p.button(CGRect(x: 500, y: y + 100, width: 420, height: 80), "Show the guide", size: 31) { [weak self] in self?.show("guide", true) }
            p.button(CGRect(x: 60, y: y, width: 420, height: 80), "Recenter now", size: 31) { [weak self] in self?.recenter() }
            p.button(CGRect(x: 500, y: y, width: 420, height: 80), "Reset everything", size: 31) { [weak self] in guard let self else { return }; self.set = Settings(); for q in self.panels { q.scale = 1; q.w = q.w0; q.h = q.h0 }; self.change(to: .walk); self.drawChips(); self.redrawAll() }
        }
    }
}
