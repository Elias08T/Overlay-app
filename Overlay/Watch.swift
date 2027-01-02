import UIKit
import simd

/// Something to watch. Shows come from TVmaze. The films are old ones anyone may watch for free, and play right here.
struct Show: Equatable {
    let id: Int, name: String, about: String, kinds: String, where1: String, link: String, poster: String, big: String, score: Double?, weight: Int, year: String
    static func == (a: Show, b: Show) -> Bool { a.id == b.id }
    /// film files on the Internet Archive. Empty for shows
    var film = ""
    init?(_ j: [String: Any]) {
        guard let n = j["name"] as? String, let i = j["id"] as? Int, let p = j["image"] as? [String: Any], let m = p["medium"] as? String else { return nil }
        id = i; name = n; poster = m; big = p["original"] as? String ?? m; weight = j["weight"] as? Int ?? 0; score = (j["rating"] as? [String: Any])?["average"] as? Double
        about = (j["summary"] as? String ?? "").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).replacingOccurrences(of: "&amp;", with: "&"); kinds = (j["genres"] as? [String] ?? []).prefix(3).joined(separator: ", "); year = String((j["premiered"] as? String ?? "").prefix(4))
        where1 = (j["webChannel"] as? [String: Any])?["name"] as? String ?? (j["network"] as? [String: Any])?["name"] as? String ?? ""; link = j["officialSite"] as? String ?? ""
    }
    init(film f: String, _ n: String, _ y: String, _ k: String, _ a: String) { id = f.utf8.reduce(-1) { ($0 &* 31 &- Int($1)) % 999983 }; name = n; about = a; kinds = k; where1 = "Free"; link = ""; poster = "https://archive.org/services/img/" + f; big = poster; score = nil; weight = 0; year = y; film = f }
    static let films = [
        Show(film: "his_girl_friday", "His Girl Friday", "1940", "Comedy", "A newspaper editor tries everything to stop his best reporter, who is also his ex-wife, from leaving to marry someone else."),
        Show(film: "house_on_haunted_hill_ipod", "House on Haunted Hill", "1959", "Horror", "A rich man offers five strangers a fortune to spend one night locked inside a haunted house."),
        Show(film: "Sita_Sings_the_Blues", "Sita Sings the Blues", "2008", "Animation", "An old Indian epic and a modern breakup, told side by side with 1920s jazz."),
        Show(film: "TheStranger_0", "The Stranger", "1946", "Thriller", "An investigator hunts a war criminal hiding as a teacher in a quiet American town."),
        Show(film: "suddenly", "Suddenly", "1954", "Crime", "Killers take over a family's house because its window looks down on where the president's train will stop."),
        Show(film: "JungleBook", "Jungle Book", "1942", "Adventure", "A boy raised by wolves comes back to the village he was born in."),
        Show(film: "dressed_to_kill", "Dressed to Kill", "1946", "Mystery", "Sherlock Holmes follows three plain music boxes that people keep getting killed for."),
        Show(film: "charlie_chaplin_film_fest", "Charlie Chaplin Festival", "1917", "Silent comedy", "Four of his best short films back to back.")]
    /// the place that has it, opened at a search for it
    var page: String {
        let q = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        for (k, u) in [("Netflix", "https://www.netflix.com/search?q="), ("Hulu", "https://www.hulu.com/search?q="), ("Prime", "https://www.amazon.com/s?i=instant-video&k="), ("Apple TV", "https://tv.apple.com/search?term="), ("YouTube", "https://m.youtube.com/results?search_query="), ("Peacock", "https://www.peacocktv.com/watch/search?q=")] where where1.contains(k) { return u + q }
        return link.hasPrefix("http") ? link.replacingOccurrences(of: "http://", with: "https://") : "https://www.google.com/search?q=watch+" + q
    }
}
@MainActor final class Guide1 {
    var onChange: (() -> Void)?, top: [Show] = [], new: [Show] = [], found: [Show] = [], backs: [Int: String] = [:], failed = false
    private var asked: Date?, asking: Set<Int> = []
    private func json(_ u: String, _ done: @escaping @MainActor (Any?) -> Void) {
        guard let url = URL(string: u) else { return }
        URLSession.shared.dataTask(with: url) { d, _, _ in let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) }; DispatchQueue.main.async { MainActor.assumeIsolated { done(j) } } }.resume()
    }
    func read() {
        if let a = asked, Date().timeIntervalSince(a) < 7200, !top.isEmpty { return }; asked = Date(); failed = false
        json("https://api.tvmaze.com/shows?page=0") { j in
            self.top = (j as? [[String: Any]] ?? []).compactMap(Show.init).sorted { ($0.weight, $0.score ?? 0) > ($1.weight, $1.score ?? 0) }.prefix(24).map { $0 }; self.failed = self.top.isEmpty; self.onChange?()
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        json("https://api.tvmaze.com/schedule/web?date=" + f.string(from: Date())) { j in
            var seen: Set<Int> = []; self.new = (j as? [[String: Any]] ?? []).compactMap { (($0["_embedded"] as? [String: Any])?["show"] as? [String: Any]).flatMap(Show.init) }.filter { seen.insert($0.id).inserted }.sorted { $0.weight > $1.weight }.prefix(18).map { $0 }; self.onChange?()
        }
    }
    func search(_ t: String) {
        guard let q = t.addingPercentEncoding(withAllowedCharacters: .alphanumerics), !q.isEmpty else { found = []; onChange?(); return }
        json("https://api.tvmaze.com/search/shows?q=" + q) { j in self.found = (j as? [[String: Any]] ?? []).compactMap { ($0["show"] as? [String: Any]).flatMap(Show.init) }; self.onChange?() }
    }
    /// the wide picture behind a show
    func back(_ s: Show) -> String? {
        if let b = backs[s.id] { return b.isEmpty ? nil : b }; if !s.film.isEmpty || !asking.insert(s.id).inserted { return nil }
        json("https://api.tvmaze.com/shows/\(s.id)/images") { j in
            let b = (j as? [[String: Any]] ?? []).first { $0["type"] as? String == "background" }, r = b?["resolutions"] as? [String: Any], o = r?["original"] as? [String: Any]; self.backs[s.id] = o?["url"] as? String ?? ""; self.onChange?()
        }
        return nil
    }
    /// where the film itself is
    func file(_ id: String, _ done: @escaping @MainActor (URL?) -> Void) {
        json("https://archive.org/metadata/" + id) { j in
            let f = (j as? [String: Any])?["files"] as? [[String: Any]] ?? [], all = f.compactMap { q -> (String, Int)? in guard let n = q["name"] as? String, n.lowercased().hasSuffix(".mp4") else { return nil }; return (n, Int(q["size"] as? String ?? "") ?? 0) }
            // the sharpest one that still streams well
            let pick = all.filter { $0.1 < 1_600_000_000 }.max { $0.1 < $1.1 } ?? all.first
            done(pick.flatMap { $0.0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) }.flatMap { URL(string: "https://archive.org/download/\(id)/" + $0) })
        }
    }
}

