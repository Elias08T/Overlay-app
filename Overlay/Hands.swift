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
    var reach: Float = 0.9  // how far the finger is from its own knuckle. Close to 0 in a fist
    var span: Float = 0.9   // how far the thumb is from that knuckle
    var finger: V3? = nil   // the pointing fingertip by itself
    var time: Double
}

/// Apple's own hand tracking, off to the side so it never holds up the picture.
final class HandReader {
    private let queue = DispatchQueue(label: "hands", qos: .userInteractive)
    private var busy = false
    private let lock = NSLock()
    var onHands: (([HandSample], Double) -> Void)?
    /// now and then, on its own time, so hands never wait for it
    var onPeople: (([(V3, Float, Float)]) -> Void)?, wantPeople = true
    private let slow = DispatchQueue(label: "people", qos: .utility); private var lookedAt = 0.0, looking = false
    private func lookAround(_ s: Shot, _ flipped: Bool) {
        lock.lock(); let go = wantPeople && !looking && s.time - lookedAt > 0.6; if go { looking = true; lookedAt = s.time }; lock.unlock(); guard go else { return }
        slow.async { [self] in let p = HandReader.living(s, flipped); lock.lock(); looking = false; lock.unlock(); DispatchQueue.main.async { self.onPeople?(p) } }
    }

    func read(_ s: Shot, flipped: Bool) {
        lock.lock(); if busy { lock.unlock(); return }; busy = true; lock.unlock()
        queue.async { [self] in
            let out = look(s, flipped)
            lock.lock(); busy = false; lock.unlock()
            DispatchQueue.main.async { self.onHands?(out, s.time) }; lookAround(s, flipped)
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
                              tips: zip(tips, mids).map { ray($0 + ($0 - $1) * 1.1) }, joints: bones(p, ray), nib: ray((thumb + index) / 2), reach: d(index, im) / size, span: d(thumb, im) / size, finger: ray(index + (index - mids[0]) * 0.35), time: s.time)
        }
    }
}

enum Part { case body, bar, close, wall, corner, side, tall, slide, done
    /// stretches the window
    var stretches: Bool { self == .corner || self == .side || self == .tall }
}

/// What one hand is doing. Kept between pictures, so a missed frame never drops what you are holding.
final class Hand {
    /// the knuckles, which hardly move when you pinch, and from there to the fingertips
    var dir = V3(0, 0, -1), speed = V3(0, 0, 0), off = V3(0, 0, 0), aim = V3(0, 0, -1)
    var seen = -10.0, took = -10.0, born = -10.0, odd = 0, size: Float = 0.2, side: Float = 0, face: Float = 0, sign = 0
    var gap: Float = 1, base: Float = 0.9, low: Float = 1, closing: Float = 0, count = 0, loose = 0, armed = false, freeAt = -10.0
    var want = false, pinched = false, palm = false, back = false, backAt = -10.0, palmSeen = -10.0, wristFrom: V3?, wristMoved: Float = 0, palmDir = V3(0, 0, -1), shown = V3(0, 0, -1), palmAt = 0.0, palmPinch = false, flips: [Double] = [], touch = -1, over = ""
    var tips = [V3](repeating: V3(0, 0, -1), count: 4), joints: [V3] = [], nib = V3(0, 0, -1), nibSpeed = V3(0, 0, 0)
    // tapping with one finger, like on a real keyboard
    var finger = V3(0, 0, -1), fingerSpeed = V3(0, 0, 0), track: [(t: Double, yaw: Float, pitch: Float, size: Float)] = [], tapped: V3?, tapAt = -10.0, fingerOff = V3(0, 0, 0)
    // the dot
    var yaw: Float = 0, pitch: Float = 0, lastYaw: Float = 0, lastPitch: Float = 0, aimedAt = -10.0, pace: Float = 0, sticky = false
    var visible = false, at: Float = 1.1, press: Float = 0, show: Float = 0, small: Float = 1
    /// what was lit in the last moments, so a pinch presses what you were aiming at before your fingers moved
    var trail: [(Double, Stage.Spot?, Hit?)] = [], litPanel = "", litRect: CGRect?
    // holding still to press
    var restRect: CGRect?, restPanel: String?, restSince = 0.0, rested = false
    // what it holds
    var drag: Drag?
    struct Drag {
        var panel: Panel, part: Part, local: V2, yaw0: Float, pitch0: Float, yaw: Float, pitch: Float, offYaw: Float, offPitch: Float
        var size0: Float, dist0: Float, scale0: Float, moved: Float = 0, since: Double, far0: Float = 0, offX: Float = 0, offY: Float = 0, painted = 0.0, repeatAt = 0.0
        var hit: Hit?, far: Float = 1, wallSince: Double?, last: V2?, fling = V2(0, 0)
        /// the exact spot you took hold of, and how the window was then
        var grip = V2(0, 0), m0 = matrix_identity_float4x4, k0: Float = 1, w0: Float = 1, h0: Float = 1, pos0 = V3(0, 0, 0), facing0 = V3(0, 0, 0), from = V2(0, 0)
    }

