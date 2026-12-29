// Pairing without a cable: both screens show the same six digits and the person at the Mac confirms them.
import AppKit
import CryptoKit

func sha(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
/// Made from both random numbers and this Mac's certificate, so a machine in between can't show the same digits.
func pairCode(_ fingerprint: String, _ phone: String, _ mac: String) -> String {
    String(format: "%06d", Int(sha("\(fingerprint):\(phone):\(mac)").prefix(8), radix: 16)! % 1_000_000)
}

final class Pairing: NSObject, NSWindowDelegate {
    static let shared = Pairing()
    private enum Step { case waiting, started, asking, accepted, refused }
    private var step = Step.waiting, id = "", commit = "", nonce = ""
    private var window: NSWindow?
    private let title = NSTextField(labelWithString: ""), code = NSTextField(labelWithString: ""), hint = NSTextField(wrappingLabelWithString: "")
    private lazy var yes = NSButton(title: "Codes match", target: self, action: #selector(accept))
    private lazy var no = NSButton(title: "Cancel", target: self, action: #selector(refuse))

    func show() {
        if window == nil {
            title.font = .systemFont(ofSize: 17, weight: .semibold); title.alignment = .center
            code.font = .monospacedDigitSystemFont(ofSize: 48, weight: .semibold); code.alignment = .center
            hint.alignment = .center; hint.textColor = .secondaryLabelColor; hint.preferredMaxLayoutWidth = 340
            let buttons = NSStackView(views: [no, yes]); buttons.spacing = 12; buttons.setHuggingPriority(.required, for: .horizontal)
            let s = NSStackView(views: [title, code, hint, buttons]); s.orientation = .vertical; s.spacing = 14
            s.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 24, right: 28)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 220), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "Pair a phone"; w.contentView = s; w.isReleasedWhenClosed = false; w.delegate = self; w.center()
            window = w
        }
        reset(); NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil)
    }
    private func reset() {
        step = .waiting; id = ""
        title.stringValue = "Open Phone Deck on your phone and tap Pair"; code.isHidden = true; yes.isHidden = true; no.title = "Cancel"
        hint.stringValue = "The phone needs to be on the same Wi-Fi as this Mac." + (wifiAddress().map { " If it asks for this Mac’s address, type \($0)." } ?? "")
    }
    @objc private func accept() {
        guard step == .asking else { return }
        step = .accepted; title.stringValue = "Paired"; code.isHidden = true; yes.isHidden = true; no.title = "Close"
        hint.stringValue = "Your phone is ready. Choose Edit buttons in the Phone Deck menu to make it yours."
    }
    @objc private func refuse() { window?.close() }
    func windowWillClose(_: Notification) {
        // The phone may still be about to collect its key, so an accepted pairing stays valid for a moment.
        if step != .accepted { step = .refused } else { let was = id; DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [self] in if id == was { step = .refused } } }
    }
    /// The only requests a phone may make before it is paired, and only while the window is open.
    func answer(_ path: String, _ o: [String: Any]) -> (Int, [String: Any]) {
        let hex = { (s: String) in s.count == 64 && s.allSatisfy { $0.isHexDigit } }
        switch path {
        case "/pair/start":
            guard window?.isVisible == true, let c = o["commit"] as? String, hex(c) else { return (403, ["error": "On your Mac, choose Pair a phone in the Phone Deck menu first."]) }
            guard step == .waiting || step == .started else { return (409, ["error": "The Mac is already pairing. Close its window and try again."]) }
            step = .started; commit = c; id = UUID().uuidString
            nonce = sha((0..<4).map { _ in String(UInt64.random(in: .min ... .max)) }.joined(separator: ":")) // system random source
            return (200, ["id": id, "nonce": nonce])
        case "/pair/open":
            guard step == .started, o["id"] as? String == id, let n = o["nonce"] as? String, hex(n), sha(n) == commit, let f = identity?.fingerprint else { return (403, ["error": "Pairing failed"]) }
            step = .asking
            let c = pairCode(f, n, nonce)
            title.stringValue = "Does your phone show this code?"; code.stringValue = c.prefix(3) + " " + c.suffix(3); code.isHidden = false; yes.isHidden = false
            hint.stringValue = "Only confirm if the digits are the same on both screens."
            NSApp.activate(ignoringOtherApps: true); window?.makeKeyAndOrderFront(nil)
            return (200, [:])
        case "/pair/result":
            guard o["id"] as? String == id, !id.isEmpty else { return (403, [:]) }
            switch step { case .accepted: return (200, ["token": phoneToken]); case .asking: return (200, ["wait": true]); default: return (403, [:]) }
        default: return (404, [:])
        }
    }
}
