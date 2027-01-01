import GameController
import AVFoundation
import UIKit
import simd

/// A paired controller moves the dot: stick to aim, A to press, B to close a window, X for the keyboard, Y for your controls.
extension Stage {
    func listenForPads() {
        _ = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
            let name = (n.object as? GCController)?.vendorName ?? "Controller"
            MainActor.assumeIsolated { self?.banner("gamecontroller", name + " connected", "Stick moves the dot, A presses. Menu hands it to a game.") }
        }
    }
    func readPad(_ now: Double, _ dt: Float) {
        guard let g = GCController.controllers().first(where: { $0.extendedGamepad != nil })?.extendedGamepad else { return }
        func once(_ i: Int, _ b: GCControllerButtonInput) -> Bool { let was = padHeld[i]; padHeld[i] = b.isPressed; return b.isPressed && !was }
        if once(0, g.buttonMenu) { padPlays.toggle(); banner("gamecontroller", padPlays ? "The controller is playing the page" : "The controller moves the dot", "Press Menu to switch.") }
        if padPlays { pad.want = false; return }
        let y = once(1, g.buttonB), k = once(2, g.buttonX), c = once(3, g.buttonY)
        if y, pad.over != "", by[pad.over]?.isDock == false { show(pad.over, false) }
        if k { show("keys") }
        if c, let p = by["center"] { if p.open { p.open = false } else { p.home = V2(0, 0); p.dist = 0.9; p.open = true; place(p); p.repaint(set); centerSeen = now + 4; tick(.open) } }
        func ease(_ v: Float) -> Float { abs(v) < 0.1 ? 0 : v * abs(v) }
        let x = ease(g.leftThumbstick.xAxis.value) + ease(g.rightThumbstick.xAxis.value) * 0.4, up = ease(g.leftThumbstick.yAxis.value) + ease(g.rightThumbstick.yAxis.value) * 0.4
        pad.want = g.buttonA.isPressed
        if x != 0 || up != 0 || pad.want { padSeen = now }
        guard now - padSeen < 4 else { pad.visible = false; return }
        let f = angles(head.forward); if now - pad.seen > 0.3 { pad.yaw = f.yaw; pad.pitch = f.pitch }
        pad.seen = now; let s = 0.7 + set.dotSpeed * 0.09
        pad.yaw = f.yaw + clamp(wrap(pad.yaw - x * s * dt - f.yaw), -0.62, 0.62); pad.pitch = f.pitch + clamp(pad.pitch + up * s * dt - f.pitch, -0.62, 0.5)
        pad.size = 0.2; handle(pad, now, dt)
    }
    /// what is paired and where sound goes, for the palm panel
    func gear() -> String {
        var out: [String] = []
        if let o = AVAudioSession.sharedInstance().currentRoute.outputs.first { out.append(o.portType == .builtInSpeaker ? "iPhone speaker" : o.portName) }
        if let c = GCController.controllers().first { out.append((c.vendorName ?? "Controller") + (c.battery.map { " \(Int($0.batteryLevel * 100))%" } ?? "")) }
        if GCKeyboard.coalesced != nil { out.append("Keyboard") }
        return out.joined(separator: "  ·  ")
    }
}
