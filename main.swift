// Phone Deck: menu bar app that carries out the button presses of the Phone Deck Android app.
// Port 7321 (this Mac only): the button editor. Port 7322 (Wi-Fi, encrypted): the phone. Each has its own token.
import AppKit
import os
import AudioToolbox
import Carbon.HIToolbox
import CoreAudio
import IOKit.ps
import Network
import ServiceManagement

let port: UInt16 = 7321
let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/PhoneDeck")
try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)

// MARK: Config

struct Key: Codable { var label: String; var type: String; var target: String; var color: String?; var steps: [Key]? }
struct Page: Codable { var name: String; var keys: [Key?] }
struct Config: Codable { var pages: [Page]; var serial: String?; var name: String?; var home: [Key?]? }

let homeSlots = 5, maxPages = 20
func hot(_ t: String, _ l: String) -> Key { Key(label: l, type: "hotkey", target: t) }
func app(_ path: String, _ label: String) -> Key? {
    FileManager.default.fileExists(atPath: path) ? Key(label: label, type: "app", target: path) : nil
}
func sys(_ t: String, _ l: String) -> Key { Key(label: l, type: "system", target: t) }

func row(_ k: [Key?], _ n: Int = 5) -> [Key?] { let have = k.compactMap { $0 }.prefix(n); return Array(have) + Array(repeating: nil, count: n - have.count) }
let pairLog = Logger(subsystem: "PhoneDeck", category: "pairing")
let defaults = Config(pages: [
    Page(name: "Main", keys: row([
        app("/Applications/Google Chrome.app", "Chrome"), app("/Applications/Brave Browser.app", "Brave"), app("/Applications/Safari.app", "Safari"),
        app("/Applications/Claude.app", "Claude"), app("/Applications/Slack.app", "Slack"), app("/Applications/Spotify.app", "Spotify"),
        app("/System/Applications/Messages.app", "Messages"), app("/System/Applications/Music.app", "Music"), app("/System/Applications/Mail.app", "Mail"), app("/System/Applications/Notes.app", "Notes"),
    ]) + [
        sys("prev", "Previous"), sys("play", "Play"), sys("next", "Next"), sys("mute", "Sound"), sys("mic", "Mic"),
        hot("cmd+shift+5", "Screenshot"), app("/System/Applications/Mission Control.app", "Windows"), hot("cmd+space", "Spotlight"), sys("displaysleep", "Screen off"), sys("lock", "Lock"),
    ]),
    Page(name: "Editing", keys: [hot("cmd+z", "Undo"), hot("cmd+c", "Copy"), hot("cmd+v", "Paste"), hot("cmd+s", "Save"), hot("cmd+w", "Close")] + Array(repeating: nil, count: 10)),
], serial: nil)

