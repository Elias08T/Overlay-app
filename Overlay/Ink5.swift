import Foundation
import Metal
import simd

/// "hello" in one line of handwriting, drawn for Overlay. It becomes a picture that knows, at every spot, how near the pen came and when.
enum Ink5 {
    static let w = 1280, h = 620
    private static let knots: [(Float, Float)] = [(-0.35, 0.02), (0, 0.22), (0.42, 0.78), (0.80, 1.55), (0.90, 2.12), (0.72, 2.36), (0.53, 2.05), (0.45, 1.3), (0.42, 0.55), (0.41, 0.02), (0.50, 0.52), (0.72, 0.92), (0.98, 0.93), (1.08, 0.62), (1.06, 0.24), (1.20, 0.02), (1.45, 0.12),
        (1.78, 0.42), (2.02, 0.72), (1.96, 0.97), (1.74, 0.96), (1.60, 0.62), (1.66, 0.20), (1.92, 0.01), (2.22, 0.16), (2.58, 0.72), (2.90, 1.55), (2.95, 2.12), (2.77, 2.36), (2.59, 2.02), (2.52, 1.2), (2.53, 0.42), (2.68, 0.03), (2.95, 0.14),
        (3.32, 0.72), (3.64, 1.55), (3.69, 2.12), (3.51, 2.36), (3.33, 2.02), (3.26, 1.2), (3.27, 0.42), (3.42, 0.03), (3.66, 0.10), (3.92, 0.42), (4.14, 0.84), (4.46, 0.98), (4.76, 0.76), (4.78, 0.32), (4.48, 0.01), (4.15, 0.11), (4.02, 0.48), (4.18, 0.86), (4.50, 0.99), (4.86, 0.90), (5.30, 0.98)]
    /// the line itself, in dots of the picture
    static let line: [V2] = {
        let k = knots.map { V2($0.0, $0.1) }; var o: [V2] = []
        for i in 0..<(k.count - 1) {
            let a = k[max(0, i - 1)], b = k[i], c = k[i + 1], d = k[min(k.count - 1, i + 2)], m = (c - a) * 0.5, n = (d - b) * 0.5
            for j in 0..<14 { let t = Float(j) / 14, t2 = t * t, t3 = t2 * t; let p = b * (2 * t3 - 3 * t2 + 1) + m * (t3 - 2 * t2 + t), q = c * (3 * t2 - 2 * t3) + n * (t3 - t2); o.append(p + q) }
        }
        o.append(k[k.count - 1])
        for _ in 0..<26 { var s = o; for i in 1..<(o.count - 1) { s[i] = o[i] * 0.5 + (o[i - 1] + o[i + 1]) * 0.25 }; o = s }
        let z: Float = 205, x0 = (Float(w) - 4.95 * z) / 2
        return o.map { V2(($0.x + $0.y * 0.07) * z + x0, Float(h) - 70 - $0.y * z) }
    }()
    /// how far along the pen is at each point, 0 to 1
    private static let far: [Float] = { var s: Float = 0, o: [Float] = [0]; for i in 1..<line.count { s += simd_length(line[i] - line[i - 1]); o.append(s) }; return o.map { $0 / s } }()
    /// where the pen is across the picture, 0 to 1
    static func x(_ t: Float) -> Float { let i = far.firstIndex { $0 >= t } ?? far.count - 1; return line[i].x / Float(w) }
    static func dots() -> [Float] {
        let R: Float = 17, reach = R * 2; var v = [Float](repeating: 0, count: w * h * 4); for i in 0..<(w * h) { v[i * 4 + 1] = -1; v[i * 4 + 3] = -1 }
        for i in 1..<line.count {
            let a = line[i - 1], b = line[i], d = b - a, l = max(1e-6, d.x * d.x + d.y * d.y)
            let x0 = max(0, Int(min(a.x, b.x) - reach)), x1 = min(w - 1, Int(max(a.x, b.x) + reach)), y0 = max(0, Int(min(a.y, b.y) - reach)), y1 = min(h - 1, Int(max(a.y, b.y) + reach)); if x0 > x1 || y0 > y1 { continue }
            for y in y0...y1 { for x in x0...x1 {
                let p = V2(Float(x), Float(y)) - a, t = clamp((p.x * d.x + p.y * d.y) / l, 0, 1), q = p - d * t, near = 1 - (q.x * q.x + q.y * q.y).squareRoot() / reach; if near <= 0 { continue }
                let n = (y * w + x) * 4, at = far[i - 1] + (far[i] - far[i - 1]) * t
                // the first time the pen passes goes in one layer, any later pass in the other, so crossings write themselves in order
                if v[n + 1] < 0 || at - v[n + 1] < 0.03 { if near > v[n] { v[n] = near; v[n + 1] = at } } else if near > v[n + 2] { v[n + 2] = near; v[n + 3] = at }
            } }
        }
        return v
    }
    static func texture(_ g: MTLDevice) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false); d.usage = .shaderRead
        guard let t = g.makeTexture(descriptor: d) else { return nil }
        let half = dots().map { Ink5.half(max(0, $0)) }
        half.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: w * 8) }
        return t
    }
    /// a number from 0 up, packed into 16 bits
    static func half(_ f: Float) -> UInt16 { let b = f.bitPattern, e = Int((b >> 23) & 255) - 112; if e <= 0 { return 0 }; return UInt16(min(31, e)) << 10 | UInt16((b >> 13) & 1023) }
}
