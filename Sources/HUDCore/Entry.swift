import Foundation

/// What the input window can save: a quick memo (to Notion) or a record line of the project's journal.
public enum EntryKind: String, CaseIterable, Sendable {
    case memo, problem, decision, fix

    public var label: String {
        switch self {
        case .memo: return "메모"
        case .problem: return "문제"
        case .decision: return "결정"
        case .fix: return "해결"
        }
    }

    /// The kind `step` places further in `kinds`, going round; `kinds` without this kind starts at its first.
    public func moved(by step: Int, in kinds: [EntryKind]) -> EntryKind {
        guard !kinds.isEmpty else { return self }
        guard let i = kinds.firstIndex(of: self) else { return kinds[0] }
        return kinds[((i + step) % kinds.count + kinds.count) % kinds.count]
    }
}

public enum EntryText {
    public static let maxLength = 500

    /// One line: line breaks and tabs become spaces, the ends are trimmed, at most `maxLength` characters.
    public static func clean(_ raw: String) -> String {
        let flat = raw.components(separatedBy: .newlines).joined(separator: " ").replacingOccurrences(of: "\t", with: " ")
        return String(flat.trimmingCharacters(in: .whitespaces).prefix(maxLength))
    }
}

/// A project's record file: Markdown, one line per record, readable and editable by hand.
///
///     # Example / 백엔드 기록
///
///     - 2026-12-07 14:32 [문제] 스트림 중간에 연결이 끊기면 복구가 안 됨
public enum Journal {
    public static func dir(home: String) -> URL {
        Paths.configDir(home: home).appendingPathComponent("journal", isDirectory: true)
    }

    /// The project's name as a file name: path separators and control characters become "-".
    public static func fileName(for project: String) -> String {
        let mapped = String(project.map { ch -> Character in
            ch == "/" || ch == ":" || ch == "\\" || ch.unicodeScalars.contains { $0.properties.generalCategory == .control } ? "-" : ch
        })
        let trimmed = mapped.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return (trimmed.isEmpty ? "project" : String(trimmed.prefix(80))) + ".md"
    }

    public static func file(home: String, project: String) -> URL {
        dir(home: home).appendingPathComponent(fileName(for: project))
    }

    public static func header(project: String) -> String { "# \(EntryText.clean(project)) 기록\n\n" }

    public static func line(kind: EntryKind, text: String, at date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let stamp = String(format: "%04d-%02d-%02d %02d:%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
        return "- \(stamp) [\(kind.label)] \(EntryText.clean(text))"
    }

    /// Adds `line` at the end of `file`, creating the folder and the file (with its heading) when missing.
    /// A file that does not end in a line break gets one first, so a hand-edited file keeps one record per line.
    public static func append(_ line: String, to file: URL, project: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard fm.fileExists(atPath: file.path) else {
            try Data((header(project: project) + line + "\n").utf8).write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) // what was typed is the user's only
            return
        }
        let handle = try FileHandle(forUpdating: file)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        var text = line + "\n"
        if end > 0 {
            try handle.seek(toOffset: end - 1)
            if try handle.read(upToCount: 1) != Data("\n".utf8) { text = "\n" + text }
        }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }
}