let configURL = support.appendingPathComponent("config.json")
var config: Config = {
    guard let d = try? Data(contentsOf: configURL) else { return defaults }
    if let c = try? JSONDecoder().decode(Config.self, from: d) { return c }
    // Never overwrite a config we could not read.
    try? FileManager.default.copyItem(at: configURL, to: support.appendingPathComponent("config-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
    return defaults
}()
/// Adds what version 2 brought to a version 1 config. Existing buttons stay where they are.
func upgrade(_ c: Config) -> Config {
    guard c.home == nil else { return c }
    var c = c
    if c.name == nil { c.name = NSUserName().capitalized }
    c.home = Array(c.pages.first?.keys.prefix(homeSlots) ?? []) + Array(repeating: nil, count: max(0, homeSlots - (c.pages.first?.keys.count ?? 0)))
    let pad = { (k: [Key?]) in row(k, 15) }
    let sa = "/System/Applications/"
    let more = [
        Page(name: "Apps", keys: pad([app("/Applications/Safari.app", "Safari"), app(sa + "Mail.app", "Mail"), app(sa + "Calendar.app", "Calendar"), app(sa + "Notes.app", "Notes"),
            app(sa + "Reminders.app", "Reminders"), app(sa + "Photos.app", "Photos"), app("/Applications/Viber.app", "Viber"), app(sa + "FaceTime.app", "FaceTime"),
            app("/System/Library/CoreServices/Finder.app", "Finder"), app(sa + "System Settings.app", "Settings"), app("/Applications/Gemini.app", "Gemini"),
            app(sa + "iPhone Mirroring.app", "iPhone"), app("/Applications/RemotePlay.app", "Remote Play"), app("/Applications/Roblox.app", "Roblox"), app(sa + "Calculator.app", "Calculator")])),
        Page(name: "Windows", keys: pad([hot("fn+ctrl+left", "Left half"), hot("fn+ctrl+f", "Fill"), hot("fn+ctrl+right", "Right half"), sys("desktop", "Desktop"), hot("cmd+h", "Hide app"),
            hot("ctrl+left", "Space left"), hot("ctrl+right", "Space right"), hot("cmd+tab", "Last app"), hot("cmd+shift+4", "Snip"), hot("cmd+q", "Quit app"),
            sys("dark", "Dark mode"), sys("awake", "Keep awake"), sys("saver", "Screen saver"), sys("sleep", "Sleep"), Key(label: "Focus 25", type: "timer", target: "25")])),
        Page(name: "My apps", keys: pad([])), Page(name: "My apps 2", keys: pad([])),
    ]
    for p in more where !c.pages.contains(where: { $0.name == p.name }) { c.pages.append(p) }
    return c
}
/// Changes on every save, so the phone knows when to fetch the buttons again.
var configVersion = UUID().uuidString
func saveConfig() throws {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
    try e.encode(config).write(to: configURL, options: .atomic)
    configVersion = UUID().uuidString
}
let types: Set = ["app", "quit", "url", "open", "hotkey", "text", "shortcut", "system", "page", "timer", "multi"]
func check(_ k: Key, nested: Bool = false) throws {
    guard types.contains(k.type), k.label.count <= 40, k.target.count <= 5000, (k.color ?? "").count <= 20 else { throw Fail(message: "That button couldn't be saved") }
    switch k.type {
    case "hotkey": _ = try parseHotkey(k.target)
    case "timer": guard let m = Int(k.target), (1...600).contains(m) else { throw Fail(message: "A timer can be 1 to 600 minutes") }
    case "multi":
        guard !nested, let s = k.steps, !s.isEmpty, s.count <= 20 else { throw Fail(message: "Add 1 to 20 steps") }
        for x in s { guard !["page", "timer"].contains(x.type) else { throw Fail(message: "That can't be a step") }; try check(x, nested: true) }
    default: break
    }
}
func check(_ c: Config) throws {
    guard !c.pages.isEmpty, c.pages.count <= maxPages, c.home?.count == homeSlots, (c.name ?? "").count <= 40,
          c.pages.allSatisfy({ $0.keys.count == 15 && !$0.name.isEmpty && $0.name.count <= 30 }) else { throw Fail(message: "Those buttons couldn't be saved") }
    for k in (c.pages.flatMap { $0.keys } + (c.home ?? [])).compactMap({ $0 }) { try check(k) }
}

let token = secret("editor-token")     // the editor on this Mac
var phoneToken = secret("phone-token") // the paired phone; it can't change buttons

// MARK: Audio

enum Audio {
    static func device(input: Bool) -> AudioDeviceID? {
        var id = AudioDeviceID(0), size = UInt32(4)
        var a = AudioObjectPropertyAddress(mSelector: input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
                                           mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr && id != 0 ? id : nil
    }
    static func addr(_ s: AudioObjectPropertySelector, _ input: Bool) -> AudioObjectPropertyAddress {
        .init(mSelector: s, mScope: input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }
    static func volume(input: Bool) -> Float? {
        guard let d = device(input: input) else { return nil }
        var v = Float32(0), s = UInt32(4), a = addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &s, &v) == noErr ? v : nil
    }
    @discardableResult static func setVolume(_ v: Float, input: Bool) -> Bool {
        guard let d = device(input: input) else { return false }
        var v = Float32(min(1, max(0, v))), a = addr(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, input)
        return AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v) == noErr
    }
    static func muted(input: Bool) -> Bool? {
        guard let d = device(input: input) else { return nil }
        var v = UInt32(0), s = UInt32(4), a = addr(kAudioDevicePropertyMute, input)
        if AudioObjectGetPropertyData(d, &a, 0, nil, &s, &v) == noErr, v != 0 { return true }
        return volume(input: input).map { $0 == 0 } ?? false
    }
    static func setMuted(_ m: Bool, input: Bool) -> Bool {
        guard let d = device(input: input) else { return false }
        var a = addr(kAudioDevicePropertyMute, input), can = DarwinBoolean(false), v = UInt32(m ? 1 : 0)
        let ok = AudioObjectIsPropertySettable(d, &a, &can) == noErr && can.boolValue && AudioObjectSetPropertyData(d, &a, 0, nil, 4, &v) == noErr
        let slot = input ? "micLevel" : "outLevel"
        if m && !ok { // no mute switch on this device: use level 0 and remember the old one
            if let old = volume(input: input), old > 0 { UserDefaults.standard.set(old, forKey: slot) }
            return setVolume(0, input: input)
        }
        if !m, volume(input: input) == 0 {
            let old = UserDefaults.standard.float(forKey: slot)
            return setVolume(old > 0 ? old : 0.5, input: input)
        }
        return ok || !m
    }
}

// MARK: Keyboard

/// Character → key code for the keyboard layout in use, so cmd+z is right on QWERTZ too.
func layoutCodes() -> [String: CGKeyCode] {
    var out: [String: CGKeyCode] = [:]
    guard let src = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
          let p = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return out }
    let data = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data
    data.withUnsafeBytes { raw in
        guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
        for code in UInt16(0)...50 {
            var dead = UInt32(0), len = 0, chars = [UniChar](repeating: 0, count: 4)
            UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &len, &chars)
            let s = String(utf16CodeUnits: chars, count: len).lowercased()
            if !s.isEmpty, out[s] == nil { out[s] = CGKeyCode(code) }
        }
    }
    return out
}
let digitCodes: [String: CGKeyCode] = ["1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25, "0": 29]
let named: [String: CGKeyCode] = ["space": 49, "return": 36, "enter": 36, "tab": 48, "esc": 53, "escape": 53, "delete": 51, "backspace": 51,
    "left": 123, "right": 124, "down": 125, "up": 126, "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111]
let modifiers: [String: CGEventFlags] = ["cmd": .maskCommand, "command": .maskCommand, "shift": .maskShift, "alt": .maskAlternate, "opt": .maskAlternate,
    "option": .maskAlternate, "ctrl": .maskControl, "control": .maskControl, "fn": .maskSecondaryFn]

struct Fail: Error { let message: String }

func needAccessibility() throws {
    if AXIsProcessTrusted() { return }
    _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    throw Fail(message: "Allow Phone Deck in Accessibility on the Mac")
}
func parseHotkey(_ s: String) throws -> (CGKeyCode, CGEventFlags) {
    var flags: CGEventFlags = [], code: CGKeyCode?
    let layout = layoutCodes()
    for part in s.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
        if let m = modifiers[part] { flags.insert(m) }
        else if code == nil, let c = named[part] ?? layout[part] ?? digitCodes[part] { code = c }
        else { throw Fail(message: "I don't know the key “\(part)”") }
    }
    guard let code else { throw Fail(message: "That key combination has no key") }
    return (code, flags)
}
func pressHotkey(_ s: String) throws {
    let (code, flags) = try parseHotkey(s)
    try needAccessibility()
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: code, keyDown: down)
        e?.flags = flags
        e?.post(tap: .cghidEventTap)
    }
}
func typeText(_ s: String) throws {
    try needAccessibility()
    DispatchQueue.global().async {
        var chunk: [UniChar] = []
        let flush = {
            guard !chunk.isEmpty else { return }
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                e?.flags = []
                e?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                e?.post(tap: .cghidEventTap)
            }
            chunk = []; usleep(8000)
        }
        for ch in s { let u = Array(String(ch).utf16); if chunk.count + u.count > 16 { flush() }; chunk += u }
        flush()
    }
}
func pressMedia(_ key: Int) throws {
    try needAccessibility()
    for state in [0xA, 0xB] {
        NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)), timestamp: 0, windowNumber: 0,
                           context: nil, subtype: 8, data1: (key << 16) | (state << 8), data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
    }
}

