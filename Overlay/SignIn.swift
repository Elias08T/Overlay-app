import UIKit
import simd

/// Signing in with your real keyboard. Overlay pauses, you take the phone out, sign in on the flat page, and put it back.
final class SignIn: UIView {
    let bar = UIView(), host = UILabel(), note = UILabel(), done = UIButton(configuration: .filled()), back = UIButton(configuration: .plain())
    let cover = UIView(), coverText = UILabel(), coverNote = UILabel()
    private(set) var deck: UIView?
    var onDone: (() -> Void)?, onBack: (() -> Void)?, onReady: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]; backgroundColor = .black
        bar.backgroundColor = UIColor(white: 0.09, alpha: 1); addSubview(bar)
        host.font = .systemFont(ofSize: 16, weight: .semibold); host.textColor = .white; host.textAlignment = .center
        note.font = .systemFont(ofSize: 12); note.textColor = UIColor(white: 1, alpha: 0.65); note.textAlignment = .center
        done.configuration?.title = "Done"; done.configuration?.cornerStyle = .capsule; done.configuration?.baseBackgroundColor = .white; done.configuration?.baseForegroundColor = .black
        back.configuration?.title = "Back"; back.configuration?.baseForegroundColor = .white
        done.addAction(UIAction { [weak self] _ in self?.onDone?() }, for: .touchUpInside); back.addAction(UIAction { [weak self] _ in self?.onBack?() }, for: .touchUpInside)
        for v in [back, host, note, done] as [UIView] { bar.addSubview(v) }
        cover.backgroundColor = .black; cover.isHidden = true; addSubview(cover)
        coverText.font = .systemFont(ofSize: 30, weight: .light); coverText.textColor = .white; coverText.textAlignment = .center
        coverNote.font = .systemFont(ofSize: 16); coverNote.textColor = UIColor(white: 1, alpha: 0.65); coverNote.textAlignment = .center
        cover.addSubview(coverText); cover.addSubview(coverNote)
        cover.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(ready)))
    }
    required init?(coder: NSCoder) { nil }
    func hold(_ d: UIView) { deck = d; insertSubview(d, belowSubview: cover); setNeedsLayout() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let s = safeAreaInsets, w = bounds.width, h = bounds.height, top = s.top + 52
        bar.frame = CGRect(x: 0, y: 0, width: w, height: top)
        back.frame = CGRect(x: s.left + 8, y: s.top + 6, width: 90, height: 40); done.frame = CGRect(x: w - s.right - 108, y: s.top + 6, width: 100, height: 40)
        host.frame = CGRect(x: s.left + 120, y: s.top + 6, width: w - s.left - s.right - 240, height: 22); note.frame = CGRect(x: s.left + 120, y: s.top + 28, width: w - s.left - s.right - 240, height: 17)
        deck?.frame = CGRect(x: s.left, y: top, width: w - s.left - s.right, height: max(1, h - top))
        cover.frame = bounds; coverText.frame = CGRect(x: 20, y: h / 2 - 44, width: w - 40, height: 42); coverNote.frame = CGRect(x: 20, y: h / 2 + 6, width: w - 40, height: 26)
    }
    @objc private func ready() { onReady?() }
}

extension Stage {
    /// a page is asking for a password
    func asksToSignIn(_ b: Browser, _ wants: Bool, _ host: String, _ touched: Bool) {
        if let v = signView { v.note.text = wants ? "Use your own keyboard. Overlay never reads what you type." : "No password box here anymore. If you're signed in, tap Done."; v.host.text = host; return }
        guard wants, helloAt == nil, game.part == .off, by["setup"]?.open != true, by["signin"]?.open != true else { return }
        let now = CACurrentMediaTime(); if !touched, now - (signAsked[host] ?? -9999) < 900 { return }
        signAsked[host] = now; askToSignIn(b)
    }
    func askToSignIn(_ b: Browser) {
        signing = b; if player.rate > 0 { player.pause() }
        show("keys", false); show("signin", true); by["signin"]?.repaint(set)
    }
    func drawSignIn(_ p: Pen) {
        p.symbol("iphone.and.arrow.forward", p.w / 2, 84, 74, p.accent)
        p.text("Take your phone out to sign in", p.w / 2, 184, 52, .medium, align: 1, max: p.w - 80)
        let h = signing?.address ?? ""; p.text(h.isEmpty ? "Overlay is paused and will wait for you." : "\(h) wants you to sign in. Overlay is paused.", p.w / 2, 252, 33, .regular, p.soft, align: 1, max: p.w - 80)
        p.text("Tap the screen once it's out.", p.w / 2, 300, 33, .regular, p.soft, align: 1, max: p.w - 80)
        p.button(CGRect(x: p.w / 2 - 350, y: p.h - 130, width: 336, height: 96), "It's out", on: true, size: 36) { [weak self] in self?.beginSignIn() }
        p.button(CGRect(x: p.w / 2 + 14, y: p.h - 130, width: 336, height: 96), "Not now", size: 36) { [weak self] in self?.signing = nil; self?.show("signin", false) }
    }
    func beginSignIn() {
        guard signView == nil, let b = signing else { return }; QuietKeyboard(false); b.inHand = true; gfx.inStep = false; pair.off(browser.deck, browser.now); view.insertSubview(pair, belowSubview: mtk); direct = false
        by["signin"]?.open = false
        let v = SignIn(frame: view.bounds); signView = v
        v.host.text = b.address; v.note.text = "Use your own keyboard. Overlay never reads what you type."
        v.onBack = { [weak b] in guard let b else { return }; if b.web.canGoBack || b.tabs.count > 1 { b.back(); if b.home { b.home = false } } }
        v.onDone = { [weak self] in self?.putBack() }; v.onReady = { [weak self] in self?.endSignIn() }
        view.addSubview(v); v.hold(b.deck); mtk.isPaused = true; mtk.isHidden = true; split = false
    }
    /// time to get the phone back in, or a tap to start right away
    func putBack() {
        guard let v = signView, v.cover.isHidden else { return }
        _ = view.endEditing(true); v.cover.isHidden = false; v.coverText.text = "Put your phone back in the viewer"
        var n = 10; v.coverNote.text = "Starting in \(n). Tap to start now."
        signTimer?.invalidate()
        signTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in MainActor.assumeIsolated {
            n -= 1; self?.signView?.coverNote.text = "Starting in \(n). Tap to start now."; if n <= 0 { t.invalidate(); self?.endSignIn() }
        } }
    }
    func endSignIn() {
        guard let v = signView, let b = signing else { return }; b.inHand = false
        _ = view.endEditing(true); QuietKeyboard(true); signTimer?.invalidate(); signTimer = nil; signView = nil; signing = nil
        b.deck.removeFromSuperview(); seat(b); v.removeFromSuperview()
        mtk.isHidden = false; mtk.isPaused = false; split = true; sheet.isHidden = true; becomeFirstResponder()
        let id = b === claude ? "claude" : "web"; show(id, true); typingTo = id; backAt = CACurrentMediaTime(); redraw("webbar")
    }
}