/// Quick memos that have not reached Notion yet, oldest first. They stay on this Mac until they are sent.
public struct MemoQueue: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var text: String
        public var at: Date
        public init(text: String, at: Date) {
            self.text = text
            self.at = at
        }
    }

    public static let maxItems = 500
    public var items: [Item]

    public init(items: [Item] = []) { self.items = items }

    public static func file(home: String) -> URL {
        Paths.configDir(home: home).appendingPathComponent("unsent-memos.json")
    }

    /// False when the text is empty or the queue is full.
    @discardableResult
    public mutating func add(_ raw: String, at date: Date) -> Bool {
        let text = EntryText.clean(raw)
        guard !text.isEmpty, items.count < MemoQueue.maxItems else { return false }
        items.append(Item(text: text, at: date))
        return true
    }

    /// A missing file is an empty queue. `readable` is false for a file that is there but cannot be understood, and
    /// also when some of its entries cannot: those are left out, the rest are kept, and the caller keeps the file
    /// aside before writing it again.
    public static func load(from url: URL) -> (queue: MemoQueue, readable: Bool) {
        guard let data = try? Data(contentsOf: url) else { return (MemoQueue(), !FileManager.default.fileExists(atPath: url.path)) }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let list = root["items"] as? [Any] else {
            return (MemoQueue(), false)
        }
        let stamp = ISO8601DateFormatter()
        var items: [Item] = []
        for entry in list {
            guard let fields = entry as? [String: Any], let raw = fields["text"] as? String,
                  let at = (fields["at"] as? String).flatMap({ stamp.date(from: $0) }) else { continue }
            let text = EntryText.clean(raw)
            if !text.isEmpty { items.append(Item(text: text, at: at)) }
        }
        let kept = Array(items.prefix(maxItems))
        return (MemoQueue(items: kept), kept.count == list.count)
    }

    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(self).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

/// The quick memos written lately, oldest first, so the HUD can show the last few. Notion holds them all; this is
/// this Mac's copy, kept whether or not a memo has been sent yet.
public enum RecentMemos {
    public static let kept = 50
    public static let shown = 3

    public static func file(home: String) -> URL {
        Paths.configDir(home: home).appendingPathComponent("recent-memos.json")
    }

    /// `items` with `item` at the end, cut to the newest `kept`.
    public static func adding(_ item: MemoQueue.Item, to items: [MemoQueue.Item]) -> [MemoQueue.Item] {
        Array((items + [item]).suffix(kept))
    }

    /// The newest `shown` memos, newest first: `{text, when, waiting, old}`. `waiting` are the memos not yet in Notion.
    public static func rows(_ items: [MemoQueue.Item], waiting: [MemoQueue.Item], now: Date, calendar: Calendar) -> [[String: Any]] {
        items.suffix(shown).reversed().map { item -> [String: Any] in
            ["text": item.text, "when": RecordTime.label(item.at, now: now, calendar: calendar),
             "waiting": waiting.contains(item), "old": !calendar.isDate(item.at, inSameDayAs: now)]
        }
    }
}

/// The one Notion call the HUD makes: add a to-do line at the end of a page.
public enum Notion {
    public static let version = "2022-06-28"
    public static let keychainService = "local.bridgehud.notion"
    public static let keychainAccount = "token"
    public static let maxContentUnits = 2000

    public enum Outcome: Equatable, Sendable {
        case sent
        /// The key is wrong (401) or the page is not shared with the integration (403, 404): trying again will not help.
        case refused(Int)
        /// Busy or broken for now (429, 5xx, no answer): try again later.
        case later
    }

