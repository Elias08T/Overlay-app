import Speech
import AVFoundation

/// Listens only while you have it on. Speech is turned into text on the phone when the phone can.
final class Voice {
    private let ear = SFSpeechRecognizer(), engine = AVAudioEngine()
    private var ask: SFSpeechAudioBufferRecognitionRequest?, task: SFSpeechRecognitionTask?
    private var used = 0, run = 0
    private(set) var on = false
    /// true while the phone itself is talking, so it never answers itself
    var deaf = false { didSet { if oldValue != deaf, on { restart() } } }
    /// how loud you are right now
    private(set) var level: Float = 0
    /// each new finished piece of speech
    var onWords: ((String) -> Void)?, onPart: ((String) -> Void)?, onState: (() -> Void)?
    private var quiet: Timer?

    func toggle() { on ? stop() : start() }
    func start() {
        SFSpeechRecognizer.requestAuthorization { a in
            AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async { if a == .authorized, ok { self.begin() } } }
        }
    }
    private func begin() {
        guard !on, let ear, ear.isAvailable else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth]); try? s.setActive(true)
        let n = engine.inputNode, f = n.outputFormat(forBus: 0)
        guard f.sampleRate > 0 else { return }
        n.removeTap(onBus: 0)
        n.installTap(onBus: 0, bufferSize: 2048, format: f) { [weak self] b, _ in
            guard let self else { return }; if !self.deaf { self.ask?.append(b) }
            if let d = b.floatChannelData?[0], b.frameLength > 0 { var s: Float = 0; let n = Int(b.frameLength); for i in stride(from: 0, to: n, by: 4) { s += d[i] * d[i] }; self.level += ((s / Float(n / 4)).squareRoot() - self.level) * 0.4 }
        }
        engine.prepare(); do { try engine.start() } catch { return }
        on = true; listen(); onState?()
    }
    private func listen() {
        run += 1; let me = run; used = 0
        let r = SFSpeechAudioBufferRecognitionRequest(); r.shouldReportPartialResults = true; r.addsPunctuation = true
        if ear?.supportsOnDeviceRecognition == true { r.requiresOnDeviceRecognition = true }
        ask = r
        task = ear?.recognitionTask(with: r) { [weak self] res, err in
            DispatchQueue.main.async {
                guard let self, self.on, !self.deaf, me == self.run else { return }
                if let res {
                    let t = res.bestTranscription.formattedString; if !t.isEmpty { self.onPart?(t) }
                    self.quiet?.invalidate()
                    self.quiet = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { _ in self.finish(t) }
                }
                if err != nil { self.restart() }
            }
        }
    }
    private func finish(_ t: String) { if !t.isEmpty { onWords?(t) }; restart() }
    private func restart() { quiet?.invalidate(); ask?.endAudio(); task?.cancel(); if on { listen() } }
    func stop() { on = false; quiet?.invalidate(); engine.stop(); engine.inputNode.removeTap(onBus: 0); ask?.endAudio(); task?.cancel(); ask = nil; onState?() }
}
