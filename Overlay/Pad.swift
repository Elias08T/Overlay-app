import GameController
import AVFoundation
import UIKit
import simd

/// A paired controller moves the dot: stick to aim, A to press, B to go back, X for the keyboard, Y for your controls.
/// While a cloud game is open every button belongs to the game. Hold both sticks in to take it back, or to hand it to any other page.
extension Stage {
    func listenForPads() {
        _ = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
            let name = (n.object as? GCController)?.vendorName ?? "Controller"
            MainActor.assumeIsolated { self?.banner("gamecontroller", name + " connected", "Stick moves the dot, A presses. Games get it by themselves.") }
        }
    }
    func readPad(_ now: Double, _ dt: Float) {
        guard let g = GCController.controllers().first(where: { $0.extendedGamepad != nil })?.extendedGamepad else { return }
        func once(_ i: Int, _ b: GCControllerButtonInput) -> Bool { let was = padHeld[i]; padHeld[i] = b.isPressed; return b.isPressed && !was }
        // a cloud game has the controller from the start, any other page only if you hand it over
        let page = by["web"]!.open && !browser.home, game = page && browser.gaming; if !page || game != padGame { padPlays = false; padTold = false }; padGame = game
        // both sticks held in is the one thing games leave alone, so it's the only way to switch
        if g.leftThumbstickButton?.isPressed == true, g.rightThumbstickButton?.isPressed == true {
            if padHeldAt == nil { padHeldAt = now } else if let t = padHeldAt, t > 0, now - t > 0.5, page { padHeldAt = -1; padPlays.toggle(); tick(.big); banner("gamecontroller.fill", game == padPlays ? "The controller moves the dot" : "The controller plays the page", "Hold both sticks in to switch.") }
        } else { padHeldAt = nil }
        let mine = !page || game == padPlays
        if padInGame == mine { padInGame = !mine; browser.holdPad(mine); if !mine, !padTold, !padPlays { padTold = true; banner("gamecontroller.fill", "The controller is the game's", "Hold both sticks in to get the dot back.") } }
        if !mine { pad.want = false; pad.visible = false; padSeen = -10; for (i, b) in [g.buttonMenu, g.buttonB, g.buttonX, g.buttonY].enumerated() { padHeld[i] = b.isPressed }; return }
        let y = once(1, g.buttonB), k = once(2, g.buttonX), c = once(3, g.buttonY)
        if y { if by["ask"]!.open { answer(false) } else if by["keys"]!.open { show("keys", false) } else if by["center"]!.open { toggleCenter() } else if by["web"]!.open, !browser.home, ["web", "webbar", ""].contains(pad.over) { browser.back() } else if pad.over != "", by[pad.over]?.isDock == false { show(pad.over, false) } }
        if k { show("keys") }
        if c { toggleCenter() }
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
