import UIKit

/// Everything you can change, in one place. Saved on the phone as soon as it changes.
struct RGB: Codable, Equatable {
    var r: Float, g: Float, b: Float
    var simd: SIMD3<Float> { SIMD3(r, g, b) }
    func ui(_ a: CGFloat = 1) -> UIColor { UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: a) }
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    init(hex: UInt32) { self.init(Float((hex >> 16) & 255) / 255, Float((hex >> 8) & 255) / 255, Float(hex & 255) / 255) }
}

struct WindowState: Codable {
    var id: String, x: Float, y: Float, z: Float, yaw: Float, pitch: Float, scale: Float, w: Float, h: Float
}

struct Settings: Codable {
    // look
    var textSize: Float = 12, windowSize: Float = 12.5, glassDark: Float = 3, glassBlur: Float = 4, round: Float = 8, rim: Float = 6, bend: Float = 9, shadow: Float = 5
    // colors, each on its own
    var glassColor = 0, buttonColor = 0, pointerColor = 0, textColor = 0, accentColor = 6
    // shapes
    var buttonShape = 0, buttonFill = 0, font = 0, pointerStyle = 0, pointerSize: Float = 9
    // room
    var bright: Float = 10, warm: Float = 5, color: Float = 10, sharp: Float = 2
    // the picture: how much grain is smoothed away, how clear words on windows are, and contrast
    var grain: Float = 0, crisp: Float = 6, contrast: Float = 10
    // learns how grainy your camera is, and keeps the picture in step with your head
    var learn = true, catchUp = true, seenGrain: Float = 0.03, steady = false, hdr = false, smooth = true, edge = 0
    // how the room looks: 0 natural, 1 sharp, 2 smooth. cameraOff: how far the camera is from your eyes, 10 is worked out from your phone
    var picture = 0, cameraOff: Float = 10, blend = true
    /// how far your real room is turned down
    var dimRoom: Float = 0
    // the cards beside your window, video shown straight from its player, the ball of light and its voice
    var sides = true, direct = true, orb = true, voiceAt = 0, answers = true
    // places: how far around you they reach, and their sound
    var reach = 2, air = true
    // windows clear when someone is behind them, the small live glass, and softer dots
    var people = true, island = true, soft: Float = 0
    // icons
    var iconStyle = 0, iconShape = 1, iconTint = 6, iconBig = false, iconNames = true
    // where you watch
    var place = 0
    // the slim bar beside your window
    var rail = true
    // video and screens
    var curve: Float = 4, glow: Float = 5
    // your viewer's lenses
    var lensFix: Float = 4, fringe: Float = 2
    // comfort
    var eyeGap: Float = 3, roomSize: Float = 14, dockHeight: Float = 5, edgeFade: Float = 1
    // hands
    var aim = 0, dotSpeed: Float = 5, easyPinch: Float = 5, outline = false, flips = 2, holdStill = false
    var shortcuts = false, flipBack = false, airZoom = false
    var fingers = ["web", "claude", "keys", "hide"]
    // more
    var sounds: Float = 5, clock24 = false, dock = 2, freeShape = true, lens = 0, walls = true, solid = false, fill = false, nightLight = true, taps = true, voice = false, laptopZoom: Float = 10

    /// which version of the hands and camera these were saved with
    var made = 2

