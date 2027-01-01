import ARKit
import AVFoundation
import CoreMotion
import simd

/// One camera picture and exactly where your head was when it was taken.
struct Shot {
    var pixels: CVPixelBuffer
    var lens: V4            // fx/W, fy/H, cx/W, cy/H
    var aspect: Float
    var head: M4            // in the room
    var time: Double
    var wide: Bool
    var depth: CVPixelBuffer?
}

/// A real wall or ceiling the phone has found.
struct Wall { var id: UUID, place: M4, center: V3, half: V2, turn: Float, ceiling: Bool
    var normal: V3 { simd_normalize(place.turn(V3(0, 1, 0))) }
    /// distance along a look, if it lands on this surface or close beside it
    func hit(_ from: V3, _ d: V3) -> Float? {
        let n = normal, den = simd_dot(n, d); guard den < -0.12 else { return nil }
        let t = simd_dot(place.position - from, n) / den; guard t > 0.3, t < 8 else { return nil }
        let q = place.inverse.move(from + d * t) - center, c = cosf(turn), s = sinf(turn)
        guard abs(q.x * c - q.z * s) < half.x + 0.45, abs(q.x * s + q.z * c) < half.y + 0.45 else { return nil }
        return t
    }
}

enum Lens { case walk, wide }

/// Walk uses Apple's room tracking, so windows stay where you put them. Wide uses the 0.5x lens and the motion sensors.
final class Camera: NSObject, ARSessionDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let ar = ARSession()
    private let wide = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let motion = CMMotionManager()
    private let queue = DispatchQueue(label: "camera", qos: .userInteractive)
    private let lock = NSLock()
    private var latest: Shot?
    private var spins: [(Double, simd_quatf)] = []
    private var base = matrix_identity_float4x4, needBase = true
    private var lastHead = M4(at: V3(0, 0, 0))
    private var wideLens = V4(0.4, 0.53, 0.5, 0.5), wideReady = false
    private(set) var lensNow: Lens = .walk
    private(set) var note = ""
    /// the phone can sit in the viewer either way round
    var flipped = false
    var onShot: ((Shot) -> Void)?
    var hasWide: Bool { AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil }

    override init() { super.init(); ar.delegate = self; ar.delegateQueue = queue }

    func shot() -> Shot? { lock.lock(); defer { lock.unlock() }; return latest }

    func start(_ l: Lens) {
        lensNow = l; settled = l == .wide; unpinAll()
        #if targetEnvironment(simulator)
        return   // there is no camera to start. Demo.swift plays a picture instead
        #else
        queue.async { [self] in
            needBase = true
            if l == .walk { wide.stopRunning(); runWalk() } else { ar.pause(); runWide() }
        }
        startMotion()
        #endif
    }
    #if targetEnvironment(simulator)
    func feed(_ s: Shot, _ w: [Wall]) { lock.lock(); latest = s; found = Dictionary(uniqueKeysWithValues: w.map { ($0.id, $0) }); lock.unlock(); settled = true }
    #endif
    func stop() { ar.pause(); queue.async { [self] in wide.stopRunning() } }

    // MARK: walk
    private func runWalk() {
        let c = ARWorldTrackingConfiguration()
        c.worldAlignment = .gravity
        c.isAutoFocusEnabled = true
        c.environmentTexturing = .none
        c.planeDetection = [.vertical, .horizontal]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) { c.frameSemantics.insert(.smoothedSceneDepth) }
        let f = ARWorldTrackingConfiguration.supportedVideoFormats.filter { $0.framesPerSecond >= 60 }
        if let best = f.max(by: { $0.imageResolution.width * $0.imageResolution.height < $1.imageResolution.width * $1.imageResolution.height }) { c.videoFormat = best }
        note = "Walk, \(Int(c.videoFormat.imageResolution.width)) × \(Int(c.videoFormat.imageResolution.height))"
        ar.run(c, options: [])
    }
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard lensNow == .walk else { return }
        if let l = frame.lightEstimate { light += (Float(l.ambientIntensity) - light) * 0.05 }
        switch frame.camera.trackingState {
        case .normal: lost = nil; settled = true
        case .limited(.insufficientFeatures), .notAvailable: if lost == nil { lost = frame.timestamp }
        default: break
        }
        // before it knows where you are, keep showing the room rather than a frozen picture
        var known = true; if case .notAvailable = frame.camera.trackingState { known = false }
        let k = frame.camera.intrinsics, r = frame.camera.imageResolution, w = Float(r.width), h = Float(r.height)
        push(frame.capturedImage, V4(k.columns.0.x / w, k.columns.1.y / h, k.columns.2.x / w, k.columns.2.y / h), w / h, frame.camera.transform, frame.timestamp, false, frame.smoothedSceneDepth?.depthMap, known)
    }
    // MARK: pins
    /// A pin is a spot in the real room. When the phone corrects itself, the pin moves with the room, and so does the window on it.
    private var pins: [String: ARAnchor] = [:], pinAt: [String: V3] = [:]
    func pin(_ id: String, _ at: V3?) {
        lock.lock(); let old = pins.removeValue(forKey: id), b = base; pinAt[id] = nil; lock.unlock()
        if let old { ar.remove(anchor: old) }
        guard let at, lensNow == .walk, settled else { return }
        let raw = b.inverse.move(at), a = ARAnchor(name: "pin." + id, transform: M4(at: raw))
        lock.lock(); pins[id] = a; pinAt[id] = raw; lock.unlock(); ar.add(anchor: a)
    }
    func pinned(_ id: String) -> V3? { lock.lock(); defer { lock.unlock() }; return pinAt[id].map { base.move($0) } }
    func unpinAll() { lock.lock(); let o = Array(pins.values); pins = [:]; pinAt = [:]; lock.unlock(); o.forEach { ar.remove(anchor: $0) } }
    /// true once the phone knows where it is, so nothing gets placed too early
    private(set) var settled = false

    /// about 1000 in a normal room, under 100 in the dark
    private(set) var light: Float = 1000
    /// since when it can't tell where you are
    private(set) var lost: Double?
    private var found: [UUID: Wall] = [:], floorRaw: Float?
    /// how high the floor is, once the phone has found it
    var floor: Float? { lock.lock(); defer { lock.unlock() }; return floorRaw.map { base.move(V3(0, $0, 0)).y } }
    /// walls and ceilings, in the same room your windows are in
    func walls() -> [Wall] { lock.lock(); defer { lock.unlock() }; return Array(found.values).map { var w = $0; w.place = base * w.place; return w } }
    private func learn(_ a: [ARAnchor]) {
        lock.lock(); defer { lock.unlock() }
        for q in a { if let n = q.name, n.hasPrefix("pin.") { let id = String(n.dropFirst(4)); if pins[id]?.identifier == q.identifier { pinAt[id] = q.transform.position } } }
        for case let p as ARPlaneAnchor in a {
            if case .floor = p.classification { floorRaw = p.transform.position.y }
            var up = false; if case .ceiling = p.classification { up = true }
            guard p.alignment == .vertical || up else { continue }
            found[p.identifier] = Wall(id: p.identifier, place: p.transform, center: p.center, half: V2(p.planeExtent.width / 2, p.planeExtent.height / 2), turn: p.planeExtent.rotationOnYAxis, ceiling: up)
        }
    }
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) { learn(anchors) }
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) { learn(anchors) }
    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) { lock.lock(); anchors.forEach { found[$0.identifier] = nil }; lock.unlock() }

    // MARK: wide
    private func runWide() {
        if !wideReady, let d = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: d) {
            wide.beginConfiguration()
            wide.sessionPreset = .inputPriority
            wide.automaticallyConfiguresApplicationAudioSession = false
            if wide.canAddInput(input) { wide.addInput(input) }
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if wide.canAddOutput(output) { wide.addOutput(output) }
            let ok = d.formats.filter { f in
                let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                return CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                    && s.width >= 1280 && s.width <= 2600 && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 }
            }
            func score(_ f: AVCaptureDevice.Format) -> Float {
                let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription), a = Float(s.width) / Float(s.height)
                return Float(s.width) / 1000 + (a < 1.4 ? 2 : 0) + f.videoFieldOfView / 100
            }
            if let f = ok.max(by: { score($0) < score($1) }), (try? d.lockForConfiguration()) != nil {
                d.activeFormat = f
                d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
                d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 60)
                if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
                let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                let fov = d.isGeometricDistortionCorrectionEnabled ? f.geometricDistortionCorrectedVideoFieldOfView : f.videoFieldOfView
                let fx = 0.5 / tanf(fov * .pi / 360)
                wideLens = V4(fx, fx * Float(s.width) / Float(s.height), 0.5, 0.5)
                note = "Wide, \(s.width) × \(s.height), \(Int(fov))°"
                d.unlockForConfiguration()
            }
            wide.commitConfiguration()
            wideReady = true
        }
        wide.startRunning()
    }
    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard lensNow == .wide, let p = CMSampleBufferGetImageBuffer(b) else { return }
        let t = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(b))
        guard let q = spin(at: t) else { return }
        push(p, wideLens, Float(CVPixelBufferGetWidth(p)) / Float(CVPixelBufferGetHeight(p)), M4(q), t, true)
    }

    // MARK: motion
    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 100
        let q = OperationQueue(); q.maxConcurrentOperationCount = 1; q.qualityOfService = .userInteractive
        // from how the phone lies in your hand to how the picture sees the room
        let lie = simd_quatf(simd_float3x3(V3(0, -1, 0), V3(1, 0, 0), V3(0, 0, 1)))
        let up = simd_quatf(angle: -.pi / 2, axis: V3(1, 0, 0))
        motion.startDeviceMotionUpdates(using: .xArbitraryCorrectedZVertical, to: q) { [weak self] m, _ in
            guard let self, let m else { return }
            let a = m.attitude.quaternion, s = simd_quatf(ix: Float(a.x), iy: Float(a.y), iz: Float(a.z), r: Float(a.w))
            let u = m.userAcceleration, push = Float((u.x * u.x + u.y * u.y + u.z * u.z).squareRoot())
            self.lock.lock()
            self.spins.append((m.timestamp, up * s * lie)); if self.spins.count > 120 { self.spins.removeFirst(40) }
            self.shake += (push - self.shake) * 0.03
            self.lock.unlock()
        }
    }
    /// how much you are moving about, 0 is still
    private(set) var shake: Float = 0
    private func spin(at t: Double) -> simd_quatf? {
        lock.lock(); defer { lock.unlock() }
        guard let last = spins.last else { return nil }
        guard let i = spins.lastIndex(where: { $0.0 <= t }), i + 1 < spins.count else { return last.1 }
        let a = spins[i], b = spins[i + 1]
        return simd_slerp(a.1, b.1, Float((t - a.0) / max(1e-4, b.0 - a.0)))
    }

    /// Both lenses report from their own starting point, so each new start is lined up with where you already were.
    private func push(_ p: CVPixelBuffer, _ lens: V4, _ aspect: Float, _ raw: M4, _ time: Double, _ isWide: Bool, _ depth: CVPixelBuffer? = nil, _ settled: Bool = true) {
        if !settled { var h = lastHead; if flipped { h = h * M4(simd_quatf(angle: .pi, axis: V3(0, 0, 1))) }; let s = Shot(pixels: p, lens: lens, aspect: aspect, head: h, time: time, wide: isWide, depth: depth); lock.lock(); latest = s; lock.unlock(); return }
        if needBase { let b = lastHead.level * raw.level.inverse; lock.lock(); base = b; lock.unlock(); needBase = false }
        var head = base * raw
        lastHead = head
        if flipped { head = head * M4(simd_quatf(angle: .pi, axis: V3(0, 0, 1))) }
        let s = Shot(pixels: p, lens: lens, aspect: aspect, head: head, time: time, wide: isWide, depth: depth)
        lock.lock(); latest = s; lock.unlock()
        onShot?(s)
    }
}
