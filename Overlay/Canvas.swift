import UIKit
import Metal

/// A drawing surface whose pixels go straight to the graphics chip. Coordinates start at the top left, in pixels.
final class Canvas {
    private(set) var width = 0, height = 0
    private var ctx: CGContext?
    private(set) var texture: MTLTexture?
    private let device: MTLDevice, queue: MTLCommandQueue

    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue }

    func draw(width w: Int, height h: Int, _ body: (CGContext) -> Void) {
        let w = max(8, min(w, 3000)), h = max(8, min(h, 3000))
        if w != width || h != height || ctx == nil {
            width = w; height = h
            let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true)
            d.usage = .shaderRead
            texture = device.makeTexture(descriptor: d)
        }
        guard let c = ctx, let t = texture, let data = c.data else { return }
        c.saveGState()
        c.clear(CGRect(x: 0, y: 0, width: w, height: h))
        c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(c)
        body(c)
        UIGraphicsPopContext()
        c.restoreGState()
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w * 4)
        if t.mipmapLevelCount > 1, let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() {
            e.generateMipmaps(for: t); e.endEncoding(); b.commit()
        }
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
        var f = font(size, weight), wd = width(t, f)
        if let m = max, wd > m { f = font(size * Swift.max(0.55, m / wd), weight); wd = width(t, f) }
        let px = align == 1 ? x - wd / 2 : align == 2 ? x - wd : x
        (t as NSString).draw(at: CGPoint(x: px, y: y - f.lineHeight / 2), withAttributes: [.font: f, .foregroundColor: color ?? ink])
    }

    func rounded(_ r: CGRect, _ k: CGFloat) -> UIBezierPath { UIBezierPath(roundedRect: r, cornerRadius: Swift.min(k, Swift.min(r.width, r.height) / 2)) }

    /// A button in your color, shape and fill.
    func button(_ r: CGRect, _ t: String, on: Bool = false, size: CGFloat = 36, symbol: String? = nil, repeats: Bool = false, radius: CGFloat? = nil, _ action: @escaping () -> Void) {
        let col = Palette.at(s.buttonColor)
        let corners: [CGFloat] = [r.height / 2, r.height * 0.26, 4]
        let k: CGFloat = radius ?? corners[Swift.min(Swift.max(s.buttonShape, 0), 2)]
        let p = rounded(r.insetBy(dx: 1.5, dy: 1.5), k)
        // thin line, soft fill, or solid
        let fills: [CGFloat] = [0.07, 0.2, 0.85]
        let base: CGFloat = fills[Swift.min(Swift.max(s.buttonFill, 0), 2)]
        col.ui(on ? Swift.max(0.36, base) : base).setFill(); p.fill()
        col.ui(on ? 0.9 : s.buttonFill == 0 ? 0.24 : 0.1).setStroke(); p.lineWidth = on ? 2.5 : 1.5; p.stroke()
        if s.buttonFill < 2, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 1, alpha: 0.13).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1]) {
            c.saveGState(); p.addClip(); c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.midY), options: []); c.restoreGState()
        }
        let solid = s.buttonFill == 2, light = (col.r + col.g + col.b) > 1.5
        let tc: UIColor = solid ? (light ? UIColor(white: 0.08, alpha: 1) : .white) : (on ? ink : Palette.at(s.textColor).ui(0.9))
        if let n = symbol { self.symbol(n, r.midX, r.midY, size, tc) } else { text(t, r.midX, r.midY, size, on ? .semibold : .regular, tc, align: 1, max: r.width - 14) }
        hits.append(Hit(rect: r.insetBy(dx: -4, dy: -4), repeats: repeats, action: action))
    }

    func symbol(_ n: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: UIColor, weight: UIImage.SymbolWeight = .light) {
        let cfg = UIImage.SymbolConfiguration(pointSize: size, weight: weight)
        guard let i = UIImage(systemName: n, withConfiguration: cfg)?.withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        i.draw(in: CGRect(x: x - i.size.width / 2, y: y - i.size.height / 2, width: i.size.width, height: i.size.height))
    }

    func slider(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ v: CGFloat) {
        let v = Swift.min(1, Swift.max(0, v))
        ink.withAlphaComponent(0.22).setFill(); rounded(CGRect(x: x, y: y - 2, width: width, height: 4), 2).fill()
        accent.setFill(); rounded(CGRect(x: x, y: y - 2, width: Swift.max(4, width * v), height: 4), 2).fill()
        ink.setFill(); UIBezierPath(ovalIn: CGRect(x: x + width * v - 11, y: y - 11, width: 22, height: 22)).fill()
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UIColor) { c.setFill(); UIBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill() }
}
