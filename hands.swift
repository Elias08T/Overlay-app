import Vision
import CoreImage
import Foundation
import AppKit
typealias J = VNHumanHandPoseObservation.JointName
let ctx = CIContext()
func pose(_ im: CGImage, _ roi: CGRect?) -> (VNHumanHandPoseObservation, CGRect)? {
    let r = VNDetectHumanHandPoseRequest(); r.maximumHandCount = 1; if let q = roi { r.regionOfInterest = q }
    try? VNImageRequestHandler(cgImage: im, options: [:]).perform([r]); return r.results?.first.map { ($0, roi ?? CGRect(x: 0, y: 0, width: 1, height: 1)) }
}
func pt(_ r: (VNHumanHandPoseObservation, CGRect), _ j: J) -> (CGPoint, Float)? { guard let p = try? r.0.recognizedPoint(j), p.confidence > 0.05 else { return nil }; return (CGPoint(x: (r.1.minX + p.location.x * r.1.width) * 1920, y: (r.1.minY + p.location.y * r.1.height) * 1440), p.confidence) }
let size = CGSize(width: 1920, height: 1440)
/// the photo, set into a headset sized picture, a little moved and with camera noise
func scene(_ h: CGImage, _ dx: CGFloat, _ dy: CGFloat, _ seed: Int) -> CGImage {
    let c = CGContext(data: nil, width: 1920, height: 1440, bitsPerComponent: 8, bytesPerRow: 1920 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(red: 0.55, green: 0.52, blue: 0.47, alpha: 1)); c.fill(CGRect(origin: .zero, size: size))
    let k = 760 / CGFloat(max(h.width, h.height)), w = CGFloat(h.width) * k, g = CGFloat(h.height) * k
    c.interpolationQuality = .high; c.draw(h, in: CGRect(x: 900 - w / 2 + dx, y: 600 - g / 2 + dy, width: w, height: g))
    let d = c.data!.assumingMemoryBound(to: UInt8.self); var s = UInt32(truncatingIfNeeded: seed &* 7919 &+ 13)
    for i in 0..<(1920 * 1440 * 4) where i % 4 != 3 { s = s &* 1664525 &+ 1013904223; let n = Int(s >> 24) % 17 - 8; d[i] = UInt8(max(0, min(255, Int(d[i]) + n))) }
    return c.makeImage()!
}
func std(_ v: [CGFloat]) -> CGFloat { let m = v.reduce(0, +) / CGFloat(v.count); return sqrt(v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / CGFloat(v.count)) }
for f in CommandLine.arguments.dropFirst() {
    guard let n = NSImage(contentsOfFile: f), let h = n.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("bad", f); continue }
    guard let first = pose(scene(h, 0, 0, 1), nil) else { print("==", (f as NSString).lastPathComponent, "no hand"); continue }
    let js: [J] = [.wrist, .thumbTip, .indexTip, .indexMCP, .middleMCP, .littleMCP, .middleTip, .ringTip, .littleTip, .indexPIP, .thumbIP]
    var m: [J: CGPoint] = [:]; for j in js { m[j] = pt(first, j)?.0 }
    func D(_ a: J, _ b: J) -> CGFloat { guard let x = m[a], let y = m[b] else { return -1 }; return hypot(x.x - y.x, x.y - y.y) }
    let palm = max(D(.wrist, .middleMCP), D(.indexMCP, .littleMCP) * 1.35)
    print("==", (f as NSString).lastPathComponent, String(format: "gap %.2f idxReach %.2f midReach %.2f ringReach %.2f littleReach %.2f idx-wrist %.2f thumb-idxMCP %.2f conf t%.2f i%.2f", D(.thumbTip, .indexTip) / palm, D(.indexTip, .indexMCP) / palm, D(.middleTip, .middleMCP) / palm, D(.ringTip, .middleMCP) / palm, D(.littleTip, .littleMCP) / palm, D(.indexTip, .wrist) / palm, D(.thumbTip, .indexMCP) / palm, pt(first, .thumbTip)?.1 ?? 0, pt(first, .indexTip)?.1 ?? 0))
    // how much still fingers seem to shake
    for mode in ["full", "near"] {
        var tx: [J: [CGPoint]] = [:]
        for i in 0..<10 {
            let dx = CGFloat([0, 1, 2, -1, -2, 3, 0, 1, -3, 2][i]) * 1.3, dy = CGFloat([0, 2, -1, 1, -2, 0, 3, -3, 1, -1][i]) * 1.3, im = scene(h, dx, dy, i + 2)
            var roi: CGRect?
            if mode == "near" { let xs = m.values.map { $0.x }, ys = m.values.map { $0.y }, pad = palm * 0.55; let x0 = max(0, xs.min()! - pad) / 1920, y0 = max(0, ys.min()! - pad) / 1440, x1 = min(1920, xs.max()! + pad) / 1920, y1 = min(1440, ys.max()! + pad) / 1440; roi = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0) }
            guard let r = pose(im, roi) else { continue }
            for j in js { if let p = pt(r, j) { tx[j, default: []].append(CGPoint(x: p.0.x - dx, y: p.0.y - dy)) } }
        }
        func sh(_ j: J) -> String { guard let v = tx[j], v.count > 4 else { return "-" }; return String(format: "%.1f", hypot(std(v.map { $0.x }), std(v.map { $0.y }))) }
        let mid = zip(tx[.thumbTip] ?? [], tx[.indexTip] ?? []).map { CGPoint(x: ($0.x + $1.x) / 2, y: ($0.y + $1.y) / 2) }
        let kn = (0..<min(tx[.indexMCP]?.count ?? 0, tx[.middleMCP]?.count ?? 0, tx[.littleMCP]?.count ?? 0)).map { i in CGPoint(x: (tx[.indexMCP]![i].x + tx[.middleMCP]![i].x + tx[.littleMCP]![i].x) / 3, y: (tx[.indexMCP]![i].y + tx[.middleMCP]![i].y + tx[.littleMCP]![i].y) / 3) }
        print("   shake px \(mode): index \(sh(.indexTip)) thumb \(sh(.thumbTip)) wrist \(sh(.wrist)) mMCP \(sh(.middleMCP)) iMCP \(sh(.indexMCP))", mid.count > 4 ? String(format: "mid %.1f", hypot(std(mid.map { $0.x }), std(mid.map { $0.y }))) : "", kn.count > 4 ? String(format: "knuckles %.1f", hypot(std(kn.map { $0.x }), std(kn.map { $0.y }))) : "", "found", tx[.middleMCP]?.count ?? 0)
    }
}
