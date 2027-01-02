import AVFoundation
import UIKit
import simd

/// Real places that open up around you, with their own air: snow that falls, water you can hear, stars that fall.
struct Place {
    var id: String, name: String, file: String, front: Float, sound: Air.Kind, life: Float, drawn: Float = 0
}
extension Stage {
    static let worlds: [Place] = [
        Place(id: "lake", name: "Lake at sunrise", file: "PlaceLake", front: 0.62, sound: .lake, life: 3), Place(id: "milkyway", name: "Milky Way", file: "PlaceMilkyWay", front: 0.47, sound: .night, life: 4),
        Place(id: "snow", name: "Snowy woods", file: "PlaceSnow", front: 0.42, sound: .wind, life: 1), Place(id: "cove", name: "Hidden cove", file: "PlaceCove", front: 0.58, sound: .waves, life: 0),
        Place(id: "summit", name: "Mountain top", file: "PlaceSummit", front: 0.66, sound: .wind, life: 0), Place(id: "dawn", name: "Violet dawn", file: "PlaceDawn", front: 0.8, sound: .night, life: 0),
        Place(id: "autumn", name: "Autumn woods", file: "PlaceAutumn", front: 0.6, sound: .woods, life: 2), Place(id: "aurora", name: "Northern lights", file: "", front: 0, sound: .lake, life: 0, drawn: 5),
        Place(id: "space", name: "Deep space", file: "", front: 0, sound: .space, life: 0, drawn: 3),
        Place(id: "mars", name: "Mars", file: "https://commons.wikimedia.org/wiki/Special:FilePath/Mastcam-Z%27s_First_360-Degree_Panorama_-_extended_version.jpg?width=3840", front: 0.5, sound: .wind, life: 0)]
    private static let reaches: [(String, Float)] = [("In front", 0.62), ("Half", 1.5), ("All around", 3.6)]