    /// Steady when the hand is still, quick when it moves. Pinches are judged against your own hand.
    func take(_ s: HandSample, now: Double, easy: Float) {
        var fresh = now - seen > 0.35
        let dt = clamp(Float(s.time - took), 0.008, 0.1)
        // one wild reading is a mistake, three in a row is your hand
        if !fresh, simd_length(s.dir - dir - speed * dt) > 0.24 { odd += 1; if odd < 3 { return }; fresh = true }
        odd = 0
        func a(_ c: Float) -> Float { 1 / (1 + 1 / (6.2832 * c * dt)) }
        if fresh {
            dir = s.dir; off = s.nib - s.dir; nib = s.nib; nibSpeed = V3(0, 0, 0); speed = V3(0, 0, 0); side = s.side; face = 0; sign = 0; size = s.size; gap = s.gap; base = 0.9; count = 0; loose = 0
            armed = false; born = now; trail = []; litRect = nil; if !pinched { want = false }
        } else {
            speed += ((s.dir - dir) / dt - speed) * a(2.2)
            dir = simd_normalize(dir + (s.dir - dir) * a(1.5 + simd_length(speed) * 16))
            nibSpeed += ((s.nib - nib) / dt - nibSpeed) * a(1.6); nib = simd_normalize(nib + (s.nib - nib) * a(2.4 + simd_length(nibSpeed) * 16))
            size += (s.size - size) * 0.2; side += (s.side - side) * 0.06
        }
        let fg = s.finger ?? s.nib
        if fresh { finger = fg; fingerSpeed = V3(0, 0, 0); track = []; tapped = nil }
        else { fingerSpeed += ((fg - finger) / dt - fingerSpeed) * a(2); finger = simd_normalize(finger + (fg - finger) * a(2.6 + simd_length(fingerSpeed) * 16)) }
        let fa = angles(fg); track.append((s.time, fa.yaw, fa.pitch, s.size)); track.removeAll { s.time - $0.t > 0.6 }
        if now - tapAt > 0.17, let d = Hand.tap(track) { tapped = d; tapAt = now; track.removeFirst(track.count - 1) }
        seen = now; took = s.time
        face += (s.face * (side * s.side < 0 ? -1 : 1) - face) * 0.35
        let sg = face > (sign == 1 ? 0.12 : 0.26) ? 1 : face < (sign == -1 ? -0.06 : -0.16) ? -1 : 0
        if sg != 0, sg != sign { if sign != 0 { flips.append(now) }; sign = sg; palmAt = now }
        let was = gap
        gap += (s.gap - gap) * (fresh ? 1 : 0.7)
        base = max(gap, max(0.7, base - dt * 0.16))
        let on = Hand.touches(base, easy), fist = s.reach < 0.3 && s.span < 0.3
        closing = clamp((base - gap) / max(0.05, base - on), 0, 1); if closing < 0.25 { let raw = (s.finger ?? s.nib) - s.dir; fingerOff += (raw - fingerOff) * (fresh ? 1 : a(5)) }
        // the dot learns where your fingertips are while they're open, and holds still while they close
        if !pinched, !want, gap > on * 1.25, gap - was > -0.03 { off += ((s.nib - dir) - off) * a(0.9) }
        if gap > on * 1.3, !fist { armed = true }
        if pinched || want {
            low = min(low, gap)
            if gap < max(on * 1.3, low * 1.5 + 0.06) { loose = 0; want = true } else { loose += 1; if loose > (drag == nil ? 1 : 2) { want = false; loose = 0 } }
        } else if gap < on, armed, !fist { count += 1; if gap < on * (dt > 0.025 ? 0.86 : 0.72) || count > 1 { want = true; low = gap; loose = 0; count = 0 } } else { count = 0 }
        tips = s.tips; if !s.joints.isEmpty { joints = s.joints }
    }
    /// A tap is a quick dip of the fingertip, or a quick push away from you, that comes back up. Gives where it was aimed.
    static func tap(_ k: [(t: Double, yaw: Float, pitch: Float, size: Float)]) -> V3? {
        guard k.count > 4, let c = k.last else { return nil }
        func calm(_ i: Int) -> (Float, Float)? {   // where it hovered just before
            let w = k[...i].filter { k[i].t - $0.t < 0.1 }; guard w.count > 2, k[i].t - w[0].t > 0.045 else { return nil }
            let y = w.map { $0.yaw }.reduce(0, +) / Float(w.count), p = w.map { $0.pitch }.reduce(0, +) / Float(w.count)
            return w.allSatisfy { abs($0.yaw - y) < 0.012 && abs($0.pitch - p) < 0.012 } ? (y, p) : nil
        }
        let near = k.indices.filter { c.t - k[$0].t < 0.44 }
        // the bottom of the dip, then back up to where the finger started down from
        if let low = k.indices.filter({ c.t - k[$0].t < 0.2 }).min(by: { k[$0].pitch < k[$1].pitch }) {
            var top = low, rose = k[low].t, j = low - 1
            while j >= 0, k[low].t - k[j].t < 0.3 {
                let p = k[j].pitch; if p > k[top].pitch + max(0.0015, (k[top].pitch - k[low].pitch) * 0.06) { top = j; rose = k[j].t } else if rose - k[j].t > 0.035 { break }; j -= 1
            }
            let dip = k[top].pitch - k[low].pitch, up = c.pitch - k[low].pitch
            if dip > 0.019, dip < 0.13, up > max(0.006, dip * 0.35), k[low].t - k[top].t < 0.28, abs(k[low].yaw - k[top].yaw) < dip * 0.9 + 0.01 {
                // the key you were over. If you came down on it in one sweep, the key you landed on
                if let q = calm(top) { return direction(q.0, q.1) }; return direction(k[low].yaw, k[low].pitch + dip * 0.12)
            }
        }
        if let low = near.min(by: { k[$0].size < k[$1].size }), let top = near.filter({ $0 < low }).max(by: { k[$0].size < k[$1].size }) {
            let push = 1 - k[low].size / max(0.01, k[top].size), back = c.size / max(0.01, k[top].size) - 1 + push
            if push > 0.085, push < 0.4, back > push * 0.45, abs(k[low].pitch - k[top].pitch) < 0.03, abs(k[low].yaw - k[top].yaw) < 0.03, let q = calm(top) { return direction(q.0, q.1) }
        }
        return nil
    }
    /// how close thumb and finger have to be to count as touching
    static func touches(_ base: Float, _ easy: Float) -> Float { clamp(base * (0.33 + easy * 0.018), 0.25 + easy * 0.014, 0.6) }
    /// where your fingertips are in the picture on screen right now
    func point(_ shown: Double) -> V3 {
        let v = simd_length(speed), k = clamp((v - 0.12) / 0.5, 0, 1) * (1 - 0.7 * closing)
        return simd_normalize(dir + off + speed * lead(shown) * k)
    }
    func lead(_ shown: Double) -> Float { clamp(Float(shown - took) + 0.012, 0, 0.075) }
}
