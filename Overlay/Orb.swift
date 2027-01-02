import AVFoundation
import UIKit
import simd

/// The little ball of light. It breathes while you type a note, moves with your voice while it listens, and glows when it answers.
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let mouth = AVSpeechSynthesizer()
    private(set) var level: Float = 0
    var talking: Bool { mouth.isSpeaking }
    var onEnd: (() -> Void)?
    override init() { super.init(); mouth.delegate = self; mouth.usesApplicationAudioSession = true }
    /// the best voices on this phone first. Better ones can be added in the iPhone's own settings
    static let voices: [AVSpeechSynthesisVoice] = {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis") }
        return Array(all.sorted { ($0.quality.rawValue, $0.language == "en-US" ? 1 : 0) > ($1.quality.rawValue, $1.language == "en-US" ? 1 : 0) }.prefix(6))
    }()
    func say(_ t: String, _ voice: Int) {
        mouth.stopSpeaking(at: .immediate); let u = AVSpeechUtterance(string: t); u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.02
        if !Speaker.voices.isEmpty { u.voice = Speaker.voices[max(0, min(voice, Speaker.voices.count - 1))] }; mouth.speak(u)
    }
    func hush() { mouth.stopSpeaking(at: .immediate) }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString r: NSRange, utterance: AVSpeechUtterance) { level = 1 }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { onEnd?() }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { onEnd?() }
    func settle(_ dt: Float) { level *= expf(-dt * 5) }
}

extension Stage {
    func answer(_ t: String) { voice.deaf = true; speaker.say(t, set.voiceAt); banner("sparkle", t, "") }
    /// things you can just ask
    func asked(_ l: String) -> Bool {
        let f = DateFormatter()
        if l.contains("what time") || l.contains("the time") { f.dateFormat = set.clock24 ? "HH:mm" : "h:mm a"; answer("It's " + f.string(from: Date()) + "."); return true }
        if l.contains("what day") || l.contains("the date") || l.contains("what's today") { f.setLocalizedDateFormatFromTemplate("EEEEMMMMd"); answer("It's " + f.string(from: Date()) + "."); return true }
        if l.contains("weather") || l.contains("how cold") || l.contains("how hot") || l.contains("temperature") {
            if l.hasPrefix("open") { return false }
            guard let t = sky.temp else { answer("Open the weather once so I can see where you are."); return true }
            let d = sky.days.first; answer("It's \(Int(t.rounded())) degrees and \(Sky.look(sky.code, sky.bright).0.lowercased())" + (d.map { ", with a high of \(Int($0.high.rounded()))" } ?? "") + "."); return true
        }
        if l.contains("battery") { let b = UIDevice.current.batteryLevel; answer(b < 0 ? "I can't see the battery." : "You have \(Int((b * 100).rounded())) percent left."); return true }
        if l.contains("what's next") || l.contains("whats next") || l.contains("next on my calendar") || l.contains("do i have anything") { answer(day.events.first.map { "\($0.title), \($0.when)." } ?? "Nothing coming up."); return true }
        return false
    }
    func runOrb(_ now: Double, _ dt: Float) {
        speaker.settle(dt); let typing = now - typedAt < 2.2, talk = speaker.talking, live = set.orb && helloAt == nil && game.part == .off && (voice.on || captions || talk || typing)
        glowOrb += ((live ? 1 : 0) - glowOrb) * (1 - expf(-dt * (live ? 7 : 4)))
        let want = talk ? 0.35 + speaker.level * 0.65 : voice.on ? min(1, voice.level * 9) : typing ? expf(-Float(now - typedAt) * 4) * 0.8 : 0
        orbLevel += (want - orbLevel) * (1 - expf(-dt * (want > orbLevel ? 18 : 5)))
        // beside what you're typing into, or low in front of you while it listens
        var to = head.position + direction(angles(head.forward).yaw, clamp(angles(head.forward).pitch - 0.34, -0.9, 0.5)) * 0.95
        let id = typingTo == "webbar" ? "web" : typingTo; if typing, !talk, !voice.on, let p = by[id], p.open { let k = sizeOf(p); to = p.model.move(V3(-p.w * k / 2 - 0.055, -p.h * k / 2 + 0.05, 0.03)) }
        if glowOrb < 0.03 { ballAt = to } else if simd_length(to - ballAt) > 0.05 || ballMoves { ballMoves = simd_length(to - ballAt) > 0.008; ballAt += (to - ballAt) * (1 - expf(-dt * 4)) }
    }
    func drawOrb(_ out: inout [Quad], _ now: Double) {
        guard glowOrb > 0.02 else { return }; var u = QuadU(); let z: Float = 0.17 * (0.6 + 0.4 * glowOrb), c = Palette.at(set.accentColor)
        u.size = V4(z, z, 0, 12); u.look = V4(glowOrb, 0, 0, 0); u.extra = V4(0, orbLevel, 0, Float(now.truncatingRemainder(dividingBy: 1000))); u.color = V4(c.r, c.g, c.b, 0); u.hoverFix = V4(0, 0, 0, 0)
        out.append(Quad(u: u, model: M4(at: ballAt + V3(0, sinf(Float(now.truncatingRemainder(dividingBy: 600))) * 0.003, 0), facing: head.position), tex: nil))
    }
}