    func buildPlaces() {
        let p = Panel("places", "Places", 0.86, 0.55, px: 1460); p.home = V2(0, 0.06); p.dist = 1.25; p.corner = 0.04; p.fixedShape = true; add(p) { [weak self] p in self?.drawPlaces(p) }
    }
    private func drawPlaces(_ p: Pen) {
        let M: CGFloat = 54, g: CGFloat = 20, w = (p.w - M * 2 - g * 4) / 5, h: CGFloat = 290
        p.text(going == nil ? "Places" : "On the way", M, 72, 50, .semibold)
        for (i, q) in Stage.worlds.enumerated() {
            let r = CGRect(x: M + CGFloat(i % 5) * (w + g), y: 128 + CGFloat(i / 5) * (h + g), width: w, height: h), on = world == q.id
            if let t = UIImage(named: q.file + "Small.jpg") { p.photo(r, 40, t, shade: 0.75) } else {
                switch q.id { case "aurora": p.glowCard(r, 40, RGB(hex: 0x3fe0a0), RGB(hex: 0x1a1446)); case "space": p.glowCard(r, 40, RGB(hex: 0x39407a), RGB(hex: 0x05060f)); default: p.glowCard(r, 40, RGB(hex: 0xd98a5a), RGB(hex: 0x6d2f1c)) }
                p.symbol(q.id == "aurora" ? "sparkles" : q.id == "space" ? "moon.stars.fill" : "globe.americas.fill", r.midX, r.midY - 26, 88, UIColor(white: 1, alpha: 0.85), weight: .light)
            }
            if on { UIColor.white.setStroke(); let b = p.rounded(r.insetBy(dx: 4, dy: 4), 37); b.lineWidth = 7; b.stroke() }
            p.text(q.name, r.minX + 22, r.maxY - 36, 29, .semibold, .white, max: w - 40)
            p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.visit(on ? "" : q.id) })
        }
        let y = p.h - 124; var x = M
        for (i, q) in Stage.reaches.enumerated() { let w: CGFloat = i == 2 ? 226 : 180; p.button(CGRect(x: x, y: y, width: w, height: 82), q.0, on: set.reach == i, size: 32) { [weak self] in self?.set.reach = i; self?.redraw("places") }; x += w + 12 }
        p.button(CGRect(x: x + 24, y: y, width: 82, height: 82), "", on: set.air, size: 34, symbol: set.air ? "speaker.wave.2.fill" : "speaker.slash.fill") { [weak self] in guard let self else { return }; self.set.air.toggle(); self.breathe(); self.redraw("places") }
        if world != "" || around { p.button(CGRect(x: p.w - M - 320, y: y, width: 320, height: 82), "Back to my room", on: true, size: 32) { [weak self] in self?.visit(""); self?.setAround(false) } }
        else { p.text("Photos: Poly Haven, NASA", p.w - M, y + 41, 24, .regular, p.soft, align: 2) }
    }
    /// go there, or come home with an empty name
    func visit(_ id: String) {
        guard let q = Stage.worlds.first(where: { $0.id == id }) else { leaving = world != ""; world = ""; breathe(); redraw("places"); tick(.close); return }
        if q.drawn > 0 { arriveIn(q, nil); if q.id == "space", gfx.sky == nil, !skyAsked { skyAsked = true; fetch("8k_stars_milky_way.jpg", 8192) { [weak self] t in self?.gfx.sky = t } }; return }
        guard going == nil else { return }; going = 0; redraw("places"); let g = gfx!, web = q.file.hasPrefix("http")
        let keep = web ? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(q.id + ".jpg") : Bundle.main.url(forResource: q.file, withExtension: "jpg")
        let land: @Sendable (URL?) -> Void = { f in DispatchQueue.global(qos: .userInitiated).async {
            let c = f.flatMap { Stage.picture($0) }, t = c.flatMap { g.texture(of: $0) }, a = c.map { Float($0.width) / Float(max(1, $0.height)) } ?? 2
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }; self.going = nil
                if let t { self.arriveIn(q, t, a) } else { if web, let keep { try? FileManager.default.removeItem(at: keep) }; self.banner("wifi.slash", "Couldn't get there", "Check your internet and try again.") }; self.redraw("places")
            }
        } }
        guard web, let keep, !FileManager.default.fileExists(atPath: keep.path), let u = URL(string: q.file) else { land(keep); return }
        var r = URLRequest(url: u); r.setValue("Overlay/1.0 (personal app)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.downloadTask(with: r) { f, a, _ in guard let f, (a as? HTTPURLResponse)?.statusCode == 200 else { land(nil); return }; try? FileManager.default.moveItem(at: f, to: keep); land(keep) }.resume()
    }
    private func arriveIn(_ q: Place, _ t: MTLTexture?, _ a: Float = 2) {
        let f = head.forward, yaw = atan2f(f.x, -f.z); around = false; leaving = false; world = q.id; worldFrom = head.position; worldYaw = yaw; reachNow = 0
        if let t { gfx.photo = t; let full = a < 2.1; gfx.photoInfo = V4(2 * .pi, full ? .pi : 2 * .pi / a, 1, yaw - (q.front - 0.5) * 2 * .pi); gfx.photoMix = 1 } else { gfx.photoMix = 0 }
        gfx.world.z = q.life; worldDrawn = q.drawn; breathe(); tick(.unfold); redraw("places")
    }
    private func breathe() { let q = Stage.worlds.first { $0.id == world }; air.play(set.air ? q?.sound : nil, loud: set.sounds / 10) }
    /// The place grows out from in front of you, and pulls back if you get up and walk, so you always see the real floor
    func runWorld(_ now: Double, _ dt: Float) {
        let d = head.position - worldFrom, away = someoneNear ? 1 : clamp((simd_length(V3(d.x, d.y * 0.5, d.z)) - 0.5) / 0.35, 0, 1), on = world != "", want = on ? Stage.reaches[max(0, min(2, set.reach))].1 * (1 - away) : 0
        reachNow += (want - reachNow) * min(1, dt * (on ? 1.5 : 3)); if on, want > 3, reachNow > 3.35 { reachNow = want }
        gfx.world.x = worldYaw; gfx.world.y = world != "" || leaving ? reachNow : 9; gfx.world.w = Float(now.truncatingRemainder(dividingBy: 600))
        if leaving, reachNow < 0.03 { leaving = false; worldDrawn = 0; gfx.photoMix = 0; gfx.world.z = 0; if !around { gfx.photo = nil } }
        if on || leaving { gfx.photoMix = worldDrawn > 0 ? 0 : 1 } else { gfx.photoMix += ((around ? 1 : 0) - gfx.photoMix) * min(1, dt * 5) }
        if worldDrawn > 0 { gfx.place = V4(worldDrawn, 1, -worldYaw, worldFrom.y - 1.15); gfx.placeTex = nil; gfx.placeInfo = V4(2.6, 0.01, 0, Float(now.truncatingRemainder(dividingBy: 1000))) }
    }
    /// "take me to the snow"
    func travel(_ l: String) -> Bool {
        if l.contains("back to my room") || l.contains("take me home") || l.contains("leave this place") { guard world != "" || around else { return false }; visit(""); setAround(false); return true }
        guard ["take me to ", "go to the ", "bring me to "].contains(where: { l.hasPrefix($0) }), let q = Stage.worlds.first(where: { q in q.name.lowercased().split(separator: " ").contains { $0.count > 3 && l.contains($0) } || l.contains(q.id) }) else { return false }
        visit(q.id); return true
    }
}

