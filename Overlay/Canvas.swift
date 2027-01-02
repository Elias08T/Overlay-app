import UIKit
import Metal

/// A drawing surface whose pixels go straight to the graphics chip. Coordinates start at the top left, in pixels.
final class Canvas {
    private(set) var width = 0, height = 0
    private var ctx: CGContext?
    /// the finished picture. The next one is drawn into a spare, so you never see one half done
    var texture: MTLTexture? { two.isEmpty ? nil : two[turn] }
    private var two: [MTLTexture] = [], turn = 0, k: CGFloat = 1
    /// how finely it's drawn, as a share of its own size. Windows cover far fewer dots on the phone than they're drawn with
    var fine: CGFloat = 1
    private let device: MTLDevice, queue: MTLCommandQueue

    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue }

    func draw(width w: Int, height h: Int, _ body: (CGContext) -> Void) {
        let w = max(8, min(w, 3000)), h = max(8, min(h, 3000))
        let k = fine, pw = max(8, Int((CGFloat(w) * k).rounded())), ph = max(8, Int((CGFloat(h) * k).rounded()))
        if w != width || h != height || ctx == nil || k != self.k {
            width = w; height = h; self.k = k; turn = 0
            let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: pw * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: pw, height: ph, mipmapped: true)
            d.usage = .shaderRead
            two = (0..<2).compactMap { _ in device.makeTexture(descriptor: d) }
        }
        guard let c = ctx, two.count == 2, let data = c.data else { return }; let t = two[1 - turn]
        c.saveGState()
        c.clear(CGRect(x: 0, y: 0, width: pw, height: ph))
        c.translateBy(x: 0, y: CGFloat(ph)); c.scaleBy(x: k, y: -k)
        UIGraphicsPushContext(c)
        body(c)
        UIGraphicsPopContext()
        c.restoreGState()
        t.replace(region: MTLRegionMake2D(0, 0, pw, ph), mipmapLevel: 0, withBytes: data, bytesPerRow: pw * 4)
        if t.mipmapLevelCount > 1, let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() {
            e.generateMipmaps(for: t); e.endEncoding(); b.commit()
        }
        turn = 1 - turn
    }
}

/// slide is for things you drag: it gets how far you moved, as a share of the button's size
struct Hit { let rect: CGRect; let repeats: Bool; let action: () -> Void; var slide: ((V2) -> Void)? = nil }

/// Drawing tools that follow your settings, and remember where the buttons are.
final class Pen {
    let c: CGContext, w: CGFloat, h: CGFloat, s: Settings
    var hits: [Hit] = []
    init(_ c: CGContext, _ w: CGFloat, _ h: CGFloat, _ s: Settings) { self.c = c; self.w = w; self.h = h; self.s = s }

    var ink: UIColor { Palette.at(s.textColor).ui(0.96) }
    var soft: UIColor { Palette.at(s.textColor).ui(0.66) }
    var accent: UIColor { Palette.at(s.accentColor).ui() }

