import UIKit
import AVFoundation
import GameController
import simd

/// Starfall: stars drift out of the room toward you. Catch them with a pinch before they pass.
struct Star { var yaw: Float, pitch: Float, dist: Float, pace: Float, kind: Int, spin: Float, lit: Float = 0, gone: Double? = nil, caught = false }
struct Spark { var pos: V3, go: V3, born: Double, color: V3 }

final class Game {
    enum Part { case off, count, on, over }
    var part = Part.off, since = 0.0, from = V3(0, 0, 0), yaw: Float = 0, pitch: Float = 0
    var stars: [Star] = [], sparks: [Spark] = [], next = 0.0, score = 0, chain = 0, best = UserDefaults.standard.integer(forKey: "starfall"), longest = 0, caught = 0, missed = 0, fresh = false, drawn = -1, put: [WindowState] = []
    static let length = 60.0
    static let colors = [V3(0.45, 0.78, 1), V3(1, 0.82, 0.38), V3(1, 0.3, 0.36)]   // plain, gold, red ones you leave alone
    func time(_ now: Double) -> Double { max(0, Game.length - (now - since)) }
}

extension Stage {
    // MARK: the hub
    static let hub: [(String, String, String, String)] = [("Starfall", "sparkles", "Catch stars with your hands", ""), ("Xbox", "gamecontroller.fill", "Cloud games. Needs a controller", "https://www.xbox.com/play"), ("GeForce NOW", "bolt.fill", "PC games you already own", "https://play.geforcenow.com"), ("Luna", "moon.fill", "Included with Prime", "https://luna.amazon.com"), ("YouTube", "play.rectangle.fill", "Opens as a cinema", "https://m.youtube.com"), ("My video", "film", "Flat or 3D, on a curved screen", "film")]
    func drawPlay(_ p: Pen) {
        p.text("Play", 60, 84, 56, .light)
        let c = GCController.controllers().first { $0.extendedGamepad != nil }
        p.symbol(c == nil ? "gamecontroller" : "gamecontroller.fill", p.w - 84, 82, 40, c == nil ? p.soft : p.accent)
        p.text(c.map { ($0.vendorName ?? "Controller") + " connected" } ?? "No controller yet. Pair one in the iPhone's Bluetooth settings.", p.w - 124, 82, 28, .regular, p.soft, align: 2, max: p.w - 330)
        let w = (p.w - 120 - 44) / 3, h: CGFloat = 288
        for (i, q) in Stage.hub.enumerated() {
            let r = CGRect(x: 60 + CGFloat(i % 3) * (w + 22), y: 146 + CGFloat(i / 3) * (h + 22), width: w, height: h)
            let k: [(UInt32, UInt32)] = [(0x8f7bff, 0xe06aa8), (0x63c76a, 0x15683a), (0x9bd63c, 0x2f6b1f), (0x8a78ff, 0x3320a8), (0xff8a78, 0xb81e35), (0xffb870, 0x8a4be0)]
            p.glowCard(r, 44, RGB(hex: k[i].0), RGB(hex: k[i].1)); p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.play(i) })
            p.symbol(q.1, r.minX + 74, r.minY + 78, 72, .white, weight: .regular)
            p.text(q.0, r.minX + 34, r.maxY - 92, 44, .semibold, .white, max: w - 60); p.text(q.2, r.minX + 34, r.maxY - 44, 27, .regular, UIColor(white: 1, alpha: 0.85), max: w - 60)
        }
        p.text("Best in Starfall  \(game.best)", 60, p.h - 50, 28, .regular, p.soft)
        p.text("Cloud games stream over the internet and need strong Wi-Fi.", p.w - 60, p.h - 50, 29, .regular, p.soft, align: 2, max: p.w - 480)
    }
    func play(_ i: Int) {
        let q = Stage.hub[i]
        if i == 0 { startGame(); return }
        show("play", false)
        if q.3 == "film" { show("film", true); if playerOut == nil { banner("film", "No video yet", "Add one from the start screen.") } else if !cinemaOn { cinema() }; return }
        show("web", true); browser.open(q.3); typingTo = "web"
        if !cinemaOn { cinema() }
        if i < 4, GCController.controllers().contains(where: { $0.extendedGamepad != nil }) { padPlays = true; banner("gamecontroller.fill", "Your controller is playing the game", "Press Menu twice to get the dot back.") }
    }

    // MARK: the video bar
    func drawFilmBar(_ p: Pen) {
        let b = p.h - 28, now = player.currentTime().seconds, all = player.currentItem?.duration.seconds ?? 0, ok = all.isFinite && all > 0; var x: CGFloat = 18
        func add(_ s: String, on: Bool = false, _ a: @escaping () -> Void) { p.button(CGRect(x: x, y: 14, width: b, height: b), "", on: on, size: 34, symbol: s, a); x += b + 10 }
        add("gobackward.10") { [weak self] in self?.skip(-10) }
        add(player.rate > 0 ? "pause.fill" : "play.fill", on: true) { [weak self] in guard let q = self?.player else { return }; q.rate > 0 ? q.pause() : q.play() }
        add("goforward.10") { [weak self] in self?.skip(10) }
        func clock(_ t: Double) -> String { guard t.isFinite else { return "0:00" }; let s = Int(t); return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60) }
        let right = p.w - 18 - b - 10 - 190 - 10, v = ok ? CGFloat(min(1, max(0, (scrub ?? now) / all))) : 0
        p.text(clock(scrub ?? now), x + 52, p.h / 2, 27, .medium, align: 1); p.text(ok ? clock(all) : "", right - 52, p.h / 2, 27, .regular, p.soft, align: 1)
        let a = x + 120, w = right - 120 - a; p.slider(a, p.h / 2, w, v)
        p.hits.append(Hit(rect: CGRect(x: a - 14, y: 8, width: w + 28, height: p.h - 16), repeats: false, action: {}, slide: { [weak self] d in guard let self, ok else { return }; self.scrub = min(all - 0.1, max(0, (self.scrub ?? now) + Double(d.x) * all * 1.05)); self.player.seek(to: CMTime(seconds: self.scrub!, preferredTimescale: 600), toleranceBefore: CMTime(seconds: 0.4, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.4, preferredTimescale: 600)); self.scrubAt = CACurrentMediaTime() }))
        p.button(CGRect(x: right + 10, y: 14, width: 190, height: b), eyes2 != nil ? "Spatial" : ["Flat", "3D side", "3D stack"][film3D], on: film3D > 0 || eyes2 != nil, size: 28) { [weak self] in guard let self, self.eyes2 == nil else { return }; self.film3D = (self.film3D + 1) % 3; UserDefaults.standard.set(self.film3D, forKey: "film3D"); self.redraw("filmbar") }
        p.button(CGRect(x: p.w - 18 - b, y: 14, width: b, height: b), "", on: cinemaOn, size: 34, symbol: "popcorn") { [weak self] in self?.cinema() }
    }
    func skip(_ s: Double) { let t = max(0, player.currentTime().seconds + s); player.seek(to: CMTime(seconds: t, preferredTimescale: 600)) }
    /// the shape of one eye's picture, once a 3D video is pulled apart
    func filmShape(_ raw: Float) -> Float { film3D == 1 && raw > 2.6 ? raw / 2 : film3D == 2 && raw < 1.2 ? raw * 2 : raw }
    /// keeps your place in the video
    func keepPlace() { let t = player.currentTime().seconds; if t.isFinite, playerOut != nil { UserDefaults.standard.set(t, forKey: "filmAt") } }

    // MARK: checking your lenses
    func drawLens(_ p: Pen) {
        let G = p.h - 190
        UIColor(white: 0, alpha: 0.82).setFill(); UIBezierPath(rect: CGRect(x: 0, y: 0, width: p.w, height: G)).fill(); UIColor.white.setFill()
        for i in 0...10 { let t = CGFloat(i) / 10, k: CGFloat = i == 5 ? 7 : 4; UIBezierPath(rect: CGRect(x: t * (p.w - k), y: 0, width: k, height: G)).fill(); UIBezierPath(rect: CGRect(x: 0, y: t * (G - k), width: p.w, height: k)).fill() }
        func dial(_ x: CGFloat, _ t: String, _ k: WritableKeyPath<Settings, Float>) {
            p.text(t, x, G + 40, 32, .medium); p.slider(x + 110, G + 118, 360, CGFloat(set[keyPath: k] / 10))
            p.button(CGRect(x: x, y: G + 76, width: 88, height: 84), "", size: 30, symbol: "minus", repeats: true) { [weak self] in guard let self else { return }; self.set[keyPath: k] = max(0, self.set[keyPath: k] - 0.5) }
            p.button(CGRect(x: x + 492, y: G + 76, width: 88, height: 84), "", size: 30, symbol: "plus", repeats: true) { [weak self] in guard let self else { return }; self.set[keyPath: k] = min(10, self.set[keyPath: k] + 0.5) }
        }
        dial(40, "Move until the lines look straight", \.lensFix); dial(p.w - 620, "Then until the lines have no color edges", \.fringe)
    }

    // MARK: words as you type
    func suggest() -> [String] {
        let w = word.lowercased(); guard w.count > 1, w.allSatisfy({ $0.isLetter || $0 == "'" }) else { return w.isEmpty ? ["I", "the", "and"] : [] }
        let c = speller.completions(forPartialWordRange: NSRange(location: 0, length: (w as NSString).length), in: w, language: "en_US") ?? []
        return Array(c.filter { $0.lowercased() != w && $0.lowercased().hasPrefix(w) }.sorted { $0.count < $1.count }.prefix(3))
    }
    func drawWords(_ p: Pen, _ h: CGFloat) {
        let s = suggest(), w = (p.w - 60 - 28) / 3
        for (i, t) in s.enumerated() { p.button(CGRect(x: 30 + CGFloat(i) * (w + 14), y: 22, width: w, height: h), t, size: 40, radius: 24) { [weak self] in guard let self else { return }; let rest = String(t.dropFirst(self.word.count)); self.word = ""; self.type(rest + " "); self.word = "" } }
    }

    // MARK: Starfall
    func startGame() {
        let now = CACurrentMediaTime(), f = angles(head.forward)
        game.put = states(); quiet = true; for p in panels where p.open && !p.isDock && p.parent == nil && p.id != "score" { show(p.id, false) }; quiet = false
        game.part = .count; game.since = now; game.from = head.position; game.yaw = f.yaw; game.pitch = clamp(f.pitch, -0.2, 0.2); game.stars = []; game.sparks = []; game.score = 0; game.chain = 0; game.longest = 0; game.caught = 0; game.missed = 0; game.fresh = false; game.drawn = -1; game.next = now + 3
        if let p = by["score"] { p.open = true; p.pos = head.position + direction(f.yaw, game.pitch + 0.36) * 1.7; p.shownPos = p.pos; p.facing = head.position; p.repaint(set) }
        tick(.big)
    }
    func stopGame() {
        guard game.part != .off else { return }; game.part = .off; game.stars = []; game.sparks = []; by["score"]?.open = false; tick(.close); use(game.put); game.put = []
    }
    func drawScore(_ p: Pen) {
        let now = CACurrentMediaTime()
        switch game.part {
        case .over:
            p.text(game.fresh ? "New best" : "Nice run", p.w / 2, 70, 40, .regular, game.fresh ? p.accent : p.soft, align: 1); p.text("\(game.score)", p.w / 2, 168, 130, .light, align: 1)
            p.text("\(game.caught) caught, longest chain \(game.longest), best \(game.best)", p.w / 2, 262, 32, .regular, p.soft, align: 1, max: p.w - 80)
            p.button(CGRect(x: p.w / 2 - 320, y: p.h - 120, width: 300, height: 92), "Again", on: true, size: 36) { [weak self] in guard let self else { return }; let keep = self.game.put; self.startGame(); self.game.put = keep }
            p.button(CGRect(x: p.w / 2 + 20, y: p.h - 120, width: 300, height: 92), "Done", size: 36) { [weak self] in self?.stopGame() }
        case .count:
            p.text("\(max(1, 3 - Int(now - game.since)))", p.w / 2, 150, 170, .ultraLight, align: 1); p.text("Reach for a star and pinch. Gold counts triple. Leave the red ones.", p.w / 2, p.h - 92, 31, .regular, p.soft, align: 1, max: p.w - 70)
        default:
            p.text("\(game.score)", p.w / 2, 130, 140, .light, align: 1); p.text("\(Int(game.time(now).rounded(.up)))", p.w - 70, 70, 50, .regular, game.time(now) < 10 ? p.accent : p.soft, align: 2)
            p.text(game.chain > 1 ? "Chain \(game.chain)   \u{00d7}\(mult)" : "Catch them in a row to build a chain", p.w / 2, 246, 36, .medium, game.chain > 1 ? p.accent : p.soft, align: 1)
            p.button(CGRect(x: 40, y: 34, width: 150, height: 74), "Stop", size: 30) { [weak self] in self?.stopGame() }
        }
    }
    private var mult: Int { min(5, 1 + game.chain / 5) }
    func at(_ s: Star) -> V3 { game.from + direction(game.yaw + s.yaw, game.pitch + s.pitch) * s.dist }
    /// the star you are aiming at. It's forgiving, because stars move
    func aimed(_ d: V3) -> Int? {
        var best: Int?, near: Float = 0.085
        for (i, s) in game.stars.enumerated() where s.gone == nil { let r = at(s) - head.position, l = simd_length(r), a = acosf(clamp(simd_dot(r / max(0.01, l), d), -1, 1)) - 0.06 / max(0.4, l); if a < near { near = a; best = i } }
        return best
    }
    /// true if the pinch was for the game
    func catchStar(_ d: V3) -> Bool {
        guard game.part == .on else { return false }; guard let i = aimed(d) else { return false }
        let now = CACurrentMediaTime(), s = game.stars[i]; game.stars[i].gone = now; game.stars[i].caught = true
        let c = Game.colors[s.kind], p = at(s)
        for k in 0..<12 { let a = Float(k) * 2.399, z = Float(k) / 6 - 0.92; game.sparks.append(Spark(pos: p, go: V3(cosf(a) * (1 - z * z).squareRoot(), z, sinf(a) * (1 - z * z).squareRoot()) * (0.5 + Float(k % 3) * 0.16), born: now, color: c)) }
        if s.kind == 2 { game.score = max(0, game.score - 50); game.chain = 0; tick(.close) }
        else { game.caught += 1; game.chain += 1; game.longest = max(game.longest, game.chain); game.score += (s.kind == 1 ? 30 : 10) * mult; tick(.note(game.chain)) }
        if set.taps { tapper.impactOccurred(intensity: 0.9); tapper.prepare() }
        by["score"]?.repaint(set); return true
    }
    func runGame(_ now: Double, _ dt: Float) {
        guard game.part != .off else { return }
        let sec = Int(now * (game.part == .over ? 0 : 1)); if game.drawn != sec { game.drawn = sec; by["score"]?.repaint(set); if game.part == .count { tick(.press) } }
        if game.part == .count, now - game.since > 3 { game.part = .on; game.since = now; by["score"]?.repaint(set) }
        game.sparks.removeAll { now - $0.born > 0.7 }; for i in game.sparks.indices { game.sparks[i].pos += game.sparks[i].go * dt; game.sparks[i].go *= expf(-dt * 3) }
        guard game.part == .on else { return }
        let t = Float((now - game.since) / Game.length)
        if now > game.next, game.time(now) > 2 {
            game.next = now + Double(1.05 - 0.55 * t) * Double.random(in: 0.8...1.2); let r = Float.random(in: 0...1)
            game.stars.append(Star(yaw: Float.random(in: -0.36...0.36), pitch: Float.random(in: -0.24...0.2), dist: 4.6, pace: 0.75 + t * 0.8 + Float.random(in: 0...0.25), kind: r < 0.13 ? 1 : r < 0.27 ? 2 : 0, spin: Float.random(in: 0...6)))
        }
        let on = (hands + [pad]).filter { $0.visible }.compactMap { aimed($0.aim) }
        for i in game.stars.indices {
            guard game.stars[i].gone == nil else { continue }
            game.stars[i].dist -= game.stars[i].pace * dt; game.stars[i].lit += ((on.contains(i) ? 1 : 0) - game.stars[i].lit) * min(1, dt * 14)
            if game.stars[i].dist < 0.55 { game.stars[i].gone = now; if game.stars[i].kind != 2 { game.missed += 1; game.chain = 0; by["score"]?.repaint(set) } }
        }
        game.stars.removeAll { $0.gone != nil && now - $0.gone! > 0.25 }
        if game.time(now) <= 0 { game.part = .over; game.stars = []; if game.score > game.best { game.best = game.score; game.fresh = true; UserDefaults.standard.set(game.best, forKey: "starfall") }; tick(.hello); by["score"]?.repaint(set) }
    }
    func drawGame(_ out: inout [Quad], _ now: Double) {
        guard game.part != .off else { return }
        for s in game.stars.sorted(by: { $0.dist > $1.dist }) {
            let k = s.gone.map { Float((now - $0) / 0.25) } ?? 0, c = Game.colors[s.kind], p = at(s); var u = QuadU()
            let z: Float = (0.27 + 0.05 * s.lit) * (s.caught ? 1 + k * 0.7 : 1); u.size = V4(z, z, 0, 9); u.look.x = (1 - k) * clamp((4.6 - s.dist) * 3, 0, 1); u.color = V4(c.x, c.y, c.z, max(s.lit, s.caught ? 1 : 0)); u.extra = V4(0, 0, 0, Float(now.truncatingRemainder(dividingBy: 600)) + s.spin); u.hoverFix = V4(0, 0, 0, 0)
            out.append(Quad(u: u, model: M4(at: p, facing: head.position), tex: nil))
        }
        for s in game.sparks { let k = Float((now - s.born) / 0.7); var u = QuadU(); u.size = V4(0.05 * (1 - k * 0.6), 0.05 * (1 - k * 0.6), 0, 3); u.extra.z = 3; u.color = V4(s.color.x, s.color.y, s.color.z, 0); u.look.x = 1 - k; u.hoverFix = V4(0, 0, 0, 0); out.append(Quad(u: u, model: M4(at: s.pos, facing: head.position), tex: nil)) }
    }
}