extension Stage {
    func buildWatch() {
        let p = Panel("watch", "Watch", 0.98, 0.58, px: 1460); p.home = V2(0, 0.05); p.dist = 1.35; p.corner = 0.036; p.fixedShape = true
        p.onOpen = { [weak self] in self?.guide.read() }; add(p) { [weak self] p in self?.drawWatch(p) }; p.onClose = { [weak self] in if self?.typingTo == "watch" { self?.typingTo = "notes" } }
        guide.onChange = { [weak self] in self?.redraw("watch"); self?.redraw("home") }
    }
    var tonight: Show? { guide.new.first { guide.backs[$0.id] != "" } ?? guide.top.first }
    func play(_ s: Show) {
        if s.film.isEmpty { browser.open(s.page); openApp("web"); typingTo = "web"; return }
        banner("film", "Getting \(s.name)", "It starts by itself."); guide.file(s.film) { [weak self] u in
            guard let self else { return }; guard let u else { self.banner("wifi.exclamationmark", "That film didn't open", "Check your internet, or try another."); return }
            self.show("watch", false); self.useVideo(u); self.show("film", true); self.player.play()
        }
    }
    static let reels: [(UInt32, UInt32)] = [(0xd9a35a, 0x4a2a1c), (0x5a6f8f, 0x12161f), (0xe0608a, 0x3a1a5c), (0x6f7f6a, 0x171c18), (0xc25a4a, 0x2a1014), (0x5fae7a, 0x10302a), (0x8a7ad0, 0x1c1838), (0xc9c2b2, 0x3a3630)]
    /// these films are so old their only pictures are title cards, so each gets a plain cover of its own
    private func filmCover(_ p: Pen, _ r: CGRect, _ s: Show, _ k: CGFloat) {
        let c = Stage.reels[max(0, Show.films.firstIndex(of: s) ?? 0) % Stage.reels.count]; p.glowCard(r, k, RGB(hex: c.0), RGB(hex: c.1))
        p.words(s.name, r.minX + 20, r.minY + 22, 27, r.width - 40, 4, .bold, .white); p.text(s.year, r.minX + 20, r.maxY - 30, 23, .medium, UIColor(white: 1, alpha: 0.75))
    }
    static let streams: [(String, String, UInt32, UInt32, Bool)] = [("YouTube", "https://m.youtube.com", 0xff3d3d, 0xa31212, true), ("Twitch", "https://www.twitch.tv", 0xb79bff, 0x6b3fd6, true), ("Xbox games", "https://www.xbox.com/play", 0x63c76a, 0x15683a, true), ("GeForce NOW", "https://play.geforcenow.com", 0x9bd63c, 0x2f6b1f, true), ("Pluto TV", "https://pluto.tv", 0xffe45c, 0x6a4be0, false), ("Tubi", "https://tubitv.com", 0xb06bff, 0x3b1d8f, false), ("Netflix", "https://www.netflix.com", 0xe50914, 0x7a050b, false), ("Hulu", "https://www.hulu.com", 0x1ce783, 0x0a7a45, false), ("Disney+", "https://www.disneyplus.com", 0x1b3a8f, 0x0a1440, false), ("Prime Video", "https://www.primevideo.com", 0x3fb7ff, 0x0f4f8f, false)]
    private func drawStreams(_ p: Pen) {
        let M: CGFloat = 60, g: CGFloat = 26, w = (p.w - M * 2 - g * 4) / 5, h = (p.h - 300) / 2, again: () -> Void = { [weak self] in self?.redraw("watch") }
        for (i, q) in Stage.streams.enumerated() {
            let r = CGRect(x: M + CGFloat(i % 5) * (w + g), y: 150 + CGFloat(i / 5) * (h + g), width: w, height: h), d: CGFloat = 116; p.card(r, 50); p.site(CGRect(x: r.midX - d / 2, y: r.minY + 42, width: d, height: d), q.0, q.1, q.2, q.3, again); p.text(q.0, r.midX, r.minY + 204, 34, .semibold, align: 1, max: w - 24)
            p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.browser.open(q.1); self?.openApp("web"); self?.typingTo = "web" })
        }
        p.text("The bottom row is new here. If one asks for its app, that service doesn't allow phones in a browser.", p.w / 2, p.h - 64, 29, .regular, p.soft, align: 1, max: p.w - 120)
    }
    private func drawWatch(_ p: Pen) {
        let M: CGFloat = 40, again: () -> Void = { [weak self] in self?.redraw("watch") }, typing = typingTo == "watch"
        let q = CGRect(x: M, y: 34, width: 380, height: 76); p.button(q, "", on: typing) { [weak self] in guard let self else { return }; self.typingTo = "watch"; self.watchTab = 0; self.show("keys", true); self.redraw("keys") }
        let qc = typing ? UIColor(white: 0.1, alpha: 1) : p.soft; p.symbol("magnifyingglass", q.minX + 42, q.midY, 29, qc); p.text(watchFor.isEmpty ? "Search shows" : watchFor, q.minX + 76, q.midY, 29, .regular, qc, max: 290)
        p.choices(CGRect(x: 450, y: 34, width: p.w - 450 - M, height: 76), ["Shows", "Streaming", "Free films", "My videos"], watchTab) { [weak self] i in self?.watchTab = i; self?.watchRow = 0; self?.watchOn = nil }
        if watchTab == 1 { drawStreams(p); return }
        if watchTab == 3 {
            p.symbol("film", p.w / 2, p.h * 0.36, 90, p.soft); p.text(playerOut == nil ? "No video on here yet" : "Your video is ready", p.w / 2, p.h * 0.53, 46, .medium, align: 1); p.text(playerOut == nil ? "Add one from the start screen, before you put the phone in." : "It carries on where you stopped.", p.w / 2, p.h * 0.6, 29, .regular, p.soft, align: 1)
            if playerOut != nil { p.button(CGRect(x: p.w / 2 - 140, y: p.h * 0.68, width: 280, height: 88), "Play", on: true, size: 34) { [weak self] in self?.show("watch", false); self?.show("film", true) } }; return
        }
        let side = watchTab == 2 ? [] : watchFor.isEmpty ? guide.top : guide.found, row = watchTab == 2 ? Show.films : watchFor.isEmpty ? guide.new : Array(guide.found.dropFirst(3))
        guard let s = watchOn ?? (watchTab == 2 ? Show.films[0] : watchFor.isEmpty ? guide.new.first ?? guide.top.first : guide.found.first) else {
            p.text(guide.failed ? "Couldn't reach the guide" : watchFor.isEmpty ? "Finding something good" : "Nothing called that", p.w / 2, p.h * 0.5, 46, .light, align: 1); if guide.failed { p.button(CGRect(x: p.w / 2 - 130, y: p.h * 0.58, width: 260, height: 84), "Try again", on: true, size: 33) { [weak self] in self?.guide.read() } }; return
        }
        func poster(_ r: CGRect, _ q: Show, _ k: CGFloat = 24) {
            if !q.film.isEmpty { filmCover(p, r, q, k) } else if let i = Pics.all.get(q.poster, 420, again) { p.photo(r, k, i, shade: 0) } else { p.card(r, k); p.words(q.name, r.minX + 18, r.minY + 20, 25, r.width - 36, 3, .semibold) }
            if q == s { UIColor(white: 1, alpha: 0.95).setStroke(); let o = p.rounded(r.insetBy(dx: 2.5, dy: 2.5), k - 2); o.lineWidth = 5; o.stroke() }
            p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.watchOn = q })
        }
        // the one you're looking at
        let left: CGFloat = side.isEmpty ? M : M + 262, h = CGRect(x: left, y: 134, width: p.w - left - M, height: 400), old = !s.film.isEmpty, wide = old ? nil : guide.back(s).flatMap { Pics.all.get($0, 1280, again) }, tall = old ? nil : Pics.all.get(s.big, 900, again)
        p.c.saveGState(); p.rounded(h, 44).addClip(); UIColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1).setFill(); UIBezierPath(rect: h).fill()
        if old { let c = Stage.reels[max(0, Show.films.firstIndex(of: s) ?? 0) % Stage.reels.count]; p.glowCard(h, 44, RGB(hex: c.0), RGB(hex: c.1)); p.symbol("film", h.maxX - 230, h.midY, 210, UIColor(white: 1, alpha: 0.16), weight: .light) }
        if let i = wide ?? tall { let k = max(h.width / i.size.width, h.height / i.size.height), w = i.size.width * k, g = i.size.height * k; i.draw(in: CGRect(x: h.midX - w / 2, y: wide == nil ? h.minY - (g - h.height) * 0.25 : h.midY - g / 2, width: w, height: g)) }
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0.03, alpha: 0.95).cgColor, UIColor(white: 0.03, alpha: 0.8).cgColor, UIColor(white: 0.03, alpha: 0).cgColor] as CFArray, locations: [0, 0.5, 1]) { p.c.drawLinearGradient(g, start: CGPoint(x: h.minX, y: 0), end: CGPoint(x: h.minX + h.width * 0.8, y: 0), options: []) }
        p.c.restoreGState()
        let x = h.minX + 44; p.text(s.name, x, h.minY + 76, 58, .bold, .white, max: h.width * 0.62); p.text([s.score.map { String(format: "★ %.1f", $0) } ?? "", s.year, s.kinds, s.where1].filter { !$0.isEmpty }.joined(separator: "   "), x, h.minY + 132, 26, .medium, UIColor(white: 1, alpha: 0.85), max: h.width * 0.62)
        p.words(s.about, x, h.minY + 162, 26, h.width * 0.5, 3, .regular, UIColor(white: 1, alpha: 0.85))
        let go = s.film.isEmpty ? "Trailer" : "Play", gw = min(460, p.width(go, p.font(30, .semibold)) + 130)
        p.button(CGRect(x: x, y: h.maxY - 106, width: gw, height: 76), "", on: true) { [weak self] in self?.play(s) }; p.symbol("play.fill", x + 42, h.maxY - 68, 26, UIColor(white: 0.1, alpha: 1)); p.text(go, x + 70, h.maxY - 68, 30, .semibold, UIColor(white: 0.1, alpha: 1), max: gw - 90)
        // down the side, and along the bottom
        if !side.isEmpty {
            p.text(watchFor.isEmpty ? "Favorites" : "Best match", M + 6, 158, 27, .semibold); let ph = (p.h - 196 - 34 - 2 * 18) / 3
            for (i, q) in side.prefix(3).enumerated() { poster(CGRect(x: M, y: 190 + CGFloat(i) * (ph + 18), width: 234, height: ph), q) }
        }
        let y = h.maxY + 58, pages = max(1, row.count); p.text(watchTab == 2 ? "Free, from the Internet Archive" : watchFor.isEmpty ? "New today" : "More", left + 6, h.maxY + 32, 27, .semibold); if watchTab == 0 { p.text("Shows by TVmaze", p.w - M, h.maxY + 32, 20, .regular, p.soft, align: 2) }
        let hh = p.h - y - 34, n = Int((p.w - M - left + 16) / (hh * 0.74 + 16)), w = (p.w - M - left - CGFloat(n - 1) * 16) / CGFloat(n); watchRow = max(0, min(watchRow, (pages - 1) / max(1, n)))
        for (i, q) in row.dropFirst(watchRow * n).prefix(n).enumerated() { poster(CGRect(x: left + CGFloat(i) * (w + 16), y: y, width: w, height: hh), q) }
        if row.count > n { for (i, k) in ["chevron.left", "chevron.right"].enumerated() { p.button(CGRect(x: p.w - M - (watchTab == 0 ? 360 : 132) + CGFloat(i) * 68, y: h.maxY + 8, width: 60, height: 46), "", size: 20, symbol: k) { [weak self] in self?.watchRow += i == 0 ? -1 : 1 } } }
    }
}
