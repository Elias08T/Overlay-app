import Vision
import CoreImage
import Foundation
typealias J = VNHumanHandPoseObservation.JointName
func run(_ u: URL, _ roi: CGRect?, _ crop: CGRect?) -> [[J: CGPoint]] {
    var im = CIImage(contentsOf: u)!
    let W = im.extent.width, H = im.extent.height
    if let c = crop { im = im.cropped(to: CGRect(x: c.minX * W, y: c.minY * H, width: c.width * W, height: c.height * H)) }
    let r = VNDetectHumanHandPoseRequest(); r.maximumHandCount = 2; if let q = roi { r.regionOfInterest = q }
    let t = Date()
    do { try VNImageRequestHandler(ciImage: im, options: [:]).perform([r]) } catch { print("ERR", error); return [] }
    let ms = Date().timeIntervalSince(t) * 1000
    return (r.results ?? []).map { o in
        let all = try! o.recognizedPoints(.all); var d: [J: CGPoint] = [:]
        for (k, v) in all where v.confidence > 0.1 { d[k] = v.location }
        func c(_ j: J) -> String { all[j].map { String(format: "%.3f,%.3f(%.2f)", $0.location.x, $0.location.y, $0.confidence) } ?? "-" }
        print(String(format: "   %.0fms", ms), o.chirality == .left ? "L" : o.chirality == .right ? "R" : "?", "wrist", c(.wrist), "thumb", c(.thumbTip), "index", c(.indexTip), "mMCP", c(.middleMCP))
        let a = W / H; func dist(_ p: J, _ q: J) -> CGFloat { guard let x = d[p], let y = d[q] else { return -1 }; return hypot((x.x - y.x) * a, x.y - y.y) }
        print(String(format: "      pinch/palm %.3f  pinch/indexMCP-littleMCP %.3f  index seg sum %.3f", dist(.thumbTip, .indexTip) / dist(.wrist, .middleMCP), dist(.thumbTip, .indexTip) / dist(.indexMCP, .littleMCP), (dist(.indexMCP, .indexPIP) + dist(.indexPIP, .indexDIP) + dist(.indexDIP, .indexTip)) / dist(.wrist, .middleMCP)))
        return d
    }
}
for f in CommandLine.arguments.dropFirst() {
    let u = URL(fileURLWithPath: f); guard let im = CIImage(contentsOf: u) else { print("bad", f); continue }
    print("==", u.lastPathComponent, im.extent.size)
    let full = run(u, nil, nil)
    if let h = full.first, let xs = Optional(h.values.map { $0.x }), let ys = Optional(h.values.map { $0.y }), xs.count > 5 {
        let m: CGFloat = 0.08, x0 = max(0, xs.min()! - m), y0 = max(0, ys.min()! - m), x1 = min(1, xs.max()! + m), y1 = min(1, ys.max()! + m), b = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        print("  box", b); print("  ROI:"); let r = run(u, b, nil); print("  crop:"); _ = run(u, nil, b)
        if let q = r.first?[.wrist], let w = h[.wrist] { print(String(format: "  wrist full %.3f,%.3f  roi raw %.3f,%.3f  roi mapped %.3f,%.3f", w.x, w.y, q.x, q.y, b.minX + q.x * b.width, b.minY + q.y * b.height)) }
    }
}
