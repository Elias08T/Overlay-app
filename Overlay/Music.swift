import MediaPlayer
import UIKit
import simd

/// The music on your phone, played by Apple's own Music app behind the scenes, so it keeps going when Overlay closes.
@MainActor final class Tunes {
    struct Item { let id: UInt64, title: String, by: String, art: MPMediaItemArtwork?, songs: MPMediaItemCollection? }
    var onChange: (() -> Void)?
    private(set) var albums: [Item] = [], lists: [Item] = [], songs: [Item] = [], allowed: Bool?, loaded = false
    private(set) var title = "", by = "", cover: UIImage?, playing = false, length = 0.0
    private var arts: [UInt64: UIImage] = [:], drawing: Set<UInt64> = [], watching = false, songId: UInt64 = 0
    #if !targetEnvironment(simulator)
    private var player: MPMusicPlayerController { MPMusicPlayerController.systemMusicPlayer }
    #endif
    var at: Double {
        #if targetEnvironment(simulator)
        return 72
        #else
        return allowed == true ? max(0, player.currentPlaybackTime) : 0
        #endif
    }
    func read(ask: Bool) {
        #if targetEnvironment(simulator)
        pretend()
        #else
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized: allowed = true; fill()
        case .notDetermined: if ask { MPMediaLibrary.requestAuthorization { s in DispatchQueue.main.async { MainActor.assumeIsolated { self.allowed = s == .authorized; if self.allowed == true { self.fill() } else { self.onChange?() } } } } }
        default: allowed = false; onChange?()
        }
        #endif
    }
    #if !targetEnvironment(simulator)
    private func fill() {
        if !watching {
            watching = true; player.beginGeneratingPlaybackNotifications()
            for n in [Notification.Name.MPMusicPlayerControllerNowPlayingItemDidChange, .MPMusicPlayerControllerPlaybackStateDidChange] { _ = NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.now() } } }
        }
        now(); if loaded { return }
        DispatchQueue.global(qos: .userInitiated).async {
            func items(_ q: MPMediaQuery, _ n: Int) -> [Item] {
                (q.collections ?? []).sorted { ($0.representativeItem?.dateAdded ?? .distantPast) > ($1.representativeItem?.dateAdded ?? .distantPast) }.prefix(n).map { c in
                    let r = c.representativeItem, l = c as? MPMediaPlaylist; return Item(id: l?.persistentID ?? r?.albumPersistentID ?? 0, title: l?.name ?? r?.albumTitle ?? "", by: l != nil ? "\(c.count) songs" : r?.albumArtist ?? r?.artist ?? "", art: r?.artwork, songs: c)
                }
            }
            let a = items(.albums(), 160), l = items(.playlists(), 60), s = (MPMediaQuery.songs().items ?? []).sorted { $0.dateAdded > $1.dateAdded }.prefix(160).map { Item(id: $0.persistentID, title: $0.title ?? "", by: $0.artist ?? "", art: $0.artwork, songs: MPMediaItemCollection(items: [$0])) }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.albums = a; self.lists = l; self.songs = Array(s); self.loaded = true; self.onChange?() } }
        }
    }
    private func now() {
        let i = player.nowPlayingItem; title = i?.title ?? ""; by = i?.artist ?? ""; length = i?.playbackDuration ?? 0; playing = player.playbackState == .playing
        if i?.persistentID != songId { songId = i?.persistentID ?? 0; cover = i?.artwork?.image(at: CGSize(width: 500, height: 500)) }; onChange?()
    }
    #endif
    /// a cover, made small off to the side the first time
    func art(_ i: Item) -> UIImage? {
        if let a = arts[i.id] { return a }; guard let w = i.art, !drawing.contains(i.id) else { return nil }; drawing.insert(i.id)
        DispatchQueue.global(qos: .userInitiated).async { let p = w.image(at: CGSize(width: 320, height: 320)); DispatchQueue.main.async { MainActor.assumeIsolated { self.drawing.remove(i.id); if let p { if self.arts.count > 90 { self.arts = [:] }; self.arts[i.id] = p; self.onChange?() } } } }
        return nil
    }
    func play(_ i: Item) {
        #if !targetEnvironment(simulator)
        guard let s = i.songs else { return }; player.setQueue(with: s); player.play()
        #endif
    }
    func toggle() {
        #if !targetEnvironment(simulator)
        playing ? player.pause() : player.play()
        #endif
    }
    func skip(_ d: Int) {
        #if !targetEnvironment(simulator)
        if d > 0 { player.skipToNextItem() } else if at > 4 { player.skipToBeginning() } else { player.skipToPreviousItem() }
        #endif
    }
    func seek(_ t: Double) {
        #if !targetEnvironment(simulator)
        player.currentPlaybackTime = min(max(0, t), max(0, length - 1))
        #endif
    }
    #if targetEnvironment(simulator)
    /// only for checking how it looks without a phone
    private func pretend() {
        if loaded { return }; loaded = true; allowed = true; let n = ["Night drive", "Slow morning", "Glass houses", "Low tide", "Paper moons", "Long way home", "Static", "Open water", "Firefly", "North"], a = ["Morning", "Night lake", "Stars", "Theater", "My room"]
        albums = n.enumerated().map { Item(id: UInt64($0.offset + 1), title: $0.element, by: "Sample artist", art: nil, songs: nil) }; lists = Array(albums.prefix(3)); songs = albums; for i in albums { arts[i.id] = Art.image(a[Int(i.id) % 5]) }
        title = "Night drive"; by = "Sample artist"; cover = Art.image("Night lake"); playing = true; length = 214; onChange?()
    }
    #endif
}

