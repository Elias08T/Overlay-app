import UIKit
import simd

/// A website you keep on the home screen like an app.
struct WebApp: Codable, Equatable {
    var name: String, url: String, symbol: String, a: UInt32, b: UInt32, about: String
    static func == (l: WebApp, r: WebApp) -> Bool { l.url == r.url }
    init(_ n: String, _ about: String, _ u: String, _ s: String, _ a: UInt32, _ b: UInt32) { name = n; self.about = about; url = u; symbol = s; self.a = a; self.b = b }
    static let all = [
        WebApp("Fortnite", "Xbox cloud, controller", "https://www.xbox.com/play/games/fortnite/BT5P2X999VH2", "gamecontroller.fill", 0x8f7bff, 0x3d2bb8), WebApp("Chess", "Play anyone", "https://www.chess.com/play", "checkerboard.rectangle", 0x9ad06a, 0x4e8a2e), WebApp("GeoGuessr", "Where in the world", "https://www.geoguessr.com", "mappin.and.ellipse", 0xff8d6b, 0xc43d3d),
        WebApp("Snapchat", "Chat on the web", "https://web.snapchat.com", "message.fill", 0xfff36b, 0xe6c900), WebApp("Instagram", "Photos and messages", "https://www.instagram.com", "camera.fill", 0xff8fb0, 0x8a3fd6), WebApp("WhatsApp", "Messages", "https://web.whatsapp.com", "phone.bubble.fill", 0x6fe09a, 0x128c4a),
        WebApp("Messenger", "Messages", "https://www.messenger.com", "bolt.horizontal.circle.fill", 0x7cb4ff, 0x7a3fe0), WebApp("Discord", "Talk with friends", "https://discord.com/app", "bubble.left.and.bubble.right.fill", 0x9aa5ff, 0x4752c4), WebApp("X", "What's happening", "https://x.com", "at", 0x8a929e, 0x1d2126),
        WebApp("Spotify", "Music", "https://open.spotify.com", "music.note", 0x6fe09a, 0x1c8f4b), WebApp("YouTube Music", "Music", "https://music.youtube.com", "music.note.list", 0xff8a8a, 0xc22a2a), WebApp("SoundCloud", "Music", "https://soundcloud.com", "waveform", 0xffb36b, 0xe0601c),
        WebApp("Twitch", "Live streams", "https://www.twitch.tv", "dot.radiowaves.left.and.right", 0xb79bff, 0x6b3fd6), WebApp("TikTok", "Videos", "https://www.tiktok.com", "play.square.stack", 0x6fe6e6, 0xd8365f), WebApp("Reddit", "Communities", "https://www.reddit.com", "bubble.left.and.text.bubble.right", 0xff9d73, 0xe04a1b),
        WebApp("Maps", "Google Maps", "https://www.google.com/maps", "map", 0x7fd89a, 0x2b7fd0), WebApp("Earth", "The whole planet in 3D", "https://earth.google.com/web", "globe.americas.fill", 0x7cc4ff, 0x1d4f8f), WebApp("Night sky", "Stars above you", "https://stellarium-web.org", "moon.stars", 0x6d78ff, 0x14173f),
        WebApp("Photopea", "Edit photos", "https://www.photopea.com", "wand.and.stars", 0x6fd8c8, 0x1d7f86), WebApp("Canva", "Design", "https://www.canva.com", "paintpalette", 0x77d6e8, 0x6a4be0), WebApp("Figma", "Design interfaces", "https://www.figma.com", "square.on.circle", 0xff9a8a, 0x9b4be0),
        WebApp("Excalidraw", "Sketch ideas", "https://excalidraw.com", "scribble.variable", 0xa8a5ff, 0x5b57d9), WebApp("VS Code", "Write code", "https://vscode.dev", "chevron.left.forwardslash.chevron.right", 0x6ab8ff, 0x1b63b8), WebApp("Replit", "Build and run code", "https://replit.com", "terminal", 0xffb27a, 0xe5601a),
        WebApp("Desmos", "Graphing calculator", "https://www.desmos.com/calculator", "function", 0x7fd6a8, 0x1f8a5b), WebApp("Khan Academy", "Lessons", "https://www.khanacademy.org", "graduationcap", 0x7fe0c0, 0x14806a), WebApp("Duolingo", "Languages", "https://www.duolingo.com", "character.bubble", 0xa8e66b, 0x4a9e1a),
        WebApp("Drive", "Your files", "https://drive.google.com", "externaldrive", 0xffd978, 0x2f8f5a), WebApp("Wikipedia", "Look anything up", "https://en.wikipedia.org", "book", 0xd5dae2, 0x69717e), WebApp("Weather", "Forecast", "https://weather.com", "cloud.sun", 0x8fd0ff, 0x2f6fd0),
        WebApp("Xbox", "Cloud games", "https://www.xbox.com/play", "gamecontroller.fill", 0x63c76a, 0x15683a), WebApp("GeForce NOW", "PC games you own", "https://play.geforcenow.com", "bolt.fill", 0x9bd63c, 0x2f6b1f), WebApp("YouTube", "Videos", "https://m.youtube.com", "play.rectangle", 0xff3d3d, 0xa31212)
    ]
    static func saved() -> [WebApp] { UserDefaults.standard.data(forKey: "myApps").flatMap { try? JSONDecoder().decode([WebApp].self, from: $0) } ?? [] }
}