// MARK: Actions

@discardableResult func run(_ path: String, _ args: [String], timeout: TimeInterval = 10) -> (Int32, String) {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: path); p.arguments = args
    p.standardOutput = pipe; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    do { try p.run() } catch { return (-1, "") }
    let kill = DispatchWorkItem { if p.isRunning { p.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: kill)
    let d = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit(); kill.cancel()
    return (p.terminationStatus, String(decoding: d, as: UTF8.self))
}

var awake: Process?
func toggleAwake() throws {
    if let a = awake, a.isRunning { a.terminate(); awake = nil; return }
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
    p.arguments = ["-di", "-w", "\(getpid())"] // stops by itself if Phone Deck quits
    do { try p.run(); awake = p } catch { throw Fail(message: "Keep awake didn't start") }
}
func isDark() -> Bool { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String == "Dark" }
func battery() -> (Int, Bool)? {
    guard let b = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let l = IOPSCopyPowerSourcesList(b)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
    for s in l { if let d = IOPSGetPowerSourceDescription(b, s)?.takeUnretainedValue() as? [String: Any], let c = d[kIOPSCurrentCapacityKey] as? Int {
        return (c, d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue) } }
    return nil
}
func performSteps(_ s: ArraySlice<Key>, done: @escaping (String?) -> Void) {
    guard let k = s.first else { return done(nil) }
    perform(k) { e in
        if let e { return done(e) }
        // Give an app that was just opened time to come forward before keys are sent to it.
        DispatchQueue.main.asyncAfter(deadline: .now() + (k.type == "app" ? 1.0 : 0.25)) { performSteps(s.dropFirst(), done: done) }
    }
}