    static let key = "settings.v1"
    /// Keeps everything you chose, even when a new version adds things to choose.
    static func load() -> Settings {
        let plain = Settings()
        guard let d = UserDefaults.standard.data(forKey: key), let old = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let p = try? JSONEncoder().encode(plain), var all = (try? JSONSerialization.jsonObject(with: p)) as? [String: Any] else { return plain }
        for (k, v) in old where all[k] != nil { all[k] = v }
        guard let m = try? JSONSerialization.data(withJSONObject: all), var s = try? JSONDecoder().decode(Settings.self, from: m) else { return plain }
        if old["made"] == nil {   // from the first version: your look stays, the parts that didn't work are set fresh
            s.aim = plain.aim; s.easyPinch = plain.easyPinch; s.fill = false; s.solid = false; s.roomSize = max(s.roomSize, plain.roomSize); s.windowSize = max(s.windowSize, plain.windowSize); s.edgeFade = min(s.edgeFade, plain.edgeFade); s.holdStill = false; s.lens = 0; s.made = 2
        }
        if old["steady"] == nil, s.glassBlur < 5 || s.glassBlur == 7 { s.glassBlur = plain.glassBlur }   // smooth glass, with no furniture showing through
        if old["rail"] == nil { s.dock = plain.dock; if s.glassBlur == 3 || s.glassBlur == 7 { s.glassBlur = plain.glassBlur }; if s.glassDark == 3 { s.glassDark = plain.glassDark } }   // the bar moved to the side of your window
        if old["grain"] == nil, s.glassBlur == 7 { s.glassBlur = plain.glassBlur; s.bend = max(s.bend, plain.bend) }   // clear glass instead of frosted
        if old["grain"] == nil { s.sharp = min(s.sharp, plain.sharp) }   // the old sharpening made grain worse
        if old["edge"] == nil, s.glassColor == 0, s.glassDark == 4, s.glassBlur == 8 { s.glassDark = 5; s.glassBlur = 9; s.bend = 7; s.rim = min(s.rim, plain.rim) }   // the smoky glass from your pictures
        if old["picture"] == nil {   // the plain camera and clear glass. Your text, sizes, hands and colors for words stay
            s.steady = false; s.grain = 0; s.sharp = plain.sharp; s.contrast = 10; s.bright = 10; s.color = 10; s.warm = 5; s.glassColor = 0; s.edge = 0; s.glassDark = plain.glassDark; s.glassBlur = plain.glassBlur; s.bend = plain.bend; s.rim = plain.rim; s.round = plain.round; s.edgeFade = min(s.edgeFade, 1); s.dock = 2; if s.roomSize < 14 { s.windowSize = min(s.windowSize, 12.5); s.roomSize = 14 }   // the camera fills more of your view, and windows stay the size they looked
        }
        if s.lens > 1 { s.lens = 0 }
        return s
    }
    func save() { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Settings.key) } }
}

struct Layout: Codable { var settings: Settings; var windows: [WindowState] }

enum Palette {
    static let names = ["White", "Smoke", "Warm", "Gold", "Rose", "Red", "Ocean", "Teal", "Green", "Violet", "Black"]
    static let colors = [RGB(hex: 0xffffff), RGB(hex: 0x8b93a0), RGB(hex: 0xffc58a), RGB(hex: 0xe8c469), RGB(hex: 0xff9db5), RGB(hex: 0xff5b52), RGB(hex: 0x7cc4ff), RGB(hex: 0x66dccb), RGB(hex: 0x8fdc8a), RGB(hex: 0xb9a2ff), RGB(hex: 0x15171b)]
    static func at(_ i: Int) -> RGB { colors[min(max(i, 0), colors.count - 1)] }
}

/// A theme is only a starting point. Every part of it can be changed afterwards.
struct Theme {
    let name: String, glass: Int, button: Int, pointer: Int, text: Int, accent: Int, dark: Float, fill: Int, shape: Int, blur: Float, bend: Float
    var edge = 0
    static let all = [
        Theme(name: "Clear", glass: 0, button: 0, pointer: 0, text: 0, accent: 6, dark: 3, fill: 0, shape: 0, blur: 4, bend: 9),
        Theme(name: "Smoke", glass: 0, button: 0, pointer: 0, text: 0, accent: 6, dark: 5, fill: 0, shape: 0, blur: 9, bend: 7),
        Theme(name: "Storm", glass: 1, button: 0, pointer: 0, text: 0, accent: 6, dark: 4, fill: 0, shape: 0, blur: 9, bend: 5),
        Theme(name: "Glow", glass: 9, button: 0, pointer: 6, text: 0, accent: 9, dark: 4, fill: 0, shape: 0, blur: 7, bend: 8, edge: 1),
        Theme(name: "Desk", glass: 0, button: 0, pointer: 0, text: 0, accent: 0, dark: 3, fill: 0, shape: 0, blur: 2, bend: 8),
        Theme(name: "Ocean", glass: 6, button: 6, pointer: 6, text: 0, accent: 7, dark: 4, fill: 0, shape: 0, blur: 5, bend: 6),
        Theme(name: "Ember", glass: 2, button: 2, pointer: 3, text: 0, accent: 3, dark: 5, fill: 1, shape: 1, blur: 7, bend: 4),
        Theme(name: "Opal", glass: 9, button: 4, pointer: 7, text: 0, accent: 4, dark: 3, fill: 1, shape: 0, blur: 6, bend: 8),
        Theme(name: "Forest", glass: 8, button: 8, pointer: 0, text: 0, accent: 8, dark: 5, fill: 0, shape: 1, blur: 6, bend: 4),
        Theme(name: "Ink", glass: 10, button: 0, pointer: 0, text: 0, accent: 0, dark: 9, fill: 0, shape: 2, blur: 8, bend: 2)
    ]
    func apply(_ s: inout Settings) {
        s.glassColor = glass; s.buttonColor = button; s.pointerColor = pointer; s.textColor = text; s.accentColor = accent
        s.glassDark = dark; s.buttonFill = fill; s.buttonShape = shape; s.glassBlur = blur; s.bend = bend; s.edge = edge
    }
}
