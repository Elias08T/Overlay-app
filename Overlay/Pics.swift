import ImageIO
import UIKit

/// Pictures from the internet: posters, covers and the real icons of the sites you use. Fetched once, kept on the phone, and drawn when they arrive.
@MainActor final class Pics {
    static let all = Pics()
    private var kept: [String: UIImage] = [:], order: [String] = [], asked: [String: Double] = [:], waiting: [String: [() -> Void]] = [:], bad: Set<String> = []
    /// better icons that pages told us about
    private var better: [String: String] = UserDefaults.standard.dictionary(forKey: "icons") as? [String: String] ?? [:]
    nonisolated static let net: URLSession = {
        let c = URLSessionConfiguration.default; c.urlCache = URLCache(memoryCapacity: 8 << 20, diskCapacity: 220 << 20); c.requestCachePolicy = .returnCacheDataElseLoad; c.timeoutIntervalForRequest = 20; return URLSession(configuration: c)
    }()
    /// the picture if it's here. If not it's fetched, and then runs when it lands
    func get(_ u: String, _ most: Int = 700, _ then: @escaping () -> Void) -> UIImage? {
        if let i = kept[u] { return i }; if bad.contains(u) { return nil }
        waiting[u, default: []].append(then); if waiting[u]!.count > 1 { return nil }
        guard let url = URL(string: u) else { bad.insert(u); return nil }
        Pics.net.dataTask(with: url) { d, a, _ in
            var i: CGImage?
            if let d, (a as? HTTPURLResponse)?.statusCode == 200, let s = CGImageSourceCreateWithData(d as CFData, nil) {
                let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: most, kCGImageSourceShouldCacheImmediately: true]
                i = CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary)
            }
            let got = i; DispatchQueue.main.async { self.land(u, got.map { UIImage(cgImage: $0) }) }
        }.resume()
        return nil
    }
    private func land(_ u: String, _ i: UIImage?) {
        if let i { kept[u] = i; order.append(u); if order.count > 110 { for o in order.prefix(25) { kept[o] = nil }; order.removeFirst(25) } } else { bad.insert(u) }
        let w = waiting.removeValue(forKey: u) ?? []; w.forEach { $0() }
    }
    /// a site's own icon, the one it gives an iPhone home screen
    func icon(_ site: String, _ then: @escaping () -> Void) -> UIImage? {
        guard let h = URL(string: site)?.host else { return nil }
        let known = WebApp.all.contains { $0.url.contains("//" + h) } || Browser.start.contains { $0.2.contains("//" + h) } || h.hasSuffix("netflix.com")
        for u in [Pics.fixed[h], better[h], "https://\(h)/apple-touch-icon.png", "https://\(h)/apple-touch-icon-precomposed.png", known ? "https://www.google.com/s2/favicons?sz=128&domain=\(h)" : nil].compactMap({ $0 }) where !bad.contains(u) {
            guard let i = get(u, 180, then) else { return nil }
            if i.size.width >= (u.contains("s2/favicons") ? 32 : 56) { return i }; bad.insert(u)
        }
        return nil
    }
    /// Google's apps all share one icon unless you ask for each by name
    private static let fixed: [String: String] = ["mail.google.com": "gmail", "calendar.google.com": "calendar", "docs.google.com": "docs", "drive.google.com": "drive"].mapValues { "https://ssl.gstatic.com/images/branding/product/2x/\($0)_2020q4_48dp.png" }
    func learn(_ host: String, _ u: String) { if better[host] != u, u.hasPrefix("https://") { better[host] = u; if better.count < 300 { UserDefaults.standard.set(better, forKey: "icons") } } }
}

extension Pen {
    /// an app icon for a site: its own picture, or its letter until that arrives
    @MainActor func site(_ r: CGRect, _ name: String, _ url: String, _ a: UInt32, _ b: UInt32, _ then: @escaping () -> Void) {
        let p = iconPath(r), i = Pics.all.icon(url, then)
        if s.iconStyle > 0 { plate(r, RGB(hex: a), RGB(hex: b)); if let i { let q = r.insetBy(dx: r.width * 0.2, dy: r.width * 0.2); c.saveGState(); rounded(q, q.width * 0.2).addClip(); i.draw(in: q); c.restoreGState() } else { text(String(name.prefix(1)), r.midX, r.midY, r.width * 0.5, .semibold, .white, align: 1) }; return }
        c.saveGState(); p.addClip()
        if let i { UIColor.white.setFill(); p.fill(); i.draw(in: url.contains("google.com") ? r.insetBy(dx: r.width * 0.16, dy: r.width * 0.16) : r) }
        else if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [RGB(hex: a).ui().cgColor, RGB(hex: b).ui().cgColor] as CFArray, locations: [0, 1]) { c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: []) }
        c.restoreGState(); if i == nil { text(String(name.prefix(1)), r.midX, r.midY, r.width * 0.5, .semibold, .white, align: 1) }
    }
    /// words over several lines. Gives back where the next thing can go
    @discardableResult func words(_ t: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ wide: CGFloat, _ most: Int, _ weight: UIFont.Weight = .regular, _ color: UIColor? = nil) -> CGFloat {
        let f = font(size, weight); var lines: [String] = [], l = ""
        for w in t.split(separator: " ") { let n = l.isEmpty ? String(w) : l + " " + w; if width(n, f) > wide, !l.isEmpty { lines.append(l); l = String(w); if lines.count == most { break } } else { l = n } }
        if lines.count < most, !l.isEmpty { lines.append(l) } else if lines.count == most { lines[most - 1] = String(lines[most - 1].dropLast(1)) + "…" }
        for (i, q) in lines.enumerated() { text(q, x, y + CGFloat(i) * size * 1.32 + size * 0.6, size, weight, color, max: wide + 20) }
        return y + CGFloat(lines.count) * size * 1.32
    }
    /// a row of choices in one shape, with a bright pill on the one you're on
    func choices(_ r: CGRect, _ all: [String], _ at: Int, size: CGFloat = 29, bare: Bool = false, _ pick: @escaping (Int) -> Void) {
        if !bare { card(r, r.height / 2, 0.8) }; let w = (r.width - 12) / CGFloat(all.count)
        for (i, t) in all.enumerated() {
            let q = CGRect(x: r.minX + 6 + CGFloat(i) * w, y: r.minY + 6, width: w, height: r.height - 12)
            if i == at { UIColor(white: 1, alpha: 0.94).setFill(); rounded(q, q.height / 2).fill() }
            text(t, q.midX, q.midY, size, i == at ? .semibold : .medium, i == at ? UIColor(white: 0.1, alpha: 1) : ink, align: 1, max: w - 22)
            hits.append(Hit(rect: q, repeats: false) { pick(i) })
        }
    }
}