extension Stage {
    private func keepApps() { if let d = try? JSONEncoder().encode(myApps) { UserDefaults.standard.set(d, forKey: "myApps") }; redraw("home"); redraw("webbar") }
    func toggleApp(_ a: WebApp) {
        if let i = myApps.firstIndex(of: a) { myApps.remove(at: i) }
        else if myApps.count >= 15 { banner("square.grid.3x3", "Your home screen is full", "Take one off first."); return }
        else { myApps.append(a); banner("checkmark.circle", "\(a.name) is on your home screen", "Find it under Web.") }
        keepApps()
    }
    func openWeb(_ a: WebApp) { browser.open(a.url); openApp("web"); typingTo = "web" }
    /// the site you're on, as an app
    var thisSite: WebApp? {
        guard !browser.home, let u = browser.web.url, let h = u.host, u.scheme == "https" else { return nil }
        if let a = WebApp.all.first(where: { URL(string: $0.url)?.host == h && u.path.hasPrefix(URL(string: $0.url)?.path ?? "/") }) { return a }
        let part = browser.address.split(separator: ".").first.map(String.init) ?? h, i = part.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0xffff } % Stage.apps.count
        return WebApp(part.prefix(1).uppercased() + part.dropFirst(), browser.address, "https://" + h, "globe", Stage.apps[i].1, Stage.apps[i].2)
    }
    func drawMine(_ p: Pen, _ a: CGRect) {
        if myApps.isEmpty { p.text("No web apps yet", a.midX, a.midY - 60, 44, .light, align: 1); p.text("Add some from More, or press the star in the browser.", a.midX, a.midY, 29, .regular, p.soft, align: 1, max: a.width - 80); p.button(CGRect(x: a.midX - 150, y: a.midY + 50, width: 300, height: 88), "See all", on: true, size: 34) { [weak self] in self?.homePage = 2 }; return }
        let trim = CGRect(x: a.maxX - 190, y: a.maxY - 92, width: 160, height: 66); p.button(trim, trimApps ? "Done" : "Edit", on: trimApps, size: 28) { [weak self] in self?.trimApps.toggle() }
        let cw = a.width / 5, ch: CGFloat = 212
        for (i, q) in myApps.enumerated() {
            let x = a.minX + (CGFloat(i % 5) + 0.5) * cw, y = a.minY + 20 + CGFloat(i / 5) * ch, d: CGFloat = 112, r = CGRect(x: x - d / 2, y: y, width: d, height: d)
            p.site(r, q.name, q.url, q.a, q.b) { [weak self] in self?.redraw("home") }; p.text(q.name, x, r.maxY + 26, 28, .regular, align: 1, max: cw - 12)
            if trimApps { UIColor(white: 0.95, alpha: 1).setFill(); UIBezierPath(ovalIn: CGRect(x: r.maxX - 34, y: r.minY - 6, width: 44, height: 44)).fill(); p.symbol("minus", r.maxX - 12, r.minY + 16, 24, UIColor(white: 0.1, alpha: 1), weight: .medium) }
            p.hits.append(Hit(rect: CGRect(x: x - cw / 2 + 12, y: y - 8, width: cw - 24, height: ch - 12), repeats: false) { [weak self] in guard let self else { return }; if self.trimApps { self.toggleApp(q); if self.myApps.isEmpty { self.trimApps = false } } else { self.openWeb(q) } })
        }
    }
    func drawStore(_ p: Pen) {
        let M: CGFloat = 46, g: CGFloat = 20, w = (p.w - M * 2 - g * 2) / 3, h: CGFloat = 158, n = 12, pages = (WebApp.all.count + n - 1) / n
        for (i, q) in WebApp.all.dropFirst(storePage * n).prefix(n).enumerated() {
            let r = CGRect(x: M + CGFloat(i % 3) * (w + g), y: 152 + CGFloat(i / 3) * (h + 14), width: w, height: h), o = CGRect(x: r.minX + 22, y: r.midY - 50, width: 100, height: 100), on = myApps.contains(q)
            p.card(r, 44); p.site(o, q.name, q.url, q.a, q.b) { [weak self] in self?.redraw("home") }
            p.text(q.name, o.maxX + 22, r.midY - 20, 34, .semibold, max: w - 290); p.text(q.about, o.maxX + 22, r.midY + 24, 26, .regular, p.soft, max: w - 290)
            p.hits.append(Hit(rect: CGRect(x: r.minX, y: r.minY, width: w - 140, height: h), repeats: false) { [weak self] in self?.openWeb(q) })
            p.button(CGRect(x: r.maxX - 138, y: r.midY - 36, width: 116, height: 72), on ? "Added" : "Add", on: on, size: 28) { [weak self] in self?.toggleApp(q) }
        }
        for i in 0..<pages { p.button(CGRect(x: p.w / 2 - CGFloat(pages) * 37 + CGFloat(i) * 74 + 5, y: p.h - 82, width: 64, height: 64), "\(i + 1)", on: storePage == i, size: 28, radius: 32) { [weak self] in self?.storePage = i } }
    }
}