func perform(_ k: Key, done: @escaping (String?) -> Void) {
    do {
        switch k.type {
        case "app":
            guard k.target.hasSuffix(".app"), FileManager.default.fileExists(atPath: k.target) else { throw Fail(message: "\(k.label) isn't on this Mac any more") }
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: k.target), configuration: .init()) { _, e in
                DispatchQueue.main.async { done(e.map { _ in "\(k.label) didn't open" }) }
            }
            return
        case "url":
            guard let u = URL(string: k.target), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), NSWorkspace.shared.open(u)
            else { throw Fail(message: "That web address doesn't work") }
        case "hotkey": try pressHotkey(k.target)
        case "text": try typeText(k.target)
        case "open":
            guard FileManager.default.fileExists(atPath: k.target), NSWorkspace.shared.open(URL(fileURLWithPath: k.target)) else { throw Fail(message: "\(k.label) has moved or won't open") }
        case "quit":
            NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == k.target }.forEach { $0.terminate() }
        case "multi":
            var told = false
            performSteps((k.steps ?? [])[...]) { if !told { told = true; done($0) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { if !told { told = true; done(nil) } }
            return
        case "page", "timer": break // done on the phone
        case "shortcut":
            var answered = false
            let answer: (String?) -> Void = { if !answered { answered = true; done($0) } }
            DispatchQueue.global().async {
                let r = run("/usr/bin/shortcuts", ["run", k.target], timeout: 600)
                DispatchQueue.main.async { answer(r.0 == 0 ? nil : "The shortcut “\(k.target)” failed") }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { answer(nil) } // still running: fine
            return
        case "system":
            switch k.target {
            case "play": try pressMedia(16)
            case "next": try pressMedia(17)
            case "prev": try pressMedia(18)
            case "mute": guard Audio.setMuted(!(Audio.muted(input: false) ?? false), input: false) else { throw Fail(message: "This speaker can't be muted from here") }
            case "mic": guard Audio.setMuted(!(Audio.muted(input: true) ?? false), input: true) else { throw Fail(message: "No microphone to mute") }
            case "displaysleep": DispatchQueue.global().async { run("/usr/bin/pmset", ["displaysleepnow"]) }
            case "sleep": DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { run("/usr/bin/pmset", ["sleepnow"]) }
            case "saver": NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app"))
            case "desktop": try pressHotkey("fn+f11")
            case "awake": try toggleAwake()
            case "volup", "voldown":
                guard let v = Audio.volume(input: false), Audio.setVolume(v + (k.target == "volup" ? 0.0625 : -0.0625), input: false) else { throw Fail(message: "This speaker's volume can't be changed from here") }
            case "dark":
                DispatchQueue.global().async {
                    let r = run("/usr/bin/osascript", ["-e", "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode"], timeout: 60)
                    DispatchQueue.main.async { if r.0 != 0 { NSLog("Phone Deck: dark mode was not allowed") } }
                }
            case "lock": try pressHotkey("ctrl+cmd+q")
            default: throw Fail(message: "Unknown action")
            }
        default: throw Fail(message: "Unknown action")
        }
        done(nil)
    } catch { done((error as? Fail)?.message ?? "That didn't work") }
}

// MARK: HTTP