    func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let designs: [UIFontDescriptor.SystemDesign] = [.default, .rounded, .serif, .monospaced]
        guard s.font > 0, s.font < designs.count, let d = base.fontDescriptor.withDesign(designs[s.font]) else { return base }
        return UIFont(descriptor: d, size: size)
    }

    func width(_ t: String, _ f: UIFont) -> CGFloat { (t as NSString).size(withAttributes: [.font: f]).width }

    /// y is the middle of the line. align: 0 left, 1 centre, 2 right
    func text(_ t: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: UIFont.Weight = .regular, _ color: UIColor? = nil, align: Int = 0, max: CGFloat? = nil) {
        var t = t, f = font(size, weight), wd = width(t, f)
        // a little smaller if it nearly fits. Past that it's cut with dots, so words never run under a button or get too small to read
        if let m = max, wd > m { f = font(size * Swift.max(0.8, m / wd), weight); wd = width(t, f); if wd > m + 1 { while t.count > 1, width(t + "…", f) > m { t.removeLast() }; t = t.trimmingCharacters(in: .whitespaces) + "…"; wd = width(t, f) } }
        let px = align == 1 ? x - wd / 2 : align == 2 ? x - wd : x
        (t as NSString).draw(at: CGPoint(x: px, y: y - f.lineHeight / 2), withAttributes: [.font: f, .foregroundColor: color ?? ink])
    }

    func rounded(_ r: CGRect, _ k: CGFloat) -> UIBezierPath { UIBezierPath(roundedRect: r, cornerRadius: Swift.min(k, Swift.min(r.width, r.height) / 2)) }

    private func fade(_ r: CGRect, _ a: UIColor, _ b: UIColor) {
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [a.cgColor, b.cgColor] as CFArray, locations: [0, 1]) else { return }
        c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [])
    }
    /// A sheet lying on the window, to group things. No outline: a touch more light at the top than the bottom is enough to lift it
    func card(_ r: CGRect, _ k: CGFloat, _ strong: CGFloat = 1) { let p = rounded(r, k), col = Palette.at(s.buttonColor); c.saveGState(); p.addClip(); fade(r, col.ui(0.15 * strong), col.ui(0.075 * strong)); c.restoreGState() }

    /// A button made of light: clear in the middle, with color gathering at its edge the way a hologram shifts
    func holo(_ r: CGRect, _ a: RGB, _ turn: CGFloat) {
        let p = UIBezierPath(ovalIn: r), k = { (q: CGFloat) -> UIColor in let h = (turn + q) * 2 * .pi; return UIColor(red: 0.72 + 0.28 * cos(h), green: 0.76 + 0.22 * cos(h - 2.1), blue: 0.86 + 0.14 * cos(h - 4.2), alpha: 1) }
        c.saveGState(); p.addClip(); fade(r, a.ui(0.34), k(0.3).withAlphaComponent(0.1))
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [a.ui(0).cgColor, a.ui(0.06).cgColor, k(0.12).withAlphaComponent(0.55).cgColor] as CFArray, locations: [0, 0.62, 1]) { let o = CGPoint(x: r.midX, y: r.midY); c.drawRadialGradient(g, startCenter: o, startRadius: 0, endCenter: o, endRadius: r.width / 2, options: []) }
        c.restoreGState(); k(0).withAlphaComponent(0.85).setStroke(); let o = UIBezierPath(ovalIn: r.insetBy(dx: 1.5, dy: 1.5)); o.lineWidth = 3; o.stroke(); k(0.4).withAlphaComponent(0.35).setStroke(); let i = UIBezierPath(ovalIn: r.insetBy(dx: 9, dy: 9)); i.lineWidth = 1.5; i.stroke()
    }
    /// a round app icon, lit from above
    func orb(_ r: CGRect, _ a: RGB, _ b: RGB) {
        let p = UIBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1))
        b.ui(1).setFill(); p.fill()
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [a.ui().cgColor, b.ui().cgColor] as CFArray, locations: [0, 1]) { c.saveGState(); p.addClip(); c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: []); c.restoreGState() }
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 1, alpha: 0.34).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1]) { c.saveGState(); p.addClip(); let o = CGPoint(x: r.midX - r.width * 0.12, y: r.minY + r.height * 0.06); c.drawRadialGradient(g, startCenter: o, startRadius: 0, endCenter: o, endRadius: r.width * 0.75, options: []); c.restoreGState() }
    }
    /// A button in your color, shape and fill.
    func button(_ r: CGRect, _ t: String, on: Bool = false, size: CGFloat = 36, symbol: String? = nil, repeats: Bool = false, radius: CGFloat? = nil, _ action: @escaping () -> Void) {
        let col = Palette.at(s.buttonColor)
        let corners: [CGFloat] = [r.height / 2, r.height * 0.26, 4]
        let k: CGFloat = radius ?? corners[Swift.min(Swift.max(s.buttonShape, 0), 2)]
        let p = rounded(r, k)
        // what's on is a bright pill with dark writing, so you see it at a glance. The rest is a quiet shape with no outline
        let fills: [CGFloat] = [0.12, 0.24, 0.85], base: CGFloat = fills[Swift.min(Swift.max(s.buttonFill, 0), 2)], light = (col.r + col.g + col.b) > 1.5
        col.ui(on ? 0.93 : base).setFill(); p.fill()
        let bright = (on || s.buttonFill == 2), tc: UIColor = bright ? (light ? UIColor(white: 0.1, alpha: 1) : .white) : Palette.at(s.textColor).ui(0.94)
        if let n = symbol { self.symbol(n, r.midX, r.midY, size, tc) } else { text(t, r.midX, r.midY, size, on ? .semibold : .medium, tc, align: 1, max: r.width - 20) }
        hits.append(Hit(rect: r.insetBy(dx: -4, dy: -4), repeats: repeats, action: action))
    }

    func symbol(_ n: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: UIColor, weight: UIImage.SymbolWeight = .light) {
        let cfg = UIImage.SymbolConfiguration(pointSize: size, weight: weight)
        guard let i = UIImage(systemName: n, withConfiguration: cfg)?.withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        i.draw(in: CGRect(x: x - i.size.width / 2, y: y - i.size.height / 2, width: i.size.width, height: i.size.height))
    }

    func slider(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ v: CGFloat) {
        let v = Swift.min(1, Swift.max(0, v))
        ink.withAlphaComponent(0.16).setFill(); rounded(CGRect(x: x, y: y - 7, width: width, height: 14), 7).fill()
        ink.setFill(); rounded(CGRect(x: x, y: y - 7, width: Swift.max(14, width * v), height: 14), 7).fill()
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UIColor) { c.setFill(); UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill() }
}
