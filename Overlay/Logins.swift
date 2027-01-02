import Foundation
import Security
import WebKit

/// Logins you chose to keep. They live in the iPhone's own Keychain, only on this phone, and never leave it.
enum Vault {
    private static func ask(_ host: String, _ user: String? = nil) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassInternetPassword, kSecAttrServer: host, kSecAttrLabel: "Overlay"]; if let user { q[kSecAttrAccount] = user }; return q
    }
    static func users(_ host: String) -> [String] {
        guard !host.isEmpty else { return [] }
        var q = ask(host), out: CFTypeRef?; q[kSecReturnAttributes] = true; q[kSecMatchLimit] = kSecMatchLimitAll
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let all = out as? [[String: Any]] else { return [] }
        return all.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
    }
    static func secret(_ host: String, _ user: String) -> String? {
        var q = ask(host, user), out: CFTypeRef?; q[kSecReturnData] = true
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func keep(_ host: String, _ user: String, _ word: String) -> Bool {
        drop(host, user); var q = ask(host, user); q[kSecValueData] = Data(word.utf8); q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    static func drop(_ host: String, _ user: String) { SecItemDelete(ask(host, user) as CFDictionary) }
}

extension Browser {
    /// Notices a login as you send it, from a place the site can't see. It's held for a moment so you can be asked, and thrown away unless you say yes
    static let notice = """
    (()=>{if(location.protocol!=='https:')return;const see=e=>{const r=e.getBoundingClientRect();return r.width>40&&r.height>8},names='input[autocomplete~=username],input[type=email],input[name=username],input[name=login],input[id*=user i],input[type=tel],input[type=text]';let was='';
    const look=()=>{const p=[...document.querySelectorAll('input[type=password]')].filter(e=>e.value&&see(e)).pop(),box=p&&p.form||document;let u=null;for(const q of names.split(',')){u=[...box.querySelectorAll(q)].find(e=>e.value&&(see(e)||e.autocomplete==='username'));if(u)break}
    if(!p&&!(u&&/username|email/.test(u.autocomplete+u.type)))return;const m=[u?u.value:'',p?p.value:''],k=m.join('\\n');if(k===was)return;was=k;webkit.messageHandlers.login.postMessage(m)};
    addEventListener('submit',look,true);addEventListener('click',e=>{const b=e.target.closest&&e.target.closest('button,input[type=submit],[role=button]');if(b)look()},true);addEventListener('keydown',e=>{if(e.key==='Enter')look()},true)})()
    """
    /// puts a login into the boxes that are showing. True when there was a password box for it
    static let filler = """
    const see=e=>{const r=e.getBoundingClientRect();return r.width>40&&r.height>8&&!e.disabled&&!e.readOnly},put=(e,v)=>{e.focus();Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,v);for(const t of ['input','change'])e.dispatchEvent(new Event(t,{bubbles:true}))};
    const p=[...document.querySelectorAll('input[type=password]')].find(see),box=p&&p.form||document;let u=null;for(const q of ['input[autocomplete~=username]','input[type=email]','input[name=username]','input[name=login]','input[id*=user i]','input[type=text]','input[type=tel]']){u=[...box.querySelectorAll(q)].find(see);if(u)break}
    if(u&&user)put(u,user);if(p)put(p,word);return !!p
    """
    /// where a login belongs: the exact site, and only over a safe connection
    var loginHost: String { web.url?.scheme == "https" ? address : "" }
    func fill(_ user: String) {
        let w = web, h = loginHost; guard !h.isEmpty, let word = Vault.secret(h, user) else { return }
        filling = nil
        w.callAsyncJavaScript(Browser.filler, arguments: ["user": user, "word": word], in: nil, in: .defaultClient) { [weak self] r in
            // some sites ask for the name first and the password on the next page
            if case .success(let v) = r, v as? Bool == false { self?.filling = (h, user, CACurrentMediaTime() + 40) }
        }
    }
    func sawLogin(_ m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, let w = m.webView, w === web, let a = m.body as? [String], a.count == 2, w.url?.scheme == "https" else { return }
        let h = address, t = CACurrentMediaTime(); if !a[0].isEmpty { lastName = (h, a[0], t) }
        guard !a[1].isEmpty else { return }
        let user = !a[0].isEmpty ? a[0] : lastName.map { $0.0 == h && t - $0.2 < 300 ? $0.1 : "" } ?? ""
        fresh = Vault.secret(h, user) == a[1] ? nil : (h, user, a[1]); let n = fresh?.2
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in if self?.fresh?.2 == n { self?.fresh = nil } }
    }
    /// the password box is gone, so it worked: offer to keep the login
    func offerToKeep() {
        guard let f = fresh, let onAsk else { return }; fresh = nil; let old = Vault.users(f.0).contains(f.1)
        onAsk(old ? "Update this login?" : "Save this login?", (f.1.isEmpty ? "" : f.1 + " on ") + f.0 + ". It stays in this phone's Keychain.", old ? "Update" : "Save", "Not now") { [weak self] yes in
            if yes, !Vault.keep(f.0, f.1, f.2) { self?.onNote?("key", "That login couldn't be saved", "The phone's Keychain said no.") }
        }
    }
}