extension Stage {
    func buildMusic() {
        let p = Panel("music", "Music", 0.94, 0.56, px: 1400); p.home = V2(0, 0.05); p.dist = 1.35; p.corner = 0.036; p.fixedShape = true
        p.onOpen = { [weak self] in self?.tunes.read(ask: true) }; add(p) { [weak self] p in self?.drawMusic(p) }
        p.onScroll = { [weak self] d in guard let self else { return }; self.tuneSlide += d.y; if abs(self.tuneSlide) > 0.16 { let n = self.tuneSlide > 0 ? 1 : -1; self.tuneSlide = 0; self.tuneRow = max(0, self.tuneRow + n); self.redraw("music") } }
        tunes.onChange = { [weak self] in self?.redraw("music"); self?.redraw("home") }
    }
    private func drawMusic(_ p: Pen) {
        let M: CGFloat = 40, names = ["Albums", "Songs", "Playlists"], icons = ["square.stack", "music.note", "music.note.list"], low = p.h - 148
        p.text("Music", M + 22, 74, 44, .semibold)
        for (i, n) in names.enumerated() {
            let r = CGRect(x: M, y: 128 + CGFloat(i) * 84, width: 264, height: 74); if tuneTab == i { p.card(r, 26, 1.5) }
            p.symbol(icons[i], r.minX + 42, r.midY, 30, p.ink); p.text(n, r.minX + 84, r.midY, 31, tuneTab == i ? .semibold : .regular)
            p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.tuneTab = i; self?.tuneRow = 0 })
        }
        // other places you listen stay one press away
        p.text("On the web", M + 22, 424, 24, .medium, p.soft)
        for (i, n) in ["Spotify", "YouTube Music", "SoundCloud"].enumerated() { if let a = WebApp.all.first(where: { $0.name == n }) {
            let r = CGRect(x: M, y: 452 + CGFloat(i) * 70, width: 264, height: 62); p.site(CGRect(x: r.minX + 20, y: r.midY - 21, width: 42, height: 42), a.name, a.url, a.a, a.b) { [weak self] in self?.redraw("music") }
            p.text(n, r.minX + 84, r.midY, 27, .regular, max: 176); p.hits.append(Hit(rect: r, repeats: false) { [weak self] in self?.openWeb(a) })
        } }
        let all = [tunes.albums, tunes.songs, tunes.lists][tuneTab], X: CGFloat = 340, W = p.w - X - M, g: CGFloat = 24, cw = (W - g * 4) / 5, ch = cw + 78
        if all.isEmpty {
            let t = tunes.allowed == false ? ("Music is off for Overlay", "iPhone Settings, Apps, Overlay, Media and Apple Music.") : !tunes.loaded ? ("Looking for your music", "Allow it if your phone asks.") : ("Nothing in your Apple Music library yet", "Songs you add in the Music app show up here. Or use one of the sites on the left.")
            p.symbol("music.note", X + W / 2, 236, 84, p.soft); p.text(t.0, X + W / 2, 344, 42, .medium, align: 1, max: W); p.text(t.1, X + W / 2, 398, 28, .regular, p.soft, align: 1, max: W)
        } else {
            let rows = (all.count + 4) / 5, most = max(0, rows - 2); tuneRow = min(tuneRow, most); p.text(names[tuneTab], X, 74, 38, .semibold)
            if most > 0 {
                p.button(CGRect(x: p.w - M - 150, y: 42, width: 68, height: 64), "", size: 26, symbol: "chevron.up") { [weak self] in self?.tuneRow -= 1; self?.tuneRow = max(0, self?.tuneRow ?? 0) }
                p.button(CGRect(x: p.w - M - 68, y: 42, width: 68, height: 64), "", size: 26, symbol: "chevron.down") { [weak self] in self?.tuneRow += 1 }
            }
            for (i, q) in all.dropFirst(tuneRow * 5).prefix(10).enumerated() {
                let r = CGRect(x: X + CGFloat(i % 5) * (cw + g), y: 122 + CGFloat(i / 5) * (ch - 4), width: cw, height: cw)
                if let a = tunes.art(q) { p.photo(r, 26, a, shade: 0) } else { p.card(r, 26); p.symbol("music.note", r.midX, r.midY, 52, p.soft) }
                if !tunes.title.isEmpty, q.title == tunes.title { p.dot(r.maxX - 30, r.maxY - 30, 21, .white); p.symbol(tunes.playing ? "waveform" : "pause.fill", r.maxX - 30, r.maxY - 30, 20, UIColor(white: 0.1, alpha: 1), weight: .semibold) }
                p.text(q.title, r.minX + 4, r.maxY + 24, 25, .medium, max: cw - 8); p.text(q.by, r.minX + 4, r.maxY + 53, 21, .regular, p.soft, max: cw - 8)
                p.hits.append(Hit(rect: CGRect(x: r.minX, y: r.minY, width: cw, height: ch - 12), repeats: false) { [weak self] in self?.tunes.play(q) })
            }
        }
        playing(p, CGRect(x: X - 20, y: low, width: W + 20, height: 112))
    }
    /// what's playing, with its controls
    private func playing(_ p: Pen, _ r: CGRect) {
        p.card(r, r.height / 2, 1.5); let c = CGRect(x: r.minX + 16, y: r.minY + 16, width: 80, height: 80), on = !tunes.title.isEmpty
        if let i = tunes.cover { p.photo(c, 40, i, shade: 0) } else { p.card(c, 40); p.symbol("music.note", c.midX, c.midY, 34, p.soft) }
        p.text(on ? tunes.title : "Nothing playing", c.maxX + 24, r.midY - (on ? 18 : 0), 29, .semibold, max: 280); if on { p.text(tunes.by, c.maxX + 24, r.midY + 20, 23, .regular, p.soft, max: 280) }
        let x = c.maxX + 330; for (i, s) in ["backward.fill", tunes.playing ? "pause.fill" : "play.fill", "forward.fill"].enumerated() { p.button(CGRect(x: x + CGFloat(i) * 88, y: r.midY - 39, width: 78, height: 78), "", on: i == 1, size: 32, symbol: s) { [weak self] in i == 1 ? self?.tunes.toggle() : self?.tunes.skip(i - 1) } }
        let a = x + 300, w = r.maxX - 54 - a, all = tunes.length; if w > 80, all > 1 {
            let v = tuneDrag ?? tunes.at / all; func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }
            p.slider(a, r.midY - 8, w, CGFloat(v)); p.text(clock(v * all), a, r.midY + 28, 20, .medium, p.soft); p.text(clock(all), a + w, r.midY + 28, 20, .medium, p.soft, align: 2)
            p.hits.append(Hit(rect: CGRect(x: a - 10, y: r.minY + 8, width: w + 20, height: r.height - 16), repeats: false, action: {}, slide: { [weak self] d in guard let self else { return }; let n = min(0.995, max(0, (self.tuneDrag ?? self.tunes.at / all) + Double(d.x))); self.tuneDrag = n; self.tuneDragAt = CACurrentMediaTime() }))
        }
    }
    /// follows the song along, and jumps to where you let go of the line
    func tuneTick(_ now: Double) {
        if let d = tuneDrag, now - tuneDragAt > 0.35 { tunes.seek(d * tunes.length); tuneDrag = nil }
        if by["music"]?.open == true, tunes.playing { redraw("music") }
    }
}
