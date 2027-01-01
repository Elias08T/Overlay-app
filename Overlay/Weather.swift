import CoreLocation
import UIKit
import simd

/// The weather where you are. Your place is only used to ask for the forecast, rounded to about a kilometre, and isn't kept anywhere else.
@MainActor final class Sky: NSObject, CLLocationManagerDelegate {
    struct Hour { let at: Date, temp: Double, code: Int, day: Bool }
    struct Day { let at: Date, low: Double, high: Double, code: Int, rain: Int }
    private let where1 = CLLocationManager()
    var onChange: (() -> Void)?
    private(set) var place = UserDefaults.standard.string(forKey: "skyPlace") ?? "", temp: Double?, feels = 0.0, wind = 0.0, wet = 0, code = 0, bright = true, hours: [Hour] = [], days: [Day] = [], rise: Date?, set: Date?, off = false, failed = false
    private var asked: Date?
    nonisolated static var us: Bool { Locale.current.measurementSystem == .us }

    override init() { super.init(); where1.delegate = self; where1.desiredAccuracy = kCLLocationAccuracyKilometer }
    var allowed: Bool { [.authorizedWhenInUse, .authorizedAlways].contains(where1.authorizationStatus) }
    /// asks for a fresh forecast if this one is old. Only asks to use your location when you open the weather yourself
    func read(ask: Bool = false) {
        #if targetEnvironment(simulator)
        if temp == nil { pretend() }; return
        #else
        if let a = asked, Date().timeIntervalSince(a) < 1200, temp != nil { return }
        if allowed { where1.requestLocation() } else if where1.authorizationStatus == .notDetermined { if ask { where1.requestWhenInUseAuthorization() } } else { off = true; onChange?() }
        #endif
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { Task { @MainActor in if self.allowed { self.off = false; self.where1.requestLocation() } else if self.where1.authorizationStatus == .denied { self.off = true }; self.onChange?() } }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { Task { @MainActor in if self.temp == nil { self.failed = true; self.onChange?() } } }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let q = l.last else { return }
        Task { @MainActor in
            let a = (q.coordinate.latitude * 100).rounded() / 100, b = (q.coordinate.longitude * 100).rounded() / 100; self.load(a, b)
            if let p = try? await CLGeocoder().reverseGeocodeLocation(q).first { self.place = p.locality ?? p.name ?? ""; UserDefaults.standard.set(self.place, forKey: "skyPlace"); self.onChange?() }
        }
    }
    func load(_ a: Double, _ b: Double) {
        asked = Date(); let us = Sky.us
        let s = "https://api.open-meteo.com/v1/forecast?latitude=\(a)&longitude=\(b)&current=temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m&hourly=temperature_2m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset&timezone=auto&timeformat=unixtime&forecast_days=7" + (us ? "&temperature_unit=fahrenheit&wind_speed_unit=mph" : "")
        guard let u = URL(string: s) else { return }
        URLSession.shared.dataTask(with: u) { d, _, _ in
            let j = d.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]; DispatchQueue.main.async { MainActor.assumeIsolated { self.take(j) } }
        }.resume()
    }
    func take(_ j: [String: Any]?) {
        guard let j, let c = j["current"] as? [String: Any], let t = num(c["temperature_2m"]) else { failed = temp == nil; asked = nil; onChange?(); return }
        failed = false; temp = t; feels = num(c["apparent_temperature"]) ?? t; wind = num(c["wind_speed_10m"]) ?? 0; code = Int(num(c["weather_code"]) ?? 0); bright = num(c["is_day"]) != 0
        func list(_ k: String, _ n: String) -> [Double] { ((j[k] as? [String: Any])?[n] as? [Any] ?? []).map { num($0) ?? 0 } }
        let ht = list("hourly", "time"), hv = list("hourly", "temperature_2m"), hc = list("hourly", "weather_code"), hd = list("hourly", "is_day"), now = Date().timeIntervalSince1970
        hours = ht.indices.filter { ht[$0] > now - 3600 && $0 < hv.count && $0 < hc.count && $0 < hd.count }.prefix(24).map { Hour(at: Date(timeIntervalSince1970: ht[$0]), temp: hv[$0], code: Int(hc[$0]), day: hd[$0] != 0) }
        let dt = list("daily", "time"), lo = list("daily", "temperature_2m_min"), hi = list("daily", "temperature_2m_max"), dc = list("daily", "weather_code"), dr = list("daily", "precipitation_probability_max")
        days = dt.indices.filter { $0 < lo.count && $0 < hi.count && $0 < dc.count }.map { Day(at: Date(timeIntervalSince1970: dt[$0]), low: lo[$0], high: hi[$0], code: Int(dc[$0]), rain: $0 < dr.count ? Int(dr[$0]) : 0) }
        wet = days.first?.rain ?? 0; rise = list("daily", "sunrise").first.map { Date(timeIntervalSince1970: $0) }; set = list("daily", "sunset").first.map { Date(timeIntervalSince1970: $0) }; onChange?()
    }
    private func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    /// what it's called, its picture, and how it looks: cloud, rain, snow, storm
    nonisolated static func look(_ c: Int, _ day: Bool = true) -> (String, String, V4) {
        switch c {
        case 0: return (day ? "Sunny" : "Clear", day ? "sun.max.fill" : "moon.stars.fill", V4(0, 0, 0, 0))
        case 1: return (day ? "Mostly sunny" : "Mostly clear", day ? "sun.max.fill" : "moon.fill", V4(0.24, 0, 0, 0))
        case 2: return ("Partly cloudy", day ? "cloud.sun.fill" : "cloud.moon.fill", V4(0.5, 0, 0, 0))
        case 3: return ("Cloudy", "cloud.fill", V4(0.95, 0, 0, 0))
        case 45, 48: return ("Foggy", "cloud.fog.fill", V4(1, 0, 0, 0))
        case 51...57: return ("Drizzle", "cloud.drizzle.fill", V4(0.9, 0.35, 0, 0))
        case 61...67, 80...82: return (c >= 80 ? "Showers" : "Rain", "cloud.rain.fill", V4(1, c == 65 || c == 82 ? 1 : 0.7, 0, 0))
        case 71...77, 85, 86: return ("Snow", "cloud.snow.fill", V4(0.85, 0, c == 75 || c == 86 ? 1 : 0.7, 0))
        case 95...99: return ("Storms", "cloud.bolt.rain.fill", V4(1, 0.85, 0, 1))
        default: return ("", "cloud.fill", V4(0.6, 0, 0, 0))
        }
    }
    /// 0 in the night, 1 in the day, in between near sunrise and sunset
    var light: Float {
        guard let r = rise, let s = set else { return bright ? 1 : 0 }; let n = Date()
        func near(_ d: Date) -> Float { Float(n.timeIntervalSince(d) / 3600) }
        return n < s.addingTimeInterval(-5400) ? clamp(0.5 + near(r) * 0.6, 0, 1) : clamp(0.5 - near(s) * 0.6, 0, 1)
    }
    #if targetEnvironment(simulator)
    private func pretend() {
        place = "Home"; temp = 41; feels = 36; wind = 7; code = Int(ProcessInfo.processInfo.environment["OVERLAY_SKY"] ?? "2") ?? 2; bright = true; let n = Date()
        let hc = [2, 1, 0, 2, 3, 61]; hours = []
        for i in 0..<24 { let t: Double = 41 + 9 * sin(Double(i) * 0.4); hours.append(Hour(at: n.addingTimeInterval(Double(i) * 3600), temp: t, code: hc[i / 4 % 6], day: i < 6)) }
        let codes = [2, 0, 1, 3, 71, 73, 0]; days = []
        for i in 0..<7 { let low: Double = 22 + Double(i % 3) * 3, high: Double = 44 + Double(i % 4) * 4; days.append(Day(at: n.addingTimeInterval(Double(i) * 86400), low: low, high: high, code: codes[i], rain: i * 10)) }
        wet = 10; rise = n.addingTimeInterval(-18000); set = n.addingTimeInterval(18000); onChange?()
    }
    #endif
}

