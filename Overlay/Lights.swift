import ReplayKit
import MediaPlayer
import UIKit
import simd

/// Light you place in your own room, and small tools: a picture or a recording of what you see, and the phone's volume on your wrist.
extension Stage {
    static let bulbs: [(String, RGB)] = [("Warm", RGB(hex: 0xffb066)), ("Candle", RGB(hex: 0xff8038)), ("White", RGB(hex: 0xfff1e0)), ("Rose", RGB(hex: 0xff6fa3)), ("Violet", RGB(hex: 0x9a6bff)), ("Blue", RGB(hex: 0x4d9dff)), ("Green", RGB(hex: 0x5fe08a))]
    func buildLights() {
        for i in 0..<4 {
            let p = Panel("lamp\(i)", "Light", 0.1, 0.1); p.home = V2([0.45, -0.45, 0.2, -0.2][i], 0.25); p.dist = 1.5; p.fixedShape = true; p.lamp = true; add(p)
            p.onTap = { [weak self] _ in guard let self else { return }; self.lampColor[i] = (self.lampColor[i] + 1) % Stage.bulbs.count; UserDefaults.standard.set(self.lampColor, forKey: "lamps"); self.banner("lightbulb", Stage.bulbs[self.lampColor[i]].0 + " light", "Tap for another color. Pull its corner to make it brighter.") }
        }
        let m = Panel("tools", "Tools", 0.3, 0.09, px: 840); m.fixedShape = true; m.corner = 0.045; m.dist = 1; add(m) { [weak self] p in self?.drawTools(p) }
    }
    func addLight() { if let p = (0..<4).compactMap({ by["lamp\($0)"] }).first(where: { !$0.open }) { show(p.id, true); banner("lightbulb", "Light on", "Drag it where you want it. Tap it to change its color.") } else { banner("lightbulb", "Four is the most", "Close one to add another.") } }
    /// what the room's picture needs to know about your lights
    func lightUp() {
        var n = 0; for i in 0..<4 { let p = by["lamp\(i)"]!; if p.fade > 0.02, n < 4 { let c = Stage.bulbs[lampColor[i] % Stage.bulbs.count].1; gfx.lamps[n] = V4(p.shownPos.x, p.shownPos.y, p.shownPos.z, p.fade * p.scale * p.scale); gfx.lampColors[n] = V4(c.r, c.g, c.b, 0); n += 1 } }
        gfx.lampCount = n; gfx.dimmer += (1 - set.dimRoom * 0.09 - gfx.dimmer) * 0.1
    }
    // MARK: the little menu between two hands
    private func drawTools(_ p: Pen) {
        let all: [(String, String, Bool, () -> Void)] = [("plus.magnifyingglass", "Magnify", by["zoom"]?.open == true, { [weak self] in self?.show("zoom") }), (taping ? "stop.circle.fill" : "record.circle", taping ? "Stop" : "Record", taping, { [weak self] in self?.record() }), ("camera.fill", "Picture", false, { [weak self] in self?.takePicture() }), ("lightbulb.fill", "Light", false, { [weak self] in self?.addLight() })], w = p.w / 4
        for (i, q) in all.enumerated() { let x = (CGFloat(i) + 0.5) * w, r = CGRect(x: x - w / 2 + 14, y: 14, width: w - 28, height: p.h - 28); if q.2 { UIColor(white: 1, alpha: 0.94).setFill(); p.rounded(r, 90).fill() }; let c = q.2 ? UIColor(white: 0.1, alpha: 1) : p.ink; p.symbol(q.0, x, p.h * 0.41, 66, i == 1 && taping ? UIColor(red: 0.95, green: 0.25, blue: 0.22, alpha: 1) : c, weight: .regular); p.text(q.1, x, p.h * 0.76, 34, .medium, c, align: 1); p.hits.append(Hit(rect: r, repeats: false) { [weak self] in q.3(); if let t = self?.by["tools"] { t.open = false } }) }
    }
    /// Both hands pinched on nothing, held a moment: a small menu opens between them
    func bothInAir(_ now: Double) {
        let a = hands[0], b = hands[1]; guard helloAt == nil, game.part == .off, !handsOff, a.pinched, b.pinched, a.drag == nil, b.drag == nil, by["board"]?.open != true, now - a.seen < 0.3, now - b.seen < 0.3 else { airSince = nil; if let t = toolsAt, now - t > 7, by["tools"]!.hot == false { by["tools"]!.open = false; toolsAt = nil }; return }
        airSince = airSince ?? now; guard now - airSince! > 0.4, by["tools"]!.open == false else { return }; let p = by["tools"]!; p.open = true; p.pos = head.position + simd_normalize(a.aim + b.aim) * 1; p.shownPos = p.pos; p.facing = head.position; p.openedAt = now; p.repaint(set); toolsAt = now; tick(.open)
    }
    func takePicture() {
        gfx.wantView = { [weak self] i in guard let self, let i, let d = UIImage(cgImage: i).jpegData(compressionQuality: 0.92) else { return }; let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("View \(Int(Date().timeIntervalSince1970)).jpeg"); do { try d.write(to: u); self.banner("camera.fill", "Picture saved", "In the Files app, under Overlay.") } catch { self.banner("exclamationmark.triangle", "Couldn't save that", "") } }
    }
    func record() {
        let r = RPScreenRecorder.shared()
        if taping {
            taping = false; let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Recording \(Int(Date().timeIntervalSince1970)).mp4")
            r.stopRecording(withOutput: u) { [weak self] e in DispatchQueue.main.async { self?.banner("record.circle", e == nil ? "Recording saved" : "That recording didn't save", e == nil ? "In the Files app, under Overlay. It shows both eyes." : "") } }; redraw("center"); return
        }
        guard r.isAvailable else { banner("record.circle", "Recording isn't available right now", ""); return }; r.isMicrophoneEnabled = false
        r.startRecording { [weak self] e in DispatchQueue.main.async { guard let self else { return }; self.taping = e == nil; self.redraw("center"); self.banner("record.circle", e == nil ? "Recording" : "Recording didn't start", e == nil ? "Press Record again to stop." : "Allow it when your phone asks.") } }
    }
    // MARK: the phone's own volume
    private var knob: UISlider? { volumeView.subviews.compactMap { $0 as? UISlider }.first }
    var loud: Float { get { AVAudioSession.sharedInstance().outputVolume } set { knob?.setValue(clamp(newValue, 0, 1), animated: false); knob?.sendActions(for: .valueChanged) } }
}
