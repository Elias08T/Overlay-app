import Network
import UIKit
import Metal
import simd

/// Your laptop's screen, with a pointer and keyboard that really work it. The laptop dials in with the number shown here.
final class Laptop {
    private let queue = DispatchQueue(label: "laptop", qos: .userInteractive)
    private var listener: NWListener?, link: NWConnection?
    private let a: Canvas, b: Canvas
    private var odd = false, tries = 0, lastMove = 0.0, lastSpot = V2(-1, -1)
    private let lock = NSLock()
    private var shown: MTLTexture?
    private(set) var aspect: Float = 1.78
    private(set) var connected = false
    let pin = String(format: "%06d", Int.random(in: 0...999999))
    var onChange: (() -> Void)?
    static let port: UInt16 = 48123

    init(device: MTLDevice, queue q: MTLCommandQueue) { a = Canvas(device: device, queue: q); b = Canvas(device: device, queue: q) }
    var texture: MTLTexture? { lock.lock(); defer { lock.unlock() }; return shown }

    /// this phone's address on your Wi-Fi
    static var address: String {
        var out = "", p: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&p) == 0 else { return "" }
        var i = p
        while let q = i {
            if let s = q.pointee.ifa_addr, s.pointee.sa_family == UInt8(AF_INET), String(cString: q.pointee.ifa_name) == "en0" {
                var h = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(s, socklen_t(s.pointee.sa_len), &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST)
                out = String(cString: h)
            }
            i = q.pointee.ifa_next
        }
        freeifaddrs(p)
        return out
    }
    func listen() {
        guard listener == nil, let port = NWEndpoint.Port(rawValue: Laptop.port) else { return }
        let t = NWProtocolTCP.Options(); t.noDelay = true
        listener = try? NWListener(using: NWParameters(tls: nil, tcp: t), on: port)
        listener?.newConnectionHandler = { [weak self] c in self?.meet(c) }
        listener?.start(queue: queue)
    }
    private func meet(_ c: NWConnection) {
        guard tries < 8 else { c.cancel(); return }
        c.start(queue: queue)
        // the first 14 bytes must be our word and the six numbers
        c.receive(minimumIncompleteLength: 14, maximumLength: 14) { [weak self] d, _, _, _ in
            guard let self, let d, String(data: d, encoding: .utf8) == "OVERLAY " + self.pin else { self?.tries += 1; c.cancel(); return }
            self.tries = 0; self.link?.cancel(); self.link = c; self.set(true)
            c.send(content: Data("OK\n".utf8), completion: .contentProcessed { _ in })
            self.head(c)
        }
        c.stateUpdateHandler = { [weak self] s in
            guard let self, self.link === c else { return }
            switch s { case .failed, .cancelled: self.link = nil; self.set(false); default: break }
        }
    }
    private func set(_ on: Bool) { DispatchQueue.main.async { self.connected = on; self.onChange?() } }
    private func drop(_ c: NWConnection) { c.cancel(); if link === c { link = nil; set(false) } }
    private func head(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] d, _, end, e in
            guard let self, let d, d.count == 4, e == nil else { self?.drop(c); return }
            let n = d.reduce(0) { $0 << 8 | Int($1) }
            guard n > 0, n < 12_000_000 else { self.drop(c); return }
            self.body(c, n, Data())
            _ = end
        }
    }
    private func body(_ c: NWConnection, _ n: Int, _ had: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: n - had.count) { [weak self] d, _, _, e in
            guard let self, let d, e == nil else { self?.drop(c); return }
            let all = had + d
            if all.count < n { self.body(c, n, all); return }
            if let i = UIImage(data: all)?.cgImage {
                let k = self.odd ? self.a : self.b; self.odd.toggle()
                k.draw(width: i.width, height: i.height) { _ in UIImage(cgImage: i).draw(in: CGRect(x: 0, y: 0, width: i.width, height: i.height)) }
                self.lock.lock(); self.shown = k.texture; self.lock.unlock()
                self.aspect = Float(i.width) / Float(max(1, i.height))
            }
            self.say("A")
            self.head(c)
        }
    }
    private func say(_ t: String) { link?.send(content: Data((t + "\n").utf8), completion: .contentProcessed { _ in }) }
    func point(_ u: V2, now: Double, force: Bool = false) {
        guard force || (now - lastMove > 1 / 60 && simd_length(u - lastSpot) > 0.0006) else { return }
        lastMove = now; lastSpot = u; say("M \(Int(u.x * 10000)) \(Int(u.y * 10000))")
    }
    func press(_ down: Bool) { say(down ? "D" : "U") }
    func rightClick() { say("R") }
    func wheel(_ n: Int) { say("W \(n)") }
    func type(_ t: String) { say("T " + Data(t.utf8).base64EncodedString()) }
    func key(_ k: String) { say("K " + k) }
}