extension Stage {
    func buildWeather() {
        let p = Panel("weather", "Weather", 0.94, 0.54, px: 1400); p.home = V2(0, 0.05); p.dist = 1.35; p.corner = 0.036; p.fixedShape = true
        p.onOpen = { [weak self] in self?.sky.read(ask: true) }; add(p) { [weak self] p in self?.drawWeather(p) }
        sky.onChange = { [weak self] in guard let self else { return }; self.dressSky(); self.redraw("weather"); self.redraw("home") }; dressSky()
    }
    /// the sky behind the weather window and the one on your home screen
    func dressSky() {
        let k = Sky.look(sky.code, sky.bright).2, has = sky.temp != nil
        for id in ["weather", "home"] { by[id]?.sky = id == "home" && homePage != 0 ? nil : has ? k : V4(0.35, 0, 0, 0); by[id]?.skyDay = has ? sky.light : { let h = Calendar.current.component(.hour, from: Date()); return h > 7 && h < 17 ? 1 : h > 5 && h < 20 ? 0.5 : 0 }() }
    }
    func deg(_ t: Double) -> String { "\(Int(t.rounded()))°" }
    private func drawWeather(_ p: Pen) {
        let M: CGFloat = 54
        guard let t = sky.temp else {
            p.symbol("location.circle", p.w / 2, p.h * 0.34, 96, p.ink); p.text(sky.off ? "Location is off for Overlay" : sky.failed ? "Couldn't get the weather" : "Getting your weather", p.w / 2, p.h * 0.52, 52, .medium, align: 1)
            p.text(sky.off ? "iPhone Settings, Apps, Overlay, Location, While Using." : sky.failed ? "Check your internet." : "Allow location if your phone asks.", p.w / 2, p.h * 0.61, 32, .regular, p.soft, align: 1)
            if sky.failed { p.button(CGRect(x: p.w / 2 - 130, y: p.h * 0.7, width: 260, height: 84), "Try again", on: true, size: 33) { [weak self] in self?.sky.read(ask: true) } }; return
        }
        let now = Sky.look(sky.code, sky.bright), f = DateFormatter()
        p.symbol("location.fill", M + 12, 74, 27, p.ink); p.text(sky.place.isEmpty ? "Here" : sky.place, M + 42, 74, 36, .semibold, max: 500)
        p.text(deg(t), M - 8, 232, 214, .thin); p.text(now.0, M + 4, 372, 52, .medium, max: 560)
        p.text("Feels like \(deg(sky.feels)), wind \(Int(sky.wind.rounded())) \(Sky.us ? "mph" : "km/h"), \(sky.wet)% chance of rain or snow", M + 4, 428, 29, .regular, p.ink.withAlphaComponent(0.85), max: 800)
        // the next hours, as one line
        let a = CGRect(x: M - 14, y: 486, width: 834, height: p.h - 486 - 40), h = Array(sky.hours.prefix(16)); p.c.saveGState(); UIColor(white: 0.1, alpha: 0.16).setFill(); p.rounded(a, 44).fill(); p.c.restoreGState(); p.card(a, 44, 0.7)
        if h.count > 7 {
            let lo = h.map { $0.temp }.min()!, hi = max(lo + 4, h.map { $0.temp }.max()!), w = (a.width - 96) / CGFloat(h.count - 1)
            func at(_ i: Int) -> CGPoint { CGPoint(x: a.minX + 48 + CGFloat(i) * w, y: a.minY + 152 - CGFloat((h[i].temp - lo) / (hi - lo)) * 46) }
            let b = UIBezierPath(); b.move(to: at(0)); for i in 1..<h.count { let u = at(i - 1), v = at(i), m = (u.x + v.x) / 2; b.addCurve(to: v, controlPoint1: CGPoint(x: m, y: u.y), controlPoint2: CGPoint(x: m, y: v.y)) }
            b.lineWidth = 5; b.lineCapStyle = .round; UIColor(red: 1, green: 0.83, blue: 0.5, alpha: 1).setStroke(); b.stroke(); p.dot(at(0).x, at(0).y, 9, .white)
            f.setLocalizedDateFormatFromTemplate("j")
            for i in stride(from: 0, to: h.count, by: 2) { let q = at(i); p.text(deg(h[i].temp), q.x, a.minY + 60, 30, .semibold, align: 1); p.symbol(Sky.look(h[i].code, h[i].day).1, q.x, a.minY + 196, 31, .white, weight: .regular); p.text(i == 0 ? "Now" : f.string(from: h[i].at), q.x, a.maxY - 26, 24, .medium, p.soft, align: 1) }
        }
        // the week
        let r = CGRect(x: a.maxX + 24, y: 40, width: p.w - a.maxX - 24 - 40, height: p.h - 80), lo = sky.days.map { $0.low }.min() ?? 0, hi = max(lo + 1, sky.days.map { $0.high }.max() ?? 1), row = (r.height - 128) / 7
        UIColor(white: 0.1, alpha: 0.16).setFill(); p.rounded(r, 44).fill(); p.card(r, 44, 0.7)
        p.text("This week", r.minX + 34, r.minY + 50, 32, .semibold); f.setLocalizedDateFormatFromTemplate("EEE")
        for (i, d) in sky.days.prefix(7).enumerated() {
            let y = r.minY + 90 + (CGFloat(i) + 0.5) * row, x0 = r.minX + 222, w = r.width - 222 - 100
            p.text(i == 0 ? "Today" : f.string(from: d.at), r.minX + 34, y, 30, .medium); p.symbol(Sky.look(d.code).1, r.minX + 150, y, 31, .white, weight: .regular); p.text(deg(d.low), x0 - 8, y, 29, .regular, p.soft, align: 2)
            UIColor(white: 1, alpha: 0.2).setFill(); p.rounded(CGRect(x: x0 + 12, y: y - 5, width: w, height: 10), 5).fill()
            let u = CGFloat((d.low - lo) / (hi - lo)) * w, v = CGFloat((d.high - lo) / (hi - lo)) * w, bar = CGRect(x: x0 + 12 + u, y: y - 5, width: max(10, v - u), height: 10)
            p.c.saveGState(); p.rounded(bar, 5).addClip(); if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 0.5, green: 0.8, blue: 1, alpha: 1).cgColor, UIColor(red: 1, green: 0.82, blue: 0.45, alpha: 1).cgColor] as CFArray, locations: [0, 1]) { p.c.drawLinearGradient(g, start: CGPoint(x: x0, y: 0), end: CGPoint(x: x0 + w, y: 0), options: []) }; p.c.restoreGState()
            p.text(deg(d.high), r.maxX - 30, y, 29, .semibold, align: 2)
        }
        p.text("Weather data by Open-Meteo.com", r.midX, r.maxY - 22, 19, .regular, p.soft, align: 1)
    }
}
