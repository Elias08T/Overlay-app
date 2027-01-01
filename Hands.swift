import Vision
import QuartzCore
import simd

struct HandSample {
    var dir: V3             // from your head, in the room
    var gap: Float          // thumb to index, as a share of the palm
    var size: Float
    var side: Float         // -1 right, 1 left
    var face: Float         // above 0 when the palm faces you
    var open: Float         // how stretched the fingers are
    var thumbTo: [Float]    // thumb to index, middle, ring, little
    var tips: [V3]
    var joints: [V3] = []
    var nib = V3(0, 0, -1)  // between the thumb and finger, where a pencil is held
    var time: Double
}

/// Apple's own hand tracking, off to the side so it never holds up the picture.
final class HandReader {
    private let queue = DispatchQueue(label: "hands", qos: .userInteractive)
    private var busy = false
    private let lock = NSLock()
    var onHands: (([HandSample], Double) -> Void)?

    func read(_ s: Shot, flipped: Bool) {
        lock.lock(); if busy { lock.unlock(); return }; busy = true; lock.unlock()
        queue.async { [self] in
            let out = look(s, flipped)
            lock.lock(); busy = false; lock.unlock()
            DispatchQueue.main.async { self.onHands?(out, s.time) }
        }
    }

    private func look(_ s: Shot, _ flipped: Bool) -> [HandSample] {
        let r = VNDetectHumanHandPoseRequest(); r.maximumHandCount = 2
        let h = VNImageRequestHandler(cvPixelBuffer: s.pixels, orientation: flipped ? .down : .up, options: [:])
        guard (try? h.perform([r])) != nil, let found = r.results else { return [] }
        let m: Float = flipped ? -1 : 1
        return found.compactMap { o -> HandSample? in
            guard let all = try? o.recognizedPoints(.all) else { return nil }
            func p(_ n: VNHumanHandPoseObservation.JointName) -> V2? {
                guard let q = all[n], q.confidence > 0.12 else { return nil }
                let x = Float(q.location.x), y = 1 - Float(q.location.y)
                return flipped ? V2(1 - x, 1 - y) : V2(x, y)
            }
            func ray(_ u: V2) -> V3 {
                simd_normalize(s.head.turn(V3((u.x - s.lens.z) / s.lens.x * m, -(u.y - s.lens.w) / s.lens.y * m, -1)))
            }
            func d(_ a: V2, _ b: V2) -> Float { simd_length(V2((a.x - b.x) * s.aspect, a.y - b.y)) }
            guard let wrist = p(.wrist), let im = p(.indexMCP), let mm = p(.middleMCP), let lm = p(.littleMCP) else { return nil }
            let size = max(0.01, max(d(wrist, mm), d(im, lm) * 1.35))
            let thumb = p(.thumbTip) ?? p(.thumbIP) ?? im, index = p(.indexTip) ?? p(.indexDIP) ?? p(.indexPIP) ?? im
            let names: [(VNHumanHandPoseObservation.JointName, VNHumanHandPoseObservation.JointName)] = [(.indexTip, .indexDIP), (.middleTip, .middleDIP), (.ringTip, .ringDIP), (.littleTip, .littleDIP)]
            let tips = names.map { p($0.0) ?? p($0.1) ?? mm }, mids = names.map { p($0.1) ?? mm }
            let side: Float = o.chirality == .left ? 1 : -1
            let a = V2((im.x - wrist.x) * s.aspect, im.y - wrist.y), b = V2((lm.x - wrist.x) * s.aspect, lm.y - wrist.y)
            /// wrist, then four joints for each finger from the thumb over. Empty when one is hidden.
            func bones(_ p: (VNHumanHandPoseObservation.JointName) -> V2?, _ ray: (V2) -> V3) -> [V3] {
                let n: [VNHumanHandPoseObservation.JointName] = [.wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip, .indexMCP, .indexPIP, .indexDIP, .indexTip, .middleMCP, .middlePIP, .middleDIP, .middleTip, .ringMCP, .ringPIP, .ringDIP, .ringTip, .littleMCP, .littlePIP, .littleDIP, .littleTip]
                let all = n.compactMap(p); return all.count == n.count ? all.map(ray) : []
            }
            let knuckles = (im + mm + lm) / 3
            return HandSample(dir: ray(knuckles), gap: d(thumb, index) / size, size: size, side: side,
                              face: (a.x * b.y - a.y * b.x) / (size * size) * side,
                              open: tips.map { d($0, wrist) }.reduce(0, +) / 4 / size,
                              thumbTo: tips.map { d(thumb, $0) / size },
                              tips: zip(tips, mids).map { ray($0 + ($0 - $1) * 1.1) }, joints: bones(p, ray), nib: ray((thumb + index) / 2), time: s.time)
        }
    }
}