var lastPhonePoll = Date.distantPast
var openClients = 0
var recentIds: [String] = [] // a press that the phone's network layer repeats is only carried out once
final class Client {
    let c: NWConnection; let wifi: Bool; var buf = Data(); var keepAlive: Client?; var last = Date(); var busy = false; var ended = false
    init(_ c: NWConnection, wifi: Bool) { self.c = c; self.wifi = wifi }
    func start() {
        guard openClients < 60 else { return c.cancel() }
        openClients += 1; keepAlive = self
        c.stateUpdateHandler = { [weak self] s in switch s { case .failed, .waiting: self?.c.cancel(); case .cancelled: self?.end(); default: break } }
        c.start(queue: .main); read(); watch()
    }
    func end() { if !ended { ended = true; openClients -= 1; keepAlive = nil } }
    func watch() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, !ended else { return }
            if Date().timeIntervalSince(last) > (busy ? 120 : 45) { c.cancel() } else { watch() }
        }
    }
    func read() {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] d, _, end, err in
            guard let self else { return }
            if let d { buf.append(d); last = Date() }
            if buf.count > 600_000 { return c.cancel() }
            if parse() { return }
            if end || err != nil { c.cancel() } else { read() }
        }
    }
    func parse() -> Bool {
        guard let r = buf.range(of: Data("\r\n\r\n".utf8)) else { return false }
        let lines = String(decoding: buf[..<r.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let first = lines[0].split(separator: " ")
        guard first.count >= 2 else { c.cancel(); return true }
        var h: [String: String] = [:]
        for l in lines.dropFirst() { if let i = l.firstIndex(of: ":") { h[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) } }
        let n = Int(h["content-length"] ?? "0") ?? -1
        guard n >= 0, n <= 500_000 else { c.cancel(); return true }
        let body = buf[r.upperBound...]
        if body.count < n { return false }
        let data = Data(body.prefix(n)); buf = Data(body.dropFirst(n)); busy = true
        route(String(first[0]), String(first[1]), h, data)
        return true
    }
    func send(_ code: Int, _ type: String, _ body: Data, cache: Bool = false) {
        let head = "HTTP/1.1 \(code) X\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nConnection: keep-alive\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\nX-Frame-Options: DENY\r\nCache-Control: \(cache ? "private, max-age=86400" : "no-store")\r\n\r\n"
        c.send(content: Data(head.utf8) + body, completion: .contentProcessed { [weak self] e in
            guard let self else { return }
            busy = false; last = Date()
            if e != nil { c.cancel() } else if !parse() { read() }
        })
    }
    func json(_ o: Any, _ code: Int = 200) { send(code, "application/json", (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)) }

    func route(_ method: String, _ target: String, _ h: [String: String], _ body: Data) {
        let u = URLComponents(string: target)
        let q = { (n: String) in u?.queryItems?.first { $0.name == n }?.value }
        let path = u?.path ?? ""
        if wifi {
            if method == "POST", path.hasPrefix("/pair/") {
                let (code, reply) = Pairing.shared.answer(path, (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:])
                if path != "/pair/result" || code != 200 { pairLog.notice("\(path, privacy: .public) answered \(code, privacy: .public)") }
                return json(reply, code)
            }
            guard h["x-deck-token"] == phoneToken else { return json(["error": "Not paired"], 401) }
            // The phone can use buttons but not change them.
            guard ["/state", "/config", "/icon", "/press", "/volume", "/chat"].contains(path), !(method == "POST" && path == "/config") else { return json(["error": "Edit buttons on the Mac"], 403) }
        } else {
            // Host check stops other websites from reaching this through DNS tricks.
            guard ["localhost:\(port)", "127.0.0.1:\(port)"].contains(h["host"] ?? "") else { return send(403, "text/plain", Data()) }
            if method == "GET", let (f, t) = ["/": ("editor.html", "text/html"), "/icons.js": ("icons.js", "text/javascript")][path] {
                guard let d = try? Data(contentsOf: Bundle.main.resourceURL!.appendingPathComponent(f)) else { return send(500, "text/plain", Data()) }
                return send(200, t + "; charset=utf-8", d)
            }
            guard h["x-deck-token"] == token || (method == "GET" && path == "/icon" && q("k") == token) else { return json(["error": "Not paired"], 401) }
        }
        switch (method, path) {
        case ("GET", "/icon"):
            guard let p = q("app"), p.hasSuffix(".app"), FileManager.default.fileExists(atPath: p) else { return send(404, "text/plain", Data()) }
            let img = NSWorkspace.shared.icon(forFile: p)
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 256, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return send(500, "text/plain", Data()) }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            img.draw(in: NSRect(x: 0, y: 0, width: 256, height: 256))
            NSGraphicsContext.restoreGraphicsState()
            send(200, "image/png", rep.representation(using: .png, properties: [:]) ?? Data(), cache: true)
        case ("GET", "/config"):
            send(200, "application/json", (try? JSONEncoder().encode(config)) ?? Data())
        case ("POST", "/config"):
            guard var c = try? JSONDecoder().decode(Config.self, from: body) else { return json(["error": "Those buttons couldn't be saved"], 400) }
            do { try check(c) } catch { return json(["error": (error as? Fail)?.message ?? "Those buttons couldn't be saved"], 400) }
            if let v = h["x-deck-config"], v != configVersion { return json(["error": "The buttons were changed somewhere else, so this page was refreshed."], 409) }
            c.serial = config.serial
            let old = config; config = c
            do { try saveConfig(); json(["ok": true, "config": configVersion]) } catch { config = old; json(["error": "The Mac couldn't save the buttons"], 500) }
        case ("GET", "/state"):
            if wifi { lastPhonePoll = Date() }
            var s: [String: Any] = ["config": configVersion, "awake": awake?.isRunning ?? false, "dark": isDark(), "phone": Date().timeIntervalSince(lastPhonePoll) < 8, "running": NSWorkspace.shared.runningApplications.compactMap { $0.activationPolicy == .regular ? $0.bundleURL.map { $0.path.contains("/Cryptexes/") ? "/Applications/" + $0.lastPathComponent : $0.path } : nil }]
            if let v = Audio.volume(input: false) { s["volume"] = Double(v) }
            if let (b, ac) = battery() { s["battery"] = b; s["power"] = ac }
            s["muted"] = Audio.muted(input: false) ?? false
            if let l = Chats.shared.list { s["chats"] = l }
            s["micMuted"] = Audio.muted(input: true) ?? false
            json(s)
        case ("GET", "/choices"):
            DispatchQueue.global().async {
                let fm = FileManager.default; var apps: [[String: String]] = []
                let base = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
                let sub = ((try? fm.contentsOfDirectory(atPath: "/Applications")) ?? []).filter { !$0.hasSuffix(".app") && !$0.hasPrefix(".") }.map { "/Applications/" + $0 }
                for d in base + sub { for f in (try? fm.contentsOfDirectory(atPath: d)) ?? [] where f.hasSuffix(".app") { apps.append(["name": String(f.dropLast(4)), "path": d + "/" + f]) } }
                apps.append(["name": "Finder", "path": "/System/Library/CoreServices/Finder.app"])
                apps.sort { $0["name"]!.localizedCaseInsensitiveCompare($1["name"]!) == .orderedAscending }
                let sc = run("/usr/bin/shortcuts", ["list"]).1.split(separator: "\n").map(String.init)
                DispatchQueue.main.async { self.json(["apps": apps, "shortcuts": sc]) }
            }
        case ("POST", "/choose"): // the editor's "Choose file or folder"
            let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = true; p.prompt = "Use"
            NSApp.activate(ignoringOtherApps: true)
            p.begin { r in self.json(r == .OK && p.url != nil ? ["path": p.url!.path, "name": FileManager.default.displayName(atPath: p.url!.path)] : [:]) }
        case ("POST", "/press"):
            guard let o = try? JSONSerialization.jsonObject(with: body) as? [String: Any], let p = o["page"] as? Int, let i = o["key"] as? Int else { return json(["error": "Bad press"], 400) }
            if let v = o["config"] as? String, v != configVersion { return json(["error": "The buttons just changed. Tap again."], 409) }
            if let id = o["id"] as? String { if recentIds.contains(id) { return json(["ok": true]) }; recentIds.append(id); if recentIds.count > 100 { recentIds.removeFirst() } }
            let keys = p == -1 ? config.home ?? [] : config.pages.indices.contains(p) ? config.pages[p].keys : []
            guard keys.indices.contains(i), let k = keys[i] else { return json(["error": "That button is empty"], 400) }
            perform(k) { e in e == nil ? self.json(["ok": true]) : self.json(["error": e!], 409) }
        case ("POST", "/chat"):
            guard let o = try? JSONSerialization.jsonObject(with: body) as? [String: Any], let id = o["id"] as? String, let l = Chats.shared.link(id) else { return json(["error": "That chat can’t be opened from here"], 409) }
            NSWorkspace.shared.open(l) ? json(["ok": true]) : json(["error": "Claude didn’t open"], 409)
        case ("POST", "/volume"):
            guard let o = try? JSONSerialization.jsonObject(with: body) as? [String: Double], let v = o["value"], v.isFinite else { return json(["error": "Bad volume"], 400) }
            if v > 0, Audio.muted(input: false) == true { _ = Audio.setMuted(false, input: false) }
            Audio.setVolume(Float(v), input: false) ? json(["ok": true]) : json(["error": "This speaker's volume can't be changed from here"], 409)
        default: json(["error": "Not found"], 404)
        }
    }
}

