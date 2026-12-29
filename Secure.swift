// The encrypted Wi-Fi side: this Mac's own certificate, which the phone pins when it is paired over USB.
import CryptoKit
import Foundation
import Network
import Security

let wifiPort: UInt16 = 7322

func secret(_ name: String) -> String {
    let f = support.appendingPathComponent(name)
    if let t = try? String(contentsOf: f, encoding: .utf8), t.count >= 32 { return t }
    return newSecret(name)
}
@discardableResult func newSecret(_ name: String) -> String {
    var bytes = [UInt8](repeating: 0, count: 24)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { fatalError("no randomness") }
    let t = bytes.map { String(format: "%02x", $0) }.joined()
    if !FileManager.default.createFile(atPath: support.appendingPathComponent(name).path, contents: Data(t.utf8), attributes: [.posixPermissions: 0o600]) { NSLog("Phone Deck: couldn't save \(name)") }
    return t
}

struct Identity { let sec: sec_identity_t; let fingerprint: String }

func loadIdentity() -> Identity? {
    let p12 = support.appendingPathComponent("identity.p12")
    if !FileManager.default.fileExists(atPath: p12.path) {
        let k = support.appendingPathComponent("k.pem").path, c = support.appendingPathComponent("c.pem").path
        defer { try? FileManager.default.removeItem(atPath: k); try? FileManager.default.removeItem(atPath: c) }
        guard run("/usr/bin/openssl", ["req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes", "-keyout", k, "-out", c, "-days", "7300", "-subj", "/CN=Phone Deck"]).0 == 0,
              run("/usr/bin/openssl", ["pkcs12", "-export", "-inkey", k, "-in", c, "-out", p12.path, "-passout", "pass:deck"]).0 == 0 else { return nil }
    }
    guard let d = try? Data(contentsOf: p12) else { return nil }
    var items: CFArray?
    // Memory only: nothing is added to the login keychain.
    let opt = [kSecImportExportPassphrase as String: "deck", kSecImportToMemoryOnly as String: true] as [String: Any]
    guard SecPKCS12Import(d as CFData, opt as CFDictionary, &items) == errSecSuccess,
          let first = (items as? [[String: Any]])?.first, let any = first[kSecImportItemIdentity as String] else { return nil }
    let id = any as! SecIdentity
    var cert: SecCertificate?
    guard SecIdentityCopyCertificate(id, &cert) == errSecSuccess, let cert, let sec = sec_identity_create(id) else { return nil }
    let print = SHA256.hash(data: SecCertificateCopyData(cert) as Data).map { String(format: "%02x", $0) }.joined()
    return Identity(sec: sec, fingerprint: print)
}

func wifiAddress() -> String? {
    var list: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&list) == 0 else { return nil }
    defer { freeifaddrs(list) }
    var found: [String: String] = [:]
    var p = list
    while let i = p {
        defer { p = i.pointee.ifa_next }
        guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET) else { continue }
        let name = String(cString: i.pointee.ifa_name)
        var host = [CChar](repeating: 0, count: 64)
        guard name.hasPrefix("en"), getnameinfo(a, socklen_t(a.pointee.sa_len), &host, 64, nil, 0, NI_NUMERICHOST) == 0 else { continue }
        let ip = String(cString: host)
        if !ip.hasPrefix("169.254") { found[name] = ip }
    }
    return found.sorted { $0.key < $1.key }.first?.value
}