/// The sound of a place, made on the phone: wind, water, a night outside. It loops without a seam.
final class Air: @unchecked Sendable {
    enum Kind: String { case lake, waves, wind, woods, night, space }
    private let engine = AVAudioEngine(), a = AVAudioPlayerNode(), b = AVAudioPlayerNode(), format = AVAudioFormat(standardFormatWithSampleRate: 32000, channels: 2)!
    private var made: [String: AVAudioPCMBuffer] = [:], ready = false, now: Kind?, first = true, timer: Timer?, loud: Float = 0.5
    private let line = DispatchQueue(label: "air", qos: .utility)
    @MainActor func play(_ k: Kind?, loud: Float) {
        self.loud = min(1, loud * 1.4); now = k
        guard let k else { fade(nil); return }
        if let m = made[k.rawValue] { fade(m); return }
        let f = format; line.async { let m = Air.make(k, f); DispatchQueue.main.async { [weak self] in guard let self, let m else { return }; self.made[k.rawValue] = m; if self.now == k { MainActor.assumeIsolated { self.fade(m) } } } }
    }
    /// one place fades out while the next fades in
    @MainActor private func fade(_ m: AVAudioPCMBuffer?) {
        if m != nil, !ready { engine.attach(a); engine.attach(b); engine.connect(a, to: engine.mainMixerNode, format: format); engine.connect(b, to: engine.mainMixerNode, format: format); ready = true }
        guard ready else { return }; if !engine.isRunning { try? engine.start() }; guard engine.isRunning else { return }
        let up = first ? a : b, down = first ? b : a; if let m { first.toggle(); up.stop(); up.volume = 0; up.scheduleBuffer(m, at: nil, options: .loops); up.play() }
        timer?.invalidate(); var n: Float = 0; let from = (a.volume, b.volume), to = loud, old = m == nil
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] t in
            n += 0.05 / 2; let k = min(1, n); guard let self else { t.invalidate(); return }
            if old { self.a.volume = from.0 * (1 - k); self.b.volume = from.1 * (1 - k) } else { up.volume = to * k; down.volume = (down === self.a ? from.0 : from.1) * (1 - k) }
            if k >= 1 { t.invalidate(); if old { self.a.stop(); self.b.stop(); self.engine.pause() } else { down.stop() } }
        }
    }
    private static func make(_ k: Kind, _ f: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = 32000.0, n = Int(rate * 24), lap = Int(rate * 3); guard let out = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(n)), let to = out.floatChannelData else { return nil }; out.frameLength = AVAudioFrameCount(n)
        for c in 0..<2 {
            var seed = UInt64(c * 7919 + 17 + k.rawValue.utf8.reduce(0) { $0 * 31 + Int($1) }); func noise() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(Int32(truncatingIfNeeded: seed >> 32)) / 2147483648 }
            var w = [Float](repeating: 0, count: n + lap), l1: Float = 0, l2: Float = 0, l3: Float = 0; let side = Double(c) * 0.9
            for i in 0..<(n + lap) {
                let t = Double(i) / rate, x = noise(); let gust = Float(0.55 + 0.25 * sin(t * 0.42 + side) + 0.2 * sin(t * 0.97 + 2 + side))
                switch k {
                case .wind, .woods: let cut = 0.012 + 0.03 * gust * gust; l1 += (x - l1) * cut; l2 += (l1 - l2) * cut * 1.6; w[i] = l2 * (k == .wind ? 3.2 : 1.7) * gust + (k == .woods ? (x - l1) * 0.006 * gust : 0)
                case .waves, .lake: let s = pow(max(0, sin(t * 2 * .pi / (k == .waves ? 9 : 4) + side * 0.4)), k == .waves ? 2.2 : 1.4); l1 += (x - l1) * (0.04 + 0.22 * Float(s)); l2 += (l1 - l2) * 0.35; l3 += (x - l3) * 0.01; w[i] = k == .waves ? l2 * (0.05 + 0.5 * Float(s)) + l3 * 0.9 : l2 * (0.015 + 0.07 * Float(s)) + l3 * 0.35
                case .night: l1 += (x - l1) * 0.012; let chirp = sin(t * 2 * .pi * (c == 0 ? 3900 : 4150)) * max(0, sin(t * 2 * .pi * 17)) * (sin(t * 2 * .pi * (c == 0 ? 0.42 : 0.31)) > 0.25 ? 1 : 0); w[i] = l1 * 0.7 + Float(chirp) * 0.009
                case .space: l1 += (x - l1) * 0.004; w[i] = l1 * 1.6 * gust + Float(sin(t * 2 * .pi * 55) * 0.03 + sin(t * 2 * .pi * 82.5 + side) * 0.018 + sin(t * 2 * .pi * 110.25) * 0.01) * gust
                }
            }
            if k == .woods { var t = 1.5 + side; while t < 23 { let p = 2300 + Double(noise()) * 700, m = 2 + Int(abs(noise()) * 3); for q in 0..<m { let s = Int((t + Double(q) * 0.16) * rate); for i in 0..<Int(rate * 0.11) where s + i < n + lap { let u = Double(i) / rate; w[s + i] += Float(sin(2 * .pi * (p + 900 * sin(u * 28)) * u) * sin(u / 0.11 * .pi)) * 0.022 } }; t += 2.2 + Double(abs(noise())) * 4 } }
            for i in 0..<n { var v = w[i]; if i < lap { let z = Float(i) / Float(lap); v = v * z.squareRoot() + w[n + i] * (1 - z).squareRoot() }; to[c][i] = max(-0.9, min(0.9, v)) }
        }
        return out
    }
}