enum Part { case body, bar, close, corner, done }

/// What one hand is doing. Kept between pictures, so a missed frame never drops what you are holding.
final class Hand {
    var dir = V3(0, 0, -1), speed = V3(0, 0, 0), aim = V3(0, 0, -1)
    var seen = -10.0, size: Float = 0.2, side: Float = 0, face: Float = 0, sign = 0
    var gap: Float = 1, base: Float = 0.9, low: Float = 1, closing: Float = 0, count = 0
    var want = false, pinched = false, palm = false, palmAt = 0.0, flips: [Double] = [], touch = -1, over = ""
    var tips = [V3](repeating: V3(0, 0, -1), count: 4), joints: [V3] = [], nib = V3(0, 0, -1), nibSpeed = V3(0, 0, 0)
    // the dot
    var yaw: Float = 0, pitch: Float = 0, lastYaw: Float = 0, lastPitch: Float = 0, aimedAt = -10.0, pace: Float = 0, sticky = false
    var visible = false, at: Float = 1.1, press: Float = 0
    // holding still to press
    var restRect: CGRect?, restPanel: String?, restSince = 0.0, rested = false
    // what it holds
    var drag: Drag?
    struct Drag {
        var panel: Panel, part: Part, local: V2, yaw0: Float, pitch0: Float, yaw: Float, pitch: Float, offYaw: Float, offPitch: Float
        var size0: Float, dist0: Float, scale0: Float, moved: Float = 0, since: Double, far0: Float = 0, offX: Float = 0, offY: Float = 0, painted = 0.0, repeatAt = 0.0
    }

    /// steady when the hand is still, quick when it moves
    func take(_ s: HandSample, now: Double, easy: Float) {
        let gapTime = now - seen, fresh = gapTime > 0.35, dt = clamp(Float(gapTime), 0.008, 0.1)
        if fresh { dir = s.dir; nib = s.nib; nibSpeed = V3(0, 0, 0); speed = V3(0, 0, 0); side = s.side; face = 0; sign = 0; size = s.size; base = 0.9; count = 0 } else {
            func a(_ c: Float) -> Float { 1 / (1 + 1 / (6.2832 * c * dt)) }
            speed += ((s.dir - dir) / dt - speed) * a(1.4)
            dir = simd_normalize(dir + (s.dir - dir) * a(1.8 + simd_length(speed) * 11))
            nibSpeed += ((s.nib - nib) / dt - nibSpeed) * a(1.2); nib = simd_normalize(nib + (s.nib - nib) * a(2.6 + simd_length(nibSpeed) * 14))
            size += (s.size - size) * 0.3; side += (s.side - side) * 0.06
        }
        seen = now
        face += (s.face * (side * s.side < 0 ? -1 : 1) - face) * 0.5
        let sg = face > 0.16 ? 1 : face < -0.16 ? -1 : 0
        if sg != 0, sg != sign { if sign != 0 { flips.append(now) }; sign = sg; palmAt = now }
        // judged against how far apart your own fingers were a moment ago
        gap += (s.gap - gap) * (fresh ? 1 : 0.75)
        base = max(gap, max(0.7, base - dt * 0.16))
        let back: Float = sign <= 0 ? 0.05 : 0
        let on = min(0.66, max(0.17 + easy * 0.018 + back, base * (0.31 + easy * 0.016 + back)))
        closing = clamp((base - gap) / max(0.05, base - on), 0, 1)
        if pinched { low = min(low, gap); want = gap < max(on * 1.3, low * 1.55 + 0.05) }
        else if gap < on { count += 1; want = gap < on * 0.85 || count > 1; if want { low = gap } } else { count = 0; want = false }
        tips = s.tips; if !s.joints.isEmpty { joints = s.joints }
    }
}
