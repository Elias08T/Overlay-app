import UIKit
import simd

/// Small things to leave around the room or flat on a wall. Stretch one and it shows more. Tap it and the whole app opens.
extension Stage {
    static let widgets: [(id: String, name: String, symbol: String, opens: String)] = [("wclock", "Clock", "clock", "clock"), ("wweather", "Weather", "cloud.sun", "weather"), ("wnext", "Calendar", "calendar", "today"), ("wmusic", "Music", "music.note", "music"), ("wphoto", "Photo", "photo", "photo"), ("wpower", "Battery", "battery.75", "center"), ("wlaptop", "My desktop", "laptopcomputer", "laptop"), ("wweb", "My browser", "safari", "web")]
    func buildWidgets() {
        for (i, q) in Stage.widgets.enumerated() {
            let z: Float = i > 5 ? 0.1 : 0.17, p = Panel(q.id, q.name, z, z, px: 340); p.home = V2([0.34, -0.34, 0.34, -0.34, 0.5, -0.5, 0.2, -0.2][i], [0.22, 0.22, -0.05, -0.05, 0.1, 0.1, -0.4, -0.4][i]); p.dist = 1.25; p.corner = 0.036; p.small = true
            add(p) { [weak self] p in self?.drawWidget(q.id, p) }; p.canvas?.fine = 1; p.onTap = { [weak self] _ in if q.opens == "center" { return }; self?.openApp(q.opens) }
            guard i > 5 else { continue }   // these two stand on your desk, and what they open comes up right above them
            p.corner = 0.024; p.dist = 0.8
            p.onOpen = { [weak self, weak p] in if let self, let p { self.stand(p) } }
            p.onTap = { [weak self, weak p] _ in
                guard let self, let p, let o = self.by[q.opens] else { return }; if o.open { self.show(o.id, false); return }
                let a = angles(simd_normalize(p.pos - self.head.position)); self.openApp(o.id); self.free(o); o.pos = self.head.position + direction(a.yaw, max(o.home.y, 0.04)) * o.dist; o.facing = self.head.position; o.pinAt = nil; o.shownPos = p.pos; o.pop = 0.16; o.popSpeed = 2; self.tidy(o)
            }
        }
    }
    /// puts something small on the nearest table in front of you, or just below where you look when none is found yet
    func stand(_ p: Panel) {
        let f = angles(head.forward).yaw + p.home.x, d = direction(f, -0.48)
        let t = camera.walls().filter { !$0.ceiling && abs($0.normal.y) > 0.85 && $0.place.position.y < head.position.y - 0.2 && $0.place.position.y > head.position.y - 0.95 }.compactMap { $0.hit(head.position, d) }.min()
        p.pos = head.position + d * (t.map { min($0, 1.4) } ?? p.dist); if t != nil { p.pos.y += p.h * 0.55 }; p.shownPos = p.pos; p.facing = head.position; p.pinAt = nil
    }
    private func drawWidget(_ id: String, _ p: Pen) {
        let u = min(p.w, p.h) / 320, M = 30 * u, wide = p.w > p.h * 1.55, tall = p.h > p.w * 1.35, big = min(p.w, p.h) > 470, f = DateFormatter(), now = Date(), w = UIColor.white
        switch id {
        case "wclock":
            f.dateFormat = set.clock24 ? "HH:mm" : "h:mm"; let t = f.string(from: now); f.setLocalizedDateFormatFromTemplate("EEEMMMd"); let d = f.string(from: now)
            if wide || tall || !big { p.text(t, p.w / 2, p.h * 0.45, 104 * u, .semibold, align: 1, max: p.w - M * 2); p.text(d, p.w / 2, p.h * 0.45 + 84 * u, 34 * u, .medium, p.accent, align: 1, max: p.w - M * 2) }
            else {   // room for a real face
                let c = CGPoint(x: p.w / 2, y: p.h / 2), r = min(p.w, p.h) / 2 - M, k = Calendar.current.dateComponents([.hour, .minute, .second], from: now), h = CGFloat(k.hour ?? 0), m = CGFloat(k.minute ?? 0)
                for i in 0..<12 { let a = CGFloat(i) / 12 * 2 * .pi; p.dot(c.x + sin(a) * r, c.y - cos(a) * r, (i % 3 == 0 ? 6 : 3) * u, i % 3 == 0 ? p.ink : p.soft) }
                func hand(_ a: CGFloat, _ l: CGFloat, _ z: CGFloat, _ col: UIColor) { col.setStroke(); let b = UIBezierPath(); b.lineCapStyle = .round; b.lineWidth = z * u; b.move(to: c); b.addLine(to: CGPoint(x: c.x + sin(a) * l, y: c.y - cos(a) * l)); b.stroke() }
                hand((h.truncatingRemainder(dividingBy: 12) + m / 60) / 12 * 2 * .pi, r * 0.52, 13, p.ink); hand(m / 60 * 2 * .pi, r * 0.8, 9, p.ink); p.dot(c.x, c.y, 10 * u, p.accent)
            }
        case "wweather":
            guard let t = sky.temp else { p.symbol("location.circle", p.w / 2, p.h * 0.4, 90 * u, w); p.text("Open Weather once", p.w / 2, p.h * 0.72, 30 * u, .medium, w, align: 1, max: p.w - M); return }
            p.text(sky.place.isEmpty ? "Here" : sky.place, M, M + 18 * u, 32 * u, .semibold, w, max: p.w - M * 2); p.text(deg(t), M - 4 * u, M + 92 * u, 100 * u, .light, w); let n = Sky.look(sky.code, sky.bright); p.text(n.0, M, M + 164 * u, 30 * u, .semibold, w, max: wide ? p.w * 0.4 : p.w - M * 2)
            if let d = sky.days.first { p.text("H \(deg(d.high))  L \(deg(d.low))", M, M + 206 * u, 28 * u, .medium, UIColor(white: 1, alpha: 0.9), max: wide ? p.w * 0.4 : p.w - M * 2) }
            if wide { f.dateFormat = "ha"; let x0 = p.w * 0.46, c = max(1, Int((p.w - x0 - M) / (78 * u))), cw = (p.w - x0 - M) / CGFloat(c); for (i, h) in sky.hours.prefix(c).enumerated() { let x = x0 + (CGFloat(i) + 0.5) * cw; p.text(i == 0 ? "Now" : f.string(from: h.at).lowercased(), x, p.h * 0.28, 25 * u, .medium, UIColor(white: 1, alpha: 0.85), align: 1); p.symbol(Sky.look(h.code, h.day).1, x, p.h * 0.5, 36 * u, w); p.text(deg(h.temp), x, p.h * 0.72, 32 * u, .semibold, w, align: 1) } }
            else if tall || big { f.dateFormat = "EEE"; let y0 = M + 262 * u, n = max(0, Int((p.h - y0 - M / 2) / (50 * u))); for (i, d) in sky.days.prefix(n).enumerated() { let y = y0 + CGFloat(i) * 50 * u; p.text(i == 0 ? "Today" : f.string(from: d.at), M, y, 28 * u, .medium, w); p.symbol(Sky.look(d.code).1, p.w * 0.52, y, 28 * u, w); p.text("\(deg(d.low))  \(deg(d.high))", p.w - M, y, 28 * u, .medium, w, align: 2) } }
        case "wnext":
            f.dateFormat = "EEEE"; p.text(f.string(from: now).uppercased(), M, M + 14 * u, 26 * u, .semibold, p.accent, max: p.w - M * 2); f.dateFormat = "d"; p.text(f.string(from: now), M, M + 80 * u, 88 * u, .regular)
            let x = wide ? p.w * 0.4 : M, y0 = wide ? M + 30 * u : M + 176 * u, n = max(1, Int((p.h - y0) / (78 * u))); if day.events.isEmpty { p.text("Nothing coming up", x, wide ? p.h / 2 : y0, 29 * u, .medium, p.soft, max: p.w - x - M) }
            for (i, e) in day.events.prefix(n).enumerated() { let y = y0 + CGFloat(i) * 78 * u; e.color.setFill(); p.rounded(CGRect(x: x, y: y - 24 * u, width: 6 * u, height: 62 * u), 3 * u).fill(); p.text(e.title, x + 18 * u, y - 6 * u, 29 * u, .semibold, max: p.w - x - 18 * u - M); p.text(e.when, x + 18 * u, y + 27 * u, 23 * u, .regular, p.soft, max: p.w - x - 18 * u - M) }
        case "wmusic":
            let on = !tunes.title.isEmpty; if let c = tunes.cover, on { p.photo(CGRect(x: 0, y: 0, width: p.w, height: p.h), 62, c, shade: 0.9) } else { p.symbol("music.note", p.w / 2, p.h * 0.36, 84 * u, p.accent, weight: .medium) }
            p.text(on ? tunes.title : "Nothing playing", on ? M : p.w / 2, p.h - (on ? 126 : 80) * u, 32 * u, .semibold, on ? w : p.ink, align: on ? 0 : 1, max: p.w - M * 2); if on { p.text(tunes.by, M, p.h - 90 * u, 24 * u, .medium, UIColor(white: 1, alpha: 0.85), max: p.w - M * 2)
                for (i, s) in ["backward.fill", tunes.playing ? "pause.fill" : "play.fill", "forward.fill"].enumerated() { let q = CGRect(x: M + CGFloat(i) * 76 * u, y: p.h - 72 * u, width: 70 * u, height: 62 * u); p.symbol(s, q.midX, q.midY, (i == 1 ? 38 : 28) * u, w); p.hits.append(Hit(rect: q, repeats: false) { [weak self] in i == 1 ? self?.tunes.toggle() : self?.tunes.skip(i - 1) }) } }
        case "wlaptop":
            p.symbol("laptopcomputer", p.w / 2, p.h * 0.42, 132 * u, p.ink, weight: .light); p.dot(p.w / 2 - 78 * u, p.h * 0.76, 8 * u, laptop.connected ? UIColor(red: 0.42, green: 0.86, blue: 0.5, alpha: 1) : p.soft); p.text(laptop.connected ? "Connected" : "Desktop", p.w / 2 + 12 * u, p.h * 0.76, 34 * u, .semibold, align: 1, max: p.w - M * 2)
        case "wweb":
            p.symbol("safari", p.w / 2, p.h * 0.42, 128 * u, p.ink, weight: .light); p.text(browser.web.url == nil ? "Browser" : browser.name(browser.at), p.w / 2, p.h * 0.76, 34 * u, .semibold, align: 1, max: p.w - M * 2)
        case "wphoto":
            if let i = photoThumb { p.photo(CGRect(x: 0, y: 0, width: p.w, height: p.h), 62, i, shade: 0) } else { p.symbol("photo", p.w / 2, p.h * 0.42, 84 * u, p.soft); p.text("No photos yet", p.w / 2, p.h * 0.72, 30 * u, .medium, align: 1, max: p.w - M) }
        default:
            let b = CGFloat(max(0, UIDevice.current.batteryLevel)), c = CGPoint(x: p.w / 2, y: p.h / 2), r = min(p.w, p.h) / 2 - M - 8 * u, low = b <= 0.2
            p.ink.withAlphaComponent(0.16).setStroke(); let a = UIBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); a.lineWidth = 20 * u; a.stroke()
            (low ? UIColor(red: 1, green: 0.42, blue: 0.36, alpha: 1) : UIColor(red: 0.42, green: 0.86, blue: 0.5, alpha: 1)).setStroke(); let v = UIBezierPath(); v.lineCapStyle = .round; v.lineWidth = 20 * u; for i in 0...60 { let q = CGFloat(i) / 60 * b * 2 * .pi, d = CGPoint(x: c.x + sin(q) * r, y: c.y - cos(q) * r); i == 0 ? v.move(to: d) : v.addLine(to: d) }; v.stroke()
            p.symbol("iphone", c.x, c.y - 26 * u, 62 * u, p.ink, weight: .regular); p.text("\(Int((b * 100).rounded()))%", c.x, c.y + 52 * u, 42 * u, .semibold, align: 1)
        }
    }
    /// the page that puts them out
    func drawWidgetRoom(_ p: Pen) {
        let M: CGFloat = 46, g: CGFloat = 22, w = (p.w - M * 2 - g * 2) / 3, h: CGFloat = 202
        for (i, q) in Stage.widgets.enumerated() {
            let r = CGRect(x: M + CGFloat(i % 3) * (w + g), y: 150 + CGFloat(i / 3) * (h + g), width: w, height: h), on = by[q.id]?.open == true; p.card(r, 48); p.symbol(q.symbol, r.minX + 84, r.minY + 72, 66, p.ink, weight: .regular); p.text(q.name, r.minX + 44, r.maxY - 44, 36, .semibold)
            p.button(CGRect(x: r.maxX - 190, y: r.maxY - 96, width: 154, height: 76), on ? "Out" : "Add", on: on, size: 32) { [weak self] in guard let self else { return }; self.show(q.id, !on); self.redraw("apps") }
        }
        p.text("Pull an edge or a corner to make one bigger. My desktop and My browser stand on your desk.", p.w / 2, p.h - 50, 30, .regular, p.soft, align: 1, max: p.w - 120)
    }
}
