import Foundation

/// Reads a written sum or equation and works it out. Made here, so nothing leaves the phone.
struct Solver {
    private var s: [Character], i = 0, x: Double
    private init(_ t: String, _ x: Double) { s = Array(t); self.x = x }

    /// what handwriting readers often get wrong, put right
    static func clean(_ raw: String) -> String {
        var t = raw.replacingOccurrences(of: " ", with: "")
        for (a, b) in [("−", "-"), ("–", "-"), ("—", "-"), ("_", "-"), ("×", "*"), ("·", "*"), ("•", "*"), ("÷", "/"), (":", "/"), ("²", "^2"), ("³", "^3"), ("√", "r"), ("π", "p"), ("X", "x"), ("χ", "x"), ("O", "0"), ("o", "0"), ("I", "1"), ("l", "1"), ("|", "1"), ("S", "5"), ("t", "+"), ("†", "+"), ("[", "("), ("]", ")"), ("{", "("), ("}", ")"), (",", "")] { t = t.replacingOccurrences(of: a, with: b) }
        // an x between two numbers means times
        var c = Array(t); for i in c.indices where c[i] == "x" && i > 0 && i + 1 < c.count && (c[i - 1].isNumber || c[i - 1] == ")") && (c[i + 1].isNumber || c[i + 1] == "(" || c[i + 1] == ".") { c[i] = "*" }
        return String(c)
    }
    private static func value(_ t: String, _ x: Double = 0) -> Double? {
        var p = Solver(t, x); guard !t.isEmpty, let v = p.sum(0), p.i == p.s.count, v.isFinite else { return nil }; return v
    }
    private mutating func take(_ c: Character) -> Bool { if i < s.count, s[i] == c { i += 1; return true }; return false }
    private mutating func sum(_ d: Int) -> Double? {
        guard d < 40, var v = product(d) else { return nil }
        while true { if take("+") { guard let b = product(d) else { return nil }; v += b } else if take("-") { guard let b = product(d) else { return nil }; v -= b } else { return v } }
    }
    private mutating func product(_ d: Int) -> Double? {
        guard var v = signed(d) else { return nil }
        while true {
            if take("*") { guard let b = signed(d) else { return nil }; v *= b }
            else if take("/") { guard let b = signed(d), b != 0 else { return nil }; v /= b }
            else if i < s.count, s[i] == "x" || s[i] == "(" || s[i] == "r" || s[i] == "p" { guard let b = power(d) else { return nil }; v *= b }   // 2x, 3(4)
            else { return v }
        }
    }
    private mutating func signed(_ d: Int) -> Double? { guard d < 40 else { return nil }; if take("-") { return signed(d + 1).map { -$0 } }; if take("+") { return signed(d + 1) }; return power(d) }
    private mutating func power(_ d: Int) -> Double? { guard let b = atom(d) else { return nil }; if take("^") { guard let e = signed(d + 1) else { return nil }; return pow(b, e) }; return b }
    private mutating func atom(_ d: Int) -> Double? {
        if take("(") { guard let v = sum(d + 1), take(")") else { return nil }; return v }
        if take("r") { guard let v = atom(d + 1), v >= 0 else { return nil }; return v.squareRoot() }
        if take("x") { return x }; if take("p") { return .pi }
        let a = i; while i < s.count, s[i].isASCII && s[i].isNumber || s[i] == "." { i += 1 }
        return a < i ? Double(String(s[a..<i])) : nil
    }
    static func nice(_ v: Double) -> String {
        if abs(v - v.rounded()) < 1e-9, abs(v) < 1e15 { return String(Int64(v.rounded())) }
        return String(format: "%.6g", v)
    }
    /// the whole line, ready to show: what it read, and the answer. nil when it can't be sure
    static func solve(_ raw: String) -> (read: String, answer: String)? {
        let t = clean(raw), side = t.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
        let show = side[0].replacingOccurrences(of: "*", with: " × ").replacingOccurrences(of: "/", with: " ÷ ").replacingOccurrences(of: "+", with: " + ").replacingOccurrences(of: "r", with: "√").replacingOccurrences(of: "p", with: "π")
        if !t.contains("x") {
            guard side.count == 2, side[0].contains(where: { "+-*/^r(p".contains($0) }), let v = value(side[0]) else { return nil }
            if side[1].isEmpty { return (show, nice(v)) }
            guard let w = value(side[1]) else { return nil }; return (show, abs(v - w) < 1e-9 * max(1, abs(v)) ? "true" : "not equal")
        }
        // an equation in x: a straight line or a parabola, checked at extra points so nothing else slips through
        guard side.count == 2, !side[1].isEmpty else { return nil }
        func f(_ x: Double) -> Double? { guard let a = value(side[0], x), let b = value(side[1], x) else { return nil }; return a - b }
        guard let c = f(0), let p = f(1), let n = f(-1), let q = f(2), let r = f(-3) else { return nil }
        let a = (p + n) / 2 - c, b = (p - n) / 2, big = max(1, abs(q), abs(r))
        guard abs(4 * a + 2 * b + c - q) < 1e-7 * big, abs(9 * a - 3 * b + c - r) < 1e-7 * big else { return nil }
        if abs(a) < 1e-10 { guard abs(b) > 1e-10 else { return (t, abs(c) < 1e-10 ? "any x" : "no answer") }; return (t, "x = " + nice(-c / b + 0)) }
        let k = b * b - 4 * a * c; if k < -1e-10 { return (t, "no real answer") }
        let z = max(0, k).squareRoot(), u = (-b - z) / (2 * a), w = (-b + z) / (2 * a)
        return (t, abs(u - w) < 1e-9 ? "x = " + nice(u) : "x = " + nice(min(u, w)) + " or " + nice(max(u, w)))
    }
}
