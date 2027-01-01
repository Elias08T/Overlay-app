import Metal
import simd
import Foundation

/// A 3D print file, in true size. STL files are in millimetres with Z up, the way slicers read them.
struct Solid { var name: String, buffer: MTLBuffer, count: Int, size: V3 /* metres, y up */ }

enum SolidReader {
    static func read(_ u: URL, _ device: MTLDevice) -> Solid? {
        guard let d = try? Data(contentsOf: u, options: .mappedIfSafe), d.count > 84 else { return nil }
        var v: [V3] = []
        let n = d.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 80, as: UInt32.self))) }
        if n > 0, n <= 1_200_000, d.count >= 84 + n * 50 {
            v.reserveCapacity(n * 3)
            d.withUnsafeBytes { b in
                for i in 0..<n { for k in 0..<3 {
                    let o = 84 + i * 50 + 12 + k * 12
                    func f(_ j: Int) -> Float { Float(bitPattern: UInt32(littleEndian: b.loadUnaligned(fromByteOffset: o + j * 4, as: UInt32.self))) }
                    v.append(V3(f(0), f(1), f(2)))
                } }
            }
        } else if d.count < 120_000_000, let t = String(data: d, encoding: .utf8), t.hasPrefix("solid") {
            for l in t.split(whereSeparator: \.isNewline) {
                let w = l.split(separator: " ", omittingEmptySubsequences: true)
                if w.count == 4, w[0] == "vertex", let x = Float(w[1]), let y = Float(w[2]), let z = Float(w[3]) { v.append(V3(x, y, z)) }
            }
        }
        let all = v.count / 3 * 3; guard all >= 3, !v.contains(where: { !$0.x.isFinite || !$0.y.isFinite || !$0.z.isFinite }) else { return nil }
        // millimetres, z up, to metres, y up
        var lo = V3(repeating: .infinity), hi = V3(repeating: -.infinity)
        for i in 0..<all { let p = V3(v[i].x, v[i].z, -v[i].y) / 1000; v[i] = p; lo = simd_min(lo, p); hi = simd_max(hi, p) }
        let mid = (lo + hi) / 2
        guard let b = device.makeBuffer(length: all * 2 * MemoryLayout<V4>.stride, options: []) else { return nil }
        let out = b.contents().bindMemory(to: V4.self, capacity: all * 2)
        for t in stride(from: 0, to: all, by: 3) {
            let a = v[t] - mid, c = v[t + 1] - mid, e = v[t + 2] - mid, x = simd_cross(c - a, e - a), l = simd_length(x), m = l > 0 ? x / l : V3(0, 1, 0)
            for (k, p) in [a, c, e].enumerated() { out[(t + k) * 2] = V4(p.x, p.y, p.z, 1); out[(t + k) * 2 + 1] = V4(m.x, m.y, m.z, 0) }
        }
        return Solid(name: u.deletingPathExtension().lastPathComponent, buffer: b, count: all, size: hi - lo)
    }
}