// MARK: Phone link

final class PhoneLink {
    let adb = [NSHomeDirectory() + "/Library/Android/sdk/platform-tools/adb", "/opt/homebrew/bin/adb", "/usr/local/bin/adb"].first { FileManager.default.isExecutableFile(atPath: $0) }
    let q = DispatchQueue(label: "adb")
    var linked: String?
    func wifiStatus() -> String { DispatchQueue.main.sync { Date().timeIntervalSince(lastPhonePoll) < 8 } ? "Phone connected by Wi-Fi" : "Phone not connected" }
    var onStatus: (String) -> Void = { _ in }
    func say(_ s: String) { DispatchQueue.main.async { self.onStatus(s) } }

    func tick() {
        q.async { [self] in
            defer { q.asyncAfter(deadline: .now() + 3) { self.tick() } }
            guard let adb else { return say(wifiStatus()) } // the cable is optional
            let rows = run(adb, ["devices"]).1.split(separator: "\n").dropFirst().map { $0.split(separator: "\t").map(String.init) }.filter { $0.count == 2 }
            let mine = DispatchQueue.main.sync { config.serial }
            guard let row = rows.first(where: { mine == nil || $0[0] == mine }) else { linked = nil; return say(wifiStatus()) }
            guard row[1] == "device" else { linked = nil; return say(row[1] == "unauthorized" ? "Tap Allow on the phone" : "The phone isn't ready") }
            let serial = row[0]
            if mine == nil { DispatchQueue.main.sync { config.serial = serial; try? saveConfig() } }
            let isNew = linked != serial
            if isNew || !run(adb, ["-s", serial, "reverse", "--list"]).1.contains("tcp:\(wifiPort)") {
                guard run(adb, ["-s", serial, "reverse", "tcp:\(wifiPort)", "tcp:\(wifiPort)"]).0 == 0 else { return say("Couldn't link the phone") }
            }
            linked = serial; say("Phone connected by cable")
            if isNew { show(serial) }
        }
    }
    let pkg = "io.github.cbyvy62nqj_prog.phonedeck"
    /// Pairs over the cable (only adb may do that) and brings the app forward.
    func show(_ serial: String) {
        guard let id = identity else { return say("The secure link didn't start") }
        let sh = { (c: String) in run(self.adb!, ["-s", serial, "shell", c]).1 }
        guard sh("pm list packages \(pkg)").contains(pkg) else { return say("Phone on cable, without the app") }
        // Keep the phone app in step with this Mac app.
        let have = sh("dumpsys package \(pkg) | grep -m1 versionCode=").split(separator: "=").dropFirst().first.flatMap { Int($0.prefix { $0.isNumber }) }
        if let have, let apk = Bundle.main.path(forResource: "PhoneDeck", ofType: "apk"), let new = Bundle.main.object(forInfoDictionaryKey: "PhoneAppVersion") as? Int, new > have {
            say("Updating the phone app…")
            if run(adb!, ["-s", serial, "install", "-r", apk], timeout: 90).0 != 0 { say("The phone refused the update") }
        }
        let t = DispatchQueue.main.sync { phoneToken }
        _ = sh("am broadcast -f 0x20 -n \(pkg)/.Pair --es token \(t) --es pin \(id.fingerprint) --es host \(wifiAddress() ?? "127.0.0.1")")
        _ = sh("am start -n \(pkg)/.Main")
    }
    func install() {
        q.async { [self] in
            guard let adb, let s = linked, let apk = Bundle.main.path(forResource: "PhoneDeck", ofType: "apk") else { return say("Plug in the phone first") }
            say("Installing on the phone…")
            if run(adb, ["-s", s, "install", "-r", apk], timeout: 90).0 == 0 { show(s) } else { say("The phone refused the app") }
        }
    }
    func reopen() { q.async { if let s = self.linked { self.show(s) } } }
}

