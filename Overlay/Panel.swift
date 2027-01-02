import UIKit
import Metal
import simd

/// A floating window. Sizes are in metres, and px says how finely it is drawn.
final class Panel {
    let id: String, title: String
    var w: Float, h: Float
    let w0: Float, h0: Float, px: Float
    var pos = V3(0, 0, -1.2), shownPos = V3(0, 0, -1.2), facing = V3(0, 0, 0)
    var scale: Float = 1, open = false, fade: Float = 0, corner: Float = 0.035
    var canvas: Canvas?, hits: [Hit] = []
    var media: MTLTexture?, mediaAspect: Float = 1.78, isMedia = false, isPlanet = false, isDock = false, fixedShape = false, fastPress = false
    var zoom: Float = 1, pan = V2(0.5, 0.5)
    /// the button that was just pressed, and how brightly it still glows
    var hitRect = CGRect.zero, flash: Float = 0
    var hover: CGRect?, hoverGlow: Float = 0, hoverRect = CGRect.zero, hot = false, barHot = false, cornerHot = false, closeHot = false, wallHot = false, cornerGlow: Float = 0, closeGlow: Float = 0
    var spin: Float = 0
    /// bars that belong to a window ride along with it. lift is the gap between them
    weak var parent: Panel?
    /// sits beside its window instead of above it
    var side = false
    var lift: Float = 0.024
    /// where it was last fixed to the room
    var pinAt: V3?
    var fling = V2(0, 0)
    /// needs drawing again. Done at most once a picture, however many things changed
    var stale = false
    /// its bar only comes out when you look for it. A tool bar is tucked away until you reach for it
    var edgeAt = -10.0, wakeAt = -10.0, openedAt = -10.0, tucked = false
    /// a small card beside your window
    var card = false
    /// a widget
    var small = false
    /// a light in your room
    var lamp = false
    /// which edge or corner your dot is on, in the window's own measure
    var gripAt = V2(1, -1)
    /// unfolding from the hello
    var unfoldAt: Double?
    /// in your hand
    var held = false
    /// a living sky behind it, and the part of the window it fills (centre and size in metres, 0 for all of it)
    var sky: V4?, skyDay: Float = 1, skyIn = V4(0, 0, 0, 0)
    /// screens can wrap around you
    var canCurve: Bool { ["web", "claude", "laptop", "film", "weather", "watch", "music", "apps"].contains(id) }
    /// a small spring when it opens
    var pop: Float = 0.86, popSpeed: Float = 0
    var paint: ((Pen) -> Void)?
    var home = V2(0, 0.05), dist: Float = 1.25
    var onOpen: (() -> Void)?, onClose: (() -> Void)?
    /// pointer inside, 0...1 from the top left; for windows that take a live pointer
    var onPointer: ((V2, Bool) -> Void)?
    var onScroll: ((V2) -> Void)?, scrollAt = V2(0.5, 0.5)
    var onTap: ((V2) -> Void)?

    init(_ id: String, _ title: String, _ w: Float, _ h: Float, px: Float = 1000) {
        self.id = id; self.title = title; self.w = w; self.h = h; w0 = w; h0 = h; self.px = px
    }
    /// the wall it is stuck to, where on that wall, and its size before
    var wall: UUID?, onWall = V3(0, 0, 0), up = V3(0, 1, 0), freeScale: Float = 1, freeDist: Float = 1.25
    /// Windows stand upright and only lean a little toward you when they're high or low
    var model: M4 { M4(at: shownPos, facing: wall == nil && parent == nil && !isDock ? V3(facing.x, shownPos.y + (facing.y - shownPos.y) * 0.45, facing.z) : facing, up: up) }
    /// the smallest it can be and still work
    var least: V2 { ["web", "claude", "laptop"].contains(id) ? V2(0.5, 0.3) : small ? V2(0.14, 0.14) : V2(0.22, 0.15) }
    func up0(_ m: M4) -> V3 { V3(m.columns.1.x, m.columns.1.y, m.columns.1.z) }
    /// has a bar to hold it by
    var barred: Bool { !isDock && parent == nil && id != "caption" && id != "banner" && id != "score" }
    var pxPerMetre: Float { px / w0 }

    func repaint(_ s: Settings) {
        stale = false; guard let c = canvas, let paint else { return }; c.fine = id == "keys" || id == "lens" || card || small || id == "home" || id == "apps" ? 1 : 0.82
        // the palm panel is always readable, whatever you did to the colors and sizes
        var s = s; if id == "center" { s.textColor = 0; s.buttonColor = 0; s.font = 0; s.buttonFill = 0; if s.accentColor == 10 { s.accentColor = 6 } }
        let pw = Int(w * pxPerMetre), ph = Int(h * pxPerMetre)
        c.draw(width: pw, height: ph) { ctx in
            let pen = Pen(ctx, CGFloat(c.width), CGFloat(c.height), s)
            paint(pen)
            self.hits = pen.hits
        }
    }
    /// the button at a spot, forgiving of a near miss
    func button(at u: V2) -> Hit? {
        guard let c = canvas, !(isMedia && (id == "web" || id == "claude")) else { return nil }   // a page is showing, so nothing drawn under it can be pressed
        let x = CGFloat(u.x) * CGFloat(c.width), y = CGFloat(u.y) * CGFloat(c.height)
        var best: Hit?, reach: CGFloat = 36
        for b in hits.reversed() {
            let dx = max(b.rect.minX - x, 0, x - b.rect.maxX), dy = max(b.rect.minY - y, 0, y - b.rect.maxY), d = (dx * dx + dy * dy).squareRoot()
            if d == 0 { return b }
            if d < reach { reach = d; best = b }
        }
        return best
    }
}