    /// The 32 hex digits of a page id, from the id itself (with or without dashes) or from the page's address.
    public static func pageID(from setting: String?) -> String? {
        guard var text = setting?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        // A page opened as a peek has its parent in the path and itself in `p=`.
        if let query = text.split(separator: "?", maxSplits: 1).dropFirst().first {
            for pair in query.split(whereSeparator: { $0 == "&" || $0 == "#" }) where pair.hasPrefix("p=") {
                let hex = pair.dropFirst(2).replacingOccurrences(of: "-", with: "")
                if hex.count == 32, hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) { return hex.lowercased() }
            }
        }
        if let cut = text.firstIndex(where: { $0 == "?" || $0 == "#" }) { text = String(text[..<cut]) }
        let tail = text.split(separator: "/").last.map(String.init) ?? text
        let hex = tail.replacingOccurrences(of: "-", with: "").suffix(32)
        guard hex.count == 32, hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return hex.lowercased()
    }

    /// nil when the page id or the key cannot be put into a request.
    public static func request(pageID: String, token: String, text: String) -> URLRequest? {
        let key = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard pageID.count == 32, pageID.allSatisfy({ $0.isASCII && $0.isHexDigit }), !key.isEmpty,
              key.allSatisfy({ $0.isASCII && !$0.isWhitespace && !$0.isNewline }),
              let url = URL(string: "https://api.notion.com/v1/blocks/\(pageID)/children") else { return nil }
        // Notion takes at most 2000 UTF-16 units in one text; whole characters are dropped from the end to fit.
        var content = EntryText.clean(text)
        while content.utf16.count > maxContentUnits { content.removeLast() }
        let line: [String: Any] = ["object": "block", "type": "to_do",
                                   "to_do": ["rich_text": [["type": "text", "text": ["content": content]]], "checked": false]]
        guard let body = try? JSONSerialization.data(withJSONObject: ["children": [line]]) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(version, forHTTPHeaderField: "Notion-Version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return request
    }

    /// `status` nil: no answer came. A 503 whose body lists the lines it added (`additional_data.committed_child_ids`)
    /// did save the memo, and Notion says not to repeat such a write.
    public static func outcome(status: Int?, body: Data? = nil) -> Outcome {
        switch status {
        case 200?: return .sent
        case 400?, 401?, 403?, 404?: return .refused(status ?? 0)
        case 503?:
            guard let body, body.count <= 100_000, let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                  let extra = object["additional_data"] as? [String: Any],
                  let added = extra["committed_child_ids"] as? [Any], !added.isEmpty else { return .later }
            return .sent
        default: return .later
        }
    }

    /// Seconds to wait before try number `attempt` (1 is the first retry): 60, 120, 240 … at most 15 minutes; longer
    /// when the answer's `Retry-After` asks for it, up to an hour.
    public static func retryDelay(attempt: Int, retryAfter: Int? = nil) -> TimeInterval {
        let backoff = min(900, 60 * pow(2, Double(max(0, min(attempt, 10) - 1))))
        guard let retryAfter, retryAfter > 0 else { return backoff }
        return max(backoff, Double(min(retryAfter, 3600)))
    }
}

/// A global shortcut as the settings write it ("ctrl+alt+l") and as the system registers it.
public struct HotKeySpec: Equatable, Sendable {
    public static let defaultText = "ctrl+alt+l"
    /// Carbon's modifier bits.
    public static let command: UInt32 = 0x100, shift: UInt32 = 0x200, option: UInt32 = 0x800, control: UInt32 = 0x1000
    private static let keyCodes: [String: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "o": 31, "u": 32,
        "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, "space": 49,
    ]

    public var keyCode: UInt32
    public var modifiers: UInt32

    /// "⌃⌥L": the shortcut as the HUD writes it.
    public var label: String {
        var out = ""
        if modifiers & HotKeySpec.control != 0 { out += "⌃" }
        if modifiers & HotKeySpec.option != 0 { out += "⌥" }
        if modifiers & HotKeySpec.shift != 0 { out += "⇧" }
        if modifiers & HotKeySpec.command != 0 { out += "⌘" }
        let key = HotKeySpec.keyCodes.first { $0.value == keyCode }?.key ?? ""
        return out + (key == "space" ? "Space" : key.uppercased())
    }

    /// "ctrl+alt+l", in any order and case; `option`/`opt`, `control`, `cmd`/`command` are understood. One key and at
    /// least one of ctrl, alt or cmd, so a plain or shifted letter can never be taken away from typing.
    public static func parse(_ text: String?) -> HotKeySpec? {
        guard let text else { return nil }
        var modifiers: UInt32 = 0
        var key: UInt32?
        for part in text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "ctrl", "control": modifiers |= control
            case "alt", "option", "opt": modifiers |= option
            case "cmd", "command": modifiers |= command
            case "shift": modifiers |= shift
            default:
                guard key == nil, let code = keyCodes[part] else { return nil }
                key = code
            }
        }
        guard let key, modifiers & (control | option | command) != 0 else { return nil }
        return HotKeySpec(keyCode: key, modifiers: modifiers)
    }

    /// The setting when it can be read, else the default.
    public static func from(setting: String?) -> HotKeySpec {
        parse(setting) ?? parse(defaultText) ?? HotKeySpec(keyCode: 37, modifiers: control | option)
    }
}
