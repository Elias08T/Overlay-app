import UIKit
import Vision
import simd

/// Two quiet things: a small piece of glass up high that only shows when something is going on, and windows that clear when a person or your dog is behind them.
extension Stage {
    func buildIsland() {
        let p = Panel("island", "Live", 0.3, 0.052, px: 900); p.home = V2(0, 0.42); p.dist = 1.15; p.corner = 0.026; p.fixedShape = true; add(p) { [weak self] p in self?.drawIsland(p) }
        p.onTap = { [weak self] _ in guard let self, let q = self.live() else { return }; if q.opens == "" { self.restFrom = CACurrentMediaTime(); self.show("island", false) } else { self.openApp(q.opens) } }
    }
    /// what matters most right now
    private func live() -> (symbol: String, text: String, side: String, opens: String)? {
        let now = CACurrentMediaTime(), b = UIDevice.current.batteryLevel
        if let e = timerEnds { let l = Int(ceil(max(0, e - now))); return ("timer", "Timer", String(format: "%d:%02d", l / 60, l % 60), "clock") }
        if b > 0, b <= 0.1 { return ("battery.0percent", "Battery low", "\(Int(b * 100))%", "center") }
        if ProcessInfo.processInfo.thermalState == .serious || ProcessInfo.processInfo.thermalState == .critical { return ("thermometer.medium", "Phone is warm", "Let it rest", "") }
        if now - restFrom > 1800, now - restFrom < 1860 { return ("eye", "Half an hour in", "Rest your eyes", "") }
        if tunes.playing, !tunes.title.isEmpty, by["music"]?.open != true { return ("waveform", tunes.title, tunes.by, "music") }
        return nil
    }
    private func drawIsland(_ p: Pen) {
        guard let q = live() else { return }; let m = p.h / 2
        p.symbol(q.symbol, 74, m, 52, p.accent, weight: .semibold); let w = min(330, p.width(q.side, p.font(42, .regular))); p.text(q.text, 130, m, 44, .semibold, max: p.w - 230 - w); p.text(q.side, p.w - 56, m, 42, .regular, p.soft, align: 2, max: 330)
    }
    /// once a second. It comes along gently when you turn
    func runIsland(_ now: Double) {
        if restFrom == 0 || now - restFrom > 1860 { restFrom = now }
        guard let p = by["island"] else { return }; let on = set.island && helloAt == nil && game.part == .off && !cinemaOn && by["setup"]?.open != true && signView == nil && live() != nil
        if on != p.open { p.open = on; if on { place(p) } }; guard on else { return }; p.repaint(set)
        let f = angles(head.forward), a = angles(simd_normalize(p.pos - head.position)); if abs(wrap(a.yaw - f.yaw)) > 0.45 { p.pos = head.position + direction(f.yaw, p.home.y) * p.dist; p.facing = head.position; p.pinAt = nil }
    }
    // MARK: people
    /// someone has to be seen twice in a row before anything clears, so a poster or a shadow doesn't do it
    func sawPeople(_ all: [(V3, Float, Float)]) {
        let now = CACurrentMediaTime(); if all.isEmpty { peopleTwice = false; return }; if !peopleTwice { peopleTwice = true; return }; people = all; peopleAt = now
    }
    /// how clear this window should be: 1 as usual, less when somebody is behind it
    func clearFor(_ p: Panel) -> Float {
        guard set.people, !people.isEmpty, CACurrentMediaTime() - peopleAt < 1.6, !p.isDock, p.id != "banner", p.id != "ask", !p.lamp else { return 1 }; let q = patch(p)
        return people.contains { let a = angles($0.0); return abs(wrap(a.yaw - q.yaw)) < ($0.1 * 0.7 + q.w * 0.8) && abs(a.pitch - q.pitch) < ($0.2 + q.h) * 0.8 } ? 0.22 : 1
    }
    var someoneNear: Bool { self.set.people && CACurrentMediaTime() - peopleAt < 1.6 && people.contains { $0.2 > 0.22 && simd_dot($0.0, head.forward) > 0.6 } }
}

extension HandReader {
    /// people, cats and dogs the camera sees: which way, and half their width and height as angles. Only boxes leave this function, never the picture
    static func living(_ s: Shot, _ flipped: Bool) -> [(V3, Float, Float)] {
        let a = VNDetectHumanRectanglesRequest(), b = VNRecognizeAnimalsRequest(); a.upperBodyOnly = true
        guard (try? VNImageRequestHandler(cvPixelBuffer: s.pixels, orientation: flipped ? .down : .up, options: [:]).perform([a, b])) != nil else { return [] }
        var boxes: [CGRect] = []; let m: Float = flipped ? -1 : 1
        for r in a.results ?? [] where r.confidence > 0.6 { boxes.append(r.boundingBox) }
        for r in b.results ?? [] where r.confidence > 0.7 { boxes.append(r.boundingBox) }
        return boxes.filter { $0.height > 0.16 }.map { r in
            var u = V2(Float(r.midX), 1 - Float(r.midY)); if flipped { u = V2(1 - u.x, 1 - u.y) }
            return (simd_normalize(s.head.turn(V3((u.x - s.lens.z) / s.lens.x * m, -(u.y - s.lens.w) / s.lens.y * m, -1))), atanf(Float(r.width) / 2 / s.lens.x), atanf(Float(r.height) / 2 / s.lens.y))
        }
    }
}
