import UIKit

/// Small pictures for the cards, drawn once and kept.
@MainActor enum Art {
    private static var kept: [String: UIImage] = [:]
    static func image(_ name: String) -> UIImage? {
        if let i = kept[name] { return i }
        let w = 640, h = 400
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1); draw(name, c, CGFloat(w), CGFloat(h))
        guard let g = c.makeImage() else { return nil }
        let i = UIImage(cgImage: g); kept[name] = i; return i
    }
    private static func col(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { RGB(hex: h).ui(a).cgColor }
    private static func fade(_ c: CGContext, _ r: CGRect, _ k: [CGColor]) {
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: k as CFArray, locations: nil) else { return }
        c.saveGState(); c.clip(to: r); c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); c.restoreGState()
    }
    private static func glow(_ c: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ h: UInt32, _ a: CGFloat) {
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [col(h, a), col(h, 0)] as CFArray, locations: nil) else { return }
        c.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
    }
    private static func hills(_ c: CGContext, _ w: CGFloat, _ base: CGFloat, _ tall: CGFloat, _ k: CGFloat, _ color: UInt32, _ down: CGFloat) {
        c.setFillColor(col(color)); c.move(to: CGPoint(x: 0, y: down))
        for i in 0...64 { let x = CGFloat(i) / 64, y = sin(x * 5.2 + k) * 0.5 + sin(x * 11.7 + k * 2.3) * 0.3 + sin(x * 27 + k) * 0.1; c.addLine(to: CGPoint(x: x * w, y: base - tall * (0.55 + 0.5 * y))) }
        c.addLine(to: CGPoint(x: w, y: down)); c.closePath(); c.fillPath()
    }
    private static func stars(_ c: CGContext, _ w: CGFloat, _ h: CGFloat, _ n: Int) {
        var s: UInt64 = 11; func r() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 10000) / 10000 }
        for _ in 0..<n { let z = 0.7 + r() * r() * 2.4; c.setFillColor(UIColor(white: 1, alpha: 0.25 + r() * 0.75).cgColor); c.fillEllipse(in: CGRect(x: r() * w, y: r() * h, width: z, height: z)) }
    }
    private static func draw(_ n: String, _ c: CGContext, _ w: CGFloat, _ h: CGFloat) {
        let all = CGRect(x: 0, y: 0, width: w, height: h)
        switch n {
        case "Theater":
            fade(c, all, [col(0x120f16), col(0x1d1620), col(0x0c0a0e)]); glow(c, w / 2, h * 0.4, w * 0.55, 0x8a6cff, 0.55)
            let s = CGRect(x: w * 0.2, y: h * 0.16, width: w * 0.6, height: h * 0.42); fade(c, s, [col(0x3b2a86), col(0xd0628a), col(0xffb070)]); c.saveGState(); c.clip(to: s); hills(c, w, s.maxY, 70, 1.2, 0x1a1236, s.maxY); c.restoreGState()
            c.saveGState(); c.setAlpha(0.22); fade(c, CGRect(x: w * 0.2, y: h * 0.66, width: w * 0.6, height: h * 0.2), [col(0xffb070), col(0x3b2a86, 0)]); c.restoreGState()
            c.setFillColor(col(0x08070a)); for i in 0..<7 { c.fillEllipse(in: CGRect(x: w * (0.06 + CGFloat(i) * 0.13), y: h * 0.84, width: w * 0.1, height: h * 0.3)) }
        case "Night lake":
            fade(c, all, [col(0x0b1230), col(0x24406a), col(0x7d86a8)]); stars(c, w, h * 0.4, 130); glow(c, w * 0.7, h * 0.24, 150, 0xe8f0ff, 0.5); c.setFillColor(col(0xf4f6ff)); c.fillEllipse(in: CGRect(x: w * 0.7 - 24, y: h * 0.24 - 24, width: 48, height: 48))
            hills(c, w, h * 0.62, 130, 0.4, 0x2b4066, h * 0.62); hills(c, w, h * 0.63, 74, 2.1, 0x101d36, h * 0.63)
            fade(c, CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.38), [col(0x3a5078), col(0x0a1226)]); for i in 0..<12 { let y = h * 0.64 + CGFloat(i) * 11; c.setFillColor(UIColor(white: 1, alpha: 0.28 - CGFloat(i) * 0.02).cgColor); let q = 46 + CGFloat((i * 37) % 50); c.fillEllipse(in: CGRect(x: w * 0.7 - q / 2, y: y, width: q, height: 3)) }
        case "Stars":
            fade(c, all, [col(0x05060f), col(0x12142e), col(0x07060f)]); glow(c, w * 0.3, h * 0.35, 260, 0x5a4cff, 0.35); glow(c, w * 0.55, h * 0.6, 240, 0xff6fa0, 0.16); stars(c, w, h, 420)
            let q = CGRect(x: w * 0.6, y: h * 0.3, width: 190, height: 190); c.saveGState(); c.addEllipse(in: q); c.clip(); fade(c, q, [col(0xffd9a8), col(0xc27a5a), col(0x3a1d3a)]); glow(c, q.maxX, q.maxY, 190, 0x05060f, 0.95); c.restoreGState()
        case "My room":
            fade(c, all, [col(0xe9d3b6), col(0xc79b72), col(0x7a5238)]); let g = CGRect(x: w * 0.1, y: h * 0.12, width: w * 0.34, height: h * 0.46); fade(c, g, [col(0xbfe0ff), col(0xfff1d8)]); c.setStrokeColor(col(0xfff8ec)); c.setLineWidth(9); c.stroke(g); c.move(to: CGPoint(x: g.midX, y: g.minY)); c.addLine(to: CGPoint(x: g.midX, y: g.maxY)); c.strokePath()
            glow(c, w * 0.76, h * 0.32, 210, 0xffe2a6, 0.9); c.setFillColor(col(0xfff3d6)); c.move(to: CGPoint(x: w * 0.7, y: h * 0.4)); c.addLine(to: CGPoint(x: w * 0.73, y: h * 0.24)); c.addLine(to: CGPoint(x: w * 0.79, y: h * 0.24)); c.addLine(to: CGPoint(x: w * 0.82, y: h * 0.4)); c.closePath(); c.fillPath(); c.setFillColor(col(0x4a3324)); c.fill([CGRect(x: w * 0.755, y: h * 0.4, width: 7, height: h * 0.3)]); c.fill([CGRect(x: 0, y: h * 0.7, width: w, height: h * 0.3)])
        case "Morning":
            fade(c, all, [col(0x3a4f8a), col(0xd98fa0), col(0xffd2a0)]); glow(c, w * 0.5, h * 0.56, 230, 0xfff0c8, 0.9); hills(c, w, h * 0.72, 150, 0.9, 0x6a5a8c, h); hills(c, w, h * 0.84, 120, 2.6, 0x3d3a66, h); hills(c, w, h, 110, 4.2, 0x1c1d3c, h)
        default: break
        }
    }
}
extension Pen {
    /// a picture that fills a rounded card, darker toward the bottom so words on it stay readable
    @MainActor func photo(_ r: CGRect, _ k: CGFloat, _ i: UIImage?, shade: CGFloat = 0.55) {
        guard let i, i.size.width > 0 else { card(r, k); return }
        let p = rounded(r, k), s = Swift.max(r.width / i.size.width, r.height / i.size.height), w = i.size.width * s, h = i.size.height * s
        c.saveGState(); p.addClip(); i.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: shade).cgColor] as CFArray, locations: [0, 1]) { c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.midY - r.height * 0.1), end: CGPoint(x: r.midX, y: r.maxY), options: []) }
        c.restoreGState(); UIColor(white: 1, alpha: 0.3).setStroke(); p.lineWidth = 1.6; p.stroke()
    }
    /// a card in two colors with a soft light in the corner
    func glowCard(_ r: CGRect, _ k: CGFloat, _ a: RGB, _ b: RGB) {
        let p = rounded(r, k), sp = CGColorSpaceCreateDeviceRGB(); c.saveGState(); p.addClip()
        if let g = CGGradient(colorsSpace: sp, colors: [a.ui(0.92).cgColor, b.ui(0.92).cgColor] as CFArray, locations: [0, 1]) { c.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.maxX, y: r.maxY), options: []) }
        if let g = CGGradient(colorsSpace: sp, colors: [UIColor(white: 1, alpha: 0.34).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1]) { c.drawRadialGradient(g, startCenter: CGPoint(x: r.minX + r.width * 0.2, y: r.minY), startRadius: 0, endCenter: CGPoint(x: r.minX + r.width * 0.2, y: r.minY), endRadius: r.width * 0.8, options: []) }
        c.restoreGState(); UIColor(white: 1, alpha: 0.35).setStroke(); p.lineWidth = 1.6; p.stroke()
    }
}
