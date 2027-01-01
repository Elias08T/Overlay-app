import Foundation
import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>
typealias M4 = simd_float4x4

func clamp(_ v: Float, _ a: Float, _ b: Float) -> Float { min(b, max(a, v)) }
func wrap(_ a: Float) -> Float { atan2f(sinf(a), cosf(a)) }
/// yaw and pitch of a direction. Straight ahead is 0, 0. Left and up are positive.
func angles(_ d: V3) -> (yaw: Float, pitch: Float) { (atan2f(-d.x, -d.z), asinf(clamp(d.y, -1, 1))) }
func direction(_ yaw: Float, _ pitch: Float) -> V3 { V3(-sinf(yaw) * cosf(pitch), sinf(pitch), -cosf(yaw) * cosf(pitch)) }

extension simd_float4x4 {
    init(at p: V3) { self.init(V4(1, 0, 0, 0), V4(0, 1, 0, 0), V4(0, 0, 1, 0), V4(p.x, p.y, p.z, 1)) }
    init(yaw a: Float) { let c = cosf(a), s = sinf(a); self.init(V4(c, 0, -s, 0), V4(0, 1, 0, 0), V4(s, 0, c, 0), V4(0, 0, 0, 1)) }
    init(scale s: Float) { self.init(V4(s, 0, 0, 0), V4(0, s, 0, 0), V4(0, 0, s, 0), V4(0, 0, 0, 1)) }
    /// something at p that looks at the eye
    init(at p: V3, facing eye: V3, up: V3 = V3(0, 1, 0)) {
        var z = eye - p; let l = simd_length(z); z = l > 1e-4 ? z / l : V3(0, 0, 1)
        var x = simd_cross(up, z); let m = simd_length(x); x = m > 1e-4 ? x / m : V3(1, 0, 0)
        let y = simd_cross(z, x)
        self.init(V4(x.x, x.y, x.z, 0), V4(y.x, y.y, y.z, 0), V4(z.x, z.y, z.z, 0), V4(p.x, p.y, p.z, 1))
    }
    var position: V3 { V3(columns.3.x, columns.3.y, columns.3.z) }
    func turn(_ d: V3) -> V3 { let r = self * V4(d.x, d.y, d.z, 0); return V3(r.x, r.y, r.z) }
    func move(_ p: V3) -> V3 { let r = self * V4(p.x, p.y, p.z, 1); return V3(r.x, r.y, r.z) }
    var forward: V3 { turn(V3(0, 0, -1)) }
    /// only the turn about the vertical and the place, with any tilt removed
    var level: simd_float4x4 { simd_float4x4(at: position) * simd_float4x4(yaw: angles(forward).yaw) }
}