// MARK: App

final class Delegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let login = NSMenuItem(title: "Start at login", action: #selector(toggleLogin), keyEquivalent: "")
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let status = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
    let link = PhoneLink(); var listener: NWListener?; var secure: NWListener?

    func applicationDidFinishLaunching(_: Notification) {
        item.button?.image = NSImage(systemSymbolName: "square.grid.3x3.fill", accessibilityDescription: "Phone Deck")
        let m = NSMenu(); m.addItem(status); m.addItem(.separator())
        for (t, a) in [("Open deck on phone", #selector(openPhone)), ("Edit buttons…", #selector(edit)), ("Pair a phone…", #selector(pairPhone)), ("Install phone app by cable", #selector(installApp)), ("Unpair phones…", #selector(unpair)), ("Allow key presses…", #selector(access))] {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; m.addItem(i)
        }
        login.target = self; m.addItem(login); m.delegate = self
        m.addItem(.separator()); m.addItem(NSMenuItem(title: "Quit Phone Deck", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        item.menu = m
        let p = NWParameters.tcp
        p.allowLocalEndpointReuse = true
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .init(rawValue: port)!)
        do {
            let l = try NWListener(using: p)
            l.newConnectionHandler = { Client($0, wifi: false).start() }
            l.stateUpdateHandler = { [self] s in
                switch s {
                case .ready: link.onStatus = { [self] in status.title = $0 }; link.tick()
                case .failed(let e): status.title = "Couldn't start: \(e.localizedDescription)"
                default: break
                }
            }
            l.start(queue: .main); listener = l
            startWifi(); Chats.shared.start()
            if firstRun || CommandLine.arguments.contains("--pair") { Pairing.shared.show() }
        } catch { status.title = "Couldn't start: \(error.localizedDescription)" }
    }
    func menuWillOpen(_: NSMenu) { login.state = SMAppService.mainApp.status == .enabled ? .on : .off }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            let a = NSAlert(); a.messageText = "Couldn't change Start at login"; a.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true); a.runModal()
        }
    }
    var network: NWPathMonitor?
    func startWifi() {
        guard let id = identity else { return NSLog("Phone Deck: no certificate") }
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, id.sec)
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        let tcp = NWProtocolTCP.Options(); tcp.noDelay = true
        let p = NWParameters(tls: tls, tcp: tcp); p.allowLocalEndpointReuse = true
        guard let l = try? NWListener(using: p, on: .init(rawValue: wifiPort)!) else { return NSLog("Phone Deck: Wi-Fi port is taken") }
        // The address goes in the announcement too, because some phones only get the Mac's IPv6 address from it.
        let announce = { [weak l] in l?.service = .init(name: "Phone Deck", type: "_phonedeck._tcp", txtRecord: NWTXTRecord(wifiAddress().map { ["ip": $0] } ?? [:])) }
        announce()
        let m = NWPathMonitor(); m.pathUpdateHandler = { _ in announce() }; m.start(queue: .main); network?.cancel(); network = m
        l.newConnectionHandler = { Client($0, wifi: true).start() }
        l.stateUpdateHandler = { [weak self] s in
            if case .failed(let e) = s { NSLog("Phone Deck: Wi-Fi link failed: \(e)"); DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self?.startWifi() } }
        }
        l.start(queue: .main); secure = l
    }
    @objc func pairPhone() { Pairing.shared.show() }
    @objc func installApp() { link.install() }
    @objc func unpair() {
        let a = NSAlert(); a.messageText = "Unpair every phone?"; a.informativeText = "They stop working as a deck until you pair them again."
        a.addButton(withTitle: "Unpair"); a.addButton(withTitle: "Cancel"); NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { phoneToken = newSecret("phone-token") }
    }
    @objc func openPhone() { link.reopen() }
    @objc func edit() { NSWorkspace.shared.open(URL(string: "http://localhost:\(port)/#\(token)")!) }
    @objc func access() {
        if AXIsProcessTrusted() {
            let a = NSAlert(); a.messageText = "Key presses are already allowed"; NSApp.activate(ignoringOtherApps: true); a.runModal()
        } else { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!); try? needAccessibility() }
    }
}

if let i = CommandLine.arguments.firstIndex(of: "--login") { // --login on | status
    if CommandLine.arguments.dropFirst(i + 1).first == "on" { do { try SMAppService.mainApp.register() } catch { print("error: \(error)") } }
    if CommandLine.arguments.dropFirst(i + 1).first == "off" { do { try SMAppService.mainApp.unregister() } catch { print("error: \(error)") } }
    let names: [SMAppService.Status: String] = [.enabled: "enabled", .notRegistered: "not registered", .requiresApproval: "needs approval", .notFound: "not found"]
    print("start at login:", names[SMAppService.mainApp.status] ?? "unknown"); exit(0)
}
umask(0o077)
let identity = loadIdentity()
let firstRun = !FileManager.default.fileExists(atPath: configURL.path)
if config.home == nil { config = upgrade(config); try? saveConfig() }
let nsapp = NSApplication.shared
let delegate = Delegate()
nsapp.delegate = delegate
nsapp.setActivationPolicy(.accessory)
nsapp.run()
