import UIKit
import MetalKit
import simd

/// Real planet maps, the portal and the cinema.
extension Stage {
    private static let maps = ["8k_saturn.jpg", "8k_earth_daymap.jpg", "8k_moon.jpg", "8k_mars.jpg", "8k_jupiter.jpg", "2k_neptune.jpg"]
    private func fetch(_ name: String, _ size: Int, _ done: @escaping (MTLTexture?) -> Void) {
        let keep = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name), d = gfx.device
        let land: @Sendable (Bool) -> Void = { ok in
            guard ok, let c = Stage.picture(keep, size) else { try? FileManager.default.removeItem(at: keep); DispatchQueue.main.async { done(nil) }; return }
            MTKTextureLoader(device: d).newTexture(cgImage: c, options: [.SRGB: false, .generateMipmaps: true, .allocateMipmaps: true]) { t, _ in DispatchQueue.main.async { done(t) } }
        }
        if FileManager.default.fileExists(atPath: keep.path) { DispatchQueue.global(qos: .utility).async { land(true) }; return }
        guard let u = URL(string: "https://www.solarsystemscope.com/textures/download/" + name) else { return }
        URLSession.shared.downloadTask(with: u) { f, a, _ in
            guard let f, (a as? HTTPURLResponse)?.statusCode == 200 else { land(false); return }
            try? FileManager.default.removeItem(at: keep); try? FileManager.default.moveItem(at: f, to: keep); land(true)
        }.resume()
    }
    /// only when something needs it. Until a map arrives the planet is drawn plainly.
    func loadSpace() {
        guard spaceFor != planetAt, by["planet"]!.open || by["portal"]!.open else { return }
        let n = planetAt; spaceFor = n; gfx.planet = nil
        fetch(Stage.maps[n], 8192) { [weak self] t in if let self, self.spaceFor == n { self.gfx.planet = t } }
        if gfx.ring == nil { fetch("8k_saturn_ring_alpha.png", 8192) { [weak self] t in self?.gfx.ring = t } }
        if gfx.sky == nil { fetch("8k_stars_milky_way.jpg", 8192) { [weak self] t in self?.gfx.sky = t } }
    }
    func nextPlanet() { planetAt = (planetAt + 1) % Stage.planets.count; tick(.open) }
    func space(_ u: inout QuadU, _ p: Panel, _ now: Double) {
        let q = Stage.planets[planetAt]
        u.tint = V4(q.1.r, q.1.g, q.1.b, u.tint.w); u.color = V4(q.2.r, q.2.g, q.2.b, 0); u.extra = V4(q.4 ? 1 : 0, 0, q.3, p.spin)
        u.hitColor.w = Float(now.truncatingRemainder(dividingBy: 4000)); u.more = V4(gfx.planet != nil ? 1 : 0, gfx.ring != nil ? 1 : 0, gfx.sky != nil ? 1 : 0, 0.1)
    }
    /// dims the room and brings the video, or the page you are on, up big in front of you
    func cinema() {
        if cinemaOn {
            cinemaOn = false; if let p = by[cinemaId], let b = before { p.pos = b.0; p.scale = b.1; p.facing = head.position }; before = nil; tick(.close); return
        }
        cinemaId = by["film"]!.open || playerOut != nil && !by["web"]!.open ? "film" : "web"
        guard let p = by[cinemaId] else { return }
        if !p.open { show(cinemaId, true) }
        free(p); before = (p.pos, p.scale); cinemaOn = true
        let f = angles(head.forward), d: Float = 2.6
        p.scale = clamp(p.scale * 3.1 / (p.w * sizeOf(p) / max(0.01, p.pop)), 0.4, 5); p.pos = head.position + direction(f.yaw, 0.05) * d; p.facing = head.position; tick(.big)
    }
}
