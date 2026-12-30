// What the Claude app on this Mac is doing: which chats are working, and which wait for their owner.
// Reads the small status files Claude keeps on this Mac. If Claude isn't here, or changes them, the AI tab just stays away.
import Foundation

final class Chats {
    static let shared = Chats()
    private let q = DispatchQueue(label: "chats", qos: .utility)
    private let home: URL
    init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }
    private var records: [String: (Date, [String: Any])] = [:]
    private var logOffset: UInt64 = 0, logRest = "", asking: [String: (chat: String, tool: String)] = [:]
    /// Main thread only. nil: no Claude on this Mac.
    private(set) var list: [[String: Any]]?

    func start() { q.async { self.tick() } }
    private func tick() {
        let l = autoreleasepool { read() }
        DispatchQueue.main.async { self.list = l }
        q.asyncAfter(deadline: .now() + 1.5) { self.tick() }
    }

    private func object(_ u: URL) -> [String: Any]? { (try? Data(contentsOf: u)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }

    /// The app's log says when a chat stops to ask something, and when it got its answer.
    private func readLog() {
        guard let f = try? FileHandle(forReadingFrom: home.appendingPathComponent("Library/Logs/Claude/main.log")) else { return }
        defer { try? f.close() }
        let end = (try? f.seekToEnd()) ?? 0
        if end < logOffset { logOffset = 0; logRest = "" }
        else if logOffset == 0, end > 1_000_000 { logOffset = end - 1_000_000 }
        guard end > logOffset, (try? f.seek(toOffset: logOffset)) != nil, let d = try? f.read(upToCount: Int(end - logOffset)) else { return }
        logOffset += UInt64(d.count)
        var lines = (logRest + String(decoding: d, as: UTF8.self)).components(separatedBy: "\n")
        logRest = lines.removeLast()
        for l in lines {
            if let r = l.range(of: "Emitted tool permission request ") {
                let w = l[r.upperBound...].split(separator: " ") // <id> for <tool> in session <chat>
                if w.count >= 6 { asking[String(w[0])] = (String(w[5]), String(w[2])) }
            } else if let r = l.range(of: "Received permission response for ") {
                asking[String(l[r.upperBound...].prefix { $0 != ":" })] = nil
            }
        }
    }

    func read() -> [[String: Any]]? {
        let fm = FileManager.default
        let root = home.appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
        let liveDir = home.appendingPathComponent(".claude/sessions")
        guard fm.fileExists(atPath: root.path) || fm.fileExists(atPath: liveDir.path) else { return nil }
        readLog()

        // Chats with a running Claude behind them
        var live: [String: [String: Any]] = [:], terminals: [[String: Any]] = []
        for u in (try? fm.contentsOfDirectory(at: liveDir, includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "json" {
            guard let o = object(u), let pid = o["pid"] as? Int32, kill(pid, 0) == 0 else { continue }
            if let h = o["hostSessionId"] as? String { live[h] = o } else if o["kind"] as? String == "interactive" { terminals.append(o) }
        }

        var out: [(rank: Int, age: Double, row: [String: Any])] = []
        let now = Date().timeIntervalSince1970 * 1000, day = 86_400_000.0
        func add(_ id: String, _ title: String, _ state: String, _ note: String, since: Double, open: Bool) {
            let rank = ["needs": 0, "working": 1, "new": 2][state] ?? 3, age = max(0, now - since)
            out.append((rank, age, ["id": id, "title": String(title.prefix(80)), "state": state, "note": String(note.prefix(160)), "age": Int(age / 1000), "open": open]))
        }

        var seen: Set<String> = []
        for case let u as URL in fm.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) ?? .init() where u.lastPathComponent.hasPrefix("local_") && u.pathExtension == "json" {
            guard let m = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date else { continue }
            seen.insert(u.path)
            if records[u.path]?.0 != m, let o = object(u) {
                let keep = ["sessionId", "title", "isArchived", "lastFocusedAt", "lastActivityAt", "lastTurnEdgeAt", "turnOpenAt", "postTurnSummary"]
                records[u.path] = (m, o.filter { keep.contains($0.key) })
            }
            guard let r = records[u.path]?.1, let id = r["sessionId"] as? String, r["isArchived"] as? Bool != true else { continue }
            let t = { (k: String) in (r[k] as? NSNumber)?.doubleValue ?? 0 }
            let title = r["title"] as? String ?? "Untitled chat", l = live[id], status = l?["status"] as? String
            let edge = max(t("lastTurnEdgeAt"), 0), summary = r["postTurnSummary"] as? [String: Any]
            if status == "busy" || status == "waiting" {
                let ask = asking.values.first { $0.chat == id }
                if ask != nil || status == "waiting" {
                    let note = ask?.tool == "AskUserQuestion" ? "Has a question for you" : ask?.tool == "ExitPlanMode" ? "Has a plan for you to approve" : "Needs your permission"
                    add(id, title, "needs", note, since: (l?["statusUpdatedAt"] as? NSNumber)?.doubleValue ?? now, open: true)
                } else { add(id, title, "working", "", since: t("turnOpenAt") > 0 ? t("turnOpenAt") : now, open: true) }
                continue
            }
            for (k, a) in asking where a.chat == id { asking[k] = nil } // the turn ended without an answer
            guard edge > 0, now - edge < 7 * day else { continue }
            if summary?["status_category"] as? String == "blocked", now - edge < 2 * day {
                add(id, title, "needs", summary?["needs_action"] as? String ?? "Waiting for your reply", since: edge, open: true)
            } else if t("lastFocusedAt") < edge, now - edge < 2 * day { add(id, title, "new", "", since: edge, open: true) }
            else { add(id, title, "idle", "", since: edge, open: true) }
        }
        records = records.filter { seen.contains($0.key) }

        for o in terminals {
            let id = o["sessionId"] as? String ?? "", s = o["status"] as? String
            let title = o["name"] as? String ?? URL(fileURLWithPath: o["cwd"] as? String ?? "Terminal").lastPathComponent
            add(id, title, s == "busy" ? "working" : s == "waiting" ? "needs" : "idle", "In Terminal", since: (o["statusUpdatedAt"] as? NSNumber)?.doubleValue ?? now, open: false)
        }
        return out.sorted { ($0.rank, $0.age) < ($1.rank, $1.age) }.prefix(20).map { $0.row }
    }

    /// Only chats on the list can be opened, so the phone can't open other links.
    func link(_ id: String) -> URL? {
        guard list?.contains(where: { $0["id"] as? String == id && $0["open"] as? Bool == true }) == true else { return nil }
        var c = URLComponents(string: "claude://code/continue")!; c.queryItems = [.init(name: "session", value: id)]
        return c.url
    }
}
