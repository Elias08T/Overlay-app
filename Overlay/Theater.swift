import simd
import UIKit

/// Somewhere to watch. Your room comes back by itself if you get up and walk.
extension Stage {
    static let watch = ["Theater", "Night lake", "Stars", "My room"]
    func runPlace(_ now: Double, _ dt: Float) {
        let want: Float, p = by[cinemaId]
        if cinemaOn, p?.open != true { cinemaOn = false; before = nil }
        if cinemaOn, set.place == 2, gfx.sky == nil, !skyAsked { skyAsked = true; fetch("8k_stars_milky_way.jpg", 8192) { [weak self] t in self?.gfx.sky = t } }
        if cinemaOn, set.place < 3, world == "", !leaving, let p {
            let d = head.position - cinemaFrom; want = 1 - clamp((simd_length(V3(d.x, d.y * 0.6, d.z)) - 0.45) / 0.3, 0, 1)
            let r = p.shownPos - head.position, low = -p.h * sizeOf(p) / 2
            gfx.place.x = Float(set.place + 1); gfx.place.z = angles(simd_normalize(r)).yaw
            sceneFloor += ((p.shownPos.y + low - (set.place == 0 ? 0.3 : 0.14)) - sceneFloor) * (gfx.place.y < 0.02 ? 1 : min(1, dt * 4))
            gfx.place.w = sceneFloor; gfx.placeTex = mediaOf(p); gfx.placeInfo = V4(simd_length(V3(r.x, 0, r.z)), p.w * sizeOf(p), p.id == "film" ? Float(film3D) : 0, Float(now.truncatingRemainder(dividingBy: 1000)))
        } else { want = 0 }
        gfx.place.y += (want - gfx.place.y) * min(1, dt * 2.4); if want == 0, worldDrawn == 0, gfx.place.y < 0.004 { gfx.place.y = 0; gfx.placeTex = nil }
    }
    /// the picture, mirrored in the water or the polished floor
    func reflection(_ p: Panel, _ u: QuadU, _ tex: MTLTexture?, _ right: MTLTexture?) -> Quad? {
        guard cinemaOn, p.id == cinemaId, gfx.place.y > 0.02, set.place < 2, p.isMedia, tex != nil else { return nil }
        var v = u; v.size.w = 10; v.look.x = p.fade * gfx.place.y; v.look.z = set.place == 1 ? 1 : 0; v.hoverFix.y = 0
        v.extra.w = Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 1000))
        let flip = M4(V4(1, 0, 0, 0), V4(0, -1, 0, 0), V4(0, 0, 1, 0), V4(0, 2 * sceneFloor, 0, 1))
        return Quad(u: v, model: flip * p.model * M4(scale: sizeOf(p)), tex: tex, right: right)
    }
}

/// How the picture looks. Each one is only a starting point.
struct Look {
    let name: String, grain: Float, sharp: Float, crisp: Float, contrast: Float, bright: Float, color: Float, warm: Float
    static let all = [Look(name: "Balanced", grain: 6, sharp: 4, crisp: 5, contrast: 10, bright: 10, color: 10, warm: 5), Look(name: "Smooth", grain: 9, sharp: 2, crisp: 4, contrast: 10, bright: 10, color: 10, warm: 5), Look(name: "Crisp", grain: 3, sharp: 8, crisp: 8, contrast: 11, bright: 10, color: 10, warm: 5), Look(name: "Dim room", grain: 10, sharp: 2, crisp: 5, contrast: 9, bright: 13, color: 8, warm: 5), Look(name: "Evening", grain: 7, sharp: 3, crisp: 5, contrast: 9, bright: 8, color: 9, warm: 8)]
    func apply(_ s: inout Settings) { s.grain = grain; s.sharp = sharp; s.crisp = crisp; s.contrast = contrast; s.bright = bright; s.color = color; s.warm = warm }
    func on(_ s: Settings) -> Bool { [s.grain - grain, s.sharp - sharp, s.crisp - crisp, s.contrast - contrast, s.bright - bright, s.color - color, s.warm - warm].allSatisfy { abs($0) < 0.05 } }
}
