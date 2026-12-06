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

/// A short mark of a text, the same on every run: part of the name a row is pressed by.
enum Fingerprint {
    static func of(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325 // FNV-1a
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }
}

/// Quick memos that have not reached Notion yet, oldest first, and the changes Notion has not heard of yet (a memo
/// that was rewritten or removed after it was sent). They stay on this Mac until Notion has taken them.
public struct MemoQueue: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var text: String
        public var at: Date
        /// The name Notion gave the memo's line once it was there (32 hex digits); nil before, and for a memo sent
        /// before lines were remembered.
        public var block: String?
        public init(text: String, at: Date, block: String? = nil) {
            self.text = text
            self.at = at
            self.block = block
        }
    }

    /// What Notion is still to be told about a line it has: its new words, or (`text` nil) that it is to go.
    /// In the file a removal is written out (`"remove": true`): an entry that merely lost its words is not one.
    public struct Change: Codable, Equatable, Sendable {
        public var block: String
        public var text: String?
        public init(block: String, text: String?) {
            self.block = block
            self.text = text
        }

        private enum Keys: String, CodingKey { case block, text, remove }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            block = try c.decode(String.self, forKey: .block)
            text = try c.decodeIfPresent(String.self, forKey: .text)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(block, forKey: .block)
            if let text { try c.encode(text, forKey: .text) } else { try c.encode(true, forKey: .remove) }
        }
    }

    public static let maxItems = 500
    public var items: [Item]
    public var changes: [Change]

    public init(items: [Item] = [], changes: [Change] = []) {
        self.items = items
        self.changes = changes
    }

    /// How much Notion has not taken yet: memos to send and changes to make.
    public var waitingCount: Int { items.count + changes.count }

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
            if !text.isEmpty { items.append(Item(text: text, at: at, block: Notion.blockName(fields["block"] as? String))) }
        }
        var changes: [Change] = []
        for entry in root["changes"] as? [Any] ?? [] {
            guard let fields = entry as? [String: Any], let block = Notion.blockName(fields["block"] as? String) else { continue }
            if let raw = fields["text"] as? String {
                let text = EntryText.clean(raw)
                if !text.isEmpty { changes.append(Change(block: block, text: text)) }
            } else if fields["text"] == nil, fields["remove"] as? Bool == true {
                changes.append(Change(block: block, text: nil))
            }
        }
        let kept = Array(items.prefix(maxItems))
        return (MemoQueue(items: kept, changes: Array(changes.prefix(maxItems))), kept.count == list.count)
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

    /// The newest `shown` memos, newest first: `{id, text, when, waiting, old}`. `id` is what a press on the row
    /// names the memo by. `waiting`: Notion does not have the memo as it reads here yet (it is not sent, or it was
    /// rewritten since).
    public static func rows(_ items: [MemoQueue.Item], queue: MemoQueue, now: Date, calendar: Calendar) -> [[String: Any]] {
        items.suffix(shown).reversed().map { item -> [String: Any] in
            let waiting = queue.items.contains { $0.at == item.at } || queue.changes.contains { $0.block == item.block }
            return ["id": MemoEdit.key(item), "text": item.text, "when": RecordTime.label(item.at, now: now, calendar: calendar),
                    "waiting": waiting, "old": !calendar.isDate(item.at, inSameDayAs: now)]
        }
    }
}

/// Rewriting and removing quick memos. `recent` is this Mac's list (sent or not); the queue holds what Notion is
/// still to get. A memo not sent yet is simply sent as it now reads, or not at all. A memo Notion has is changed
/// there too when its line is known; one sent before lines were remembered changes on this Mac only.
public enum MemoEdit {
    public struct State: Equatable, Sendable {
        public var recent: [MemoQueue.Item]
        public var queue: MemoQueue
        public init(recent: [MemoQueue.Item], queue: MemoQueue) {
            self.recent = recent
            self.queue = queue
        }
    }

    /// What a row names its memo by: when it was written and a mark of its words.
    public static func key(_ item: MemoQueue.Item) -> String {
        "\(Int(item.at.timeIntervalSince1970))-\(Fingerprint.of(item.text))"
    }

    /// The newest memo named `key`, where it is in `recent`.
    public static func index(of key: String, in recent: [MemoQueue.Item]) -> Int? {
        recent.lastIndex { self.key($0) == key }
    }

    /// Where `item` waits in the queue to be sent: the entry written at the same time, with the same words when two
    /// were written in one second.
    private static func queued(_ item: MemoQueue.Item, in queue: MemoQueue) -> Int? {
        queue.items.firstIndex { $0.at == item.at && $0.text == item.text } ?? queue.items.firstIndex { $0.at == item.at }
    }

    /// nil: there is no such memo, the new text is empty, or no more changes can be kept for Notion.
    public static func rewrite(_ state: State, key: String, text raw: String) -> State? {
        let text = EntryText.clean(raw)
        guard !text.isEmpty, let i = index(of: key, in: state.recent) else { return nil }
        let old = state.recent[i]
        guard text != old.text else { return state }
        var next = state
        next.recent[i].text = text
        if let q = queued(old, in: next.queue) {
            next.queue.items[q].text = text
        } else if let block = old.block {
            next.queue.changes.removeAll { $0.block == block && $0.text != nil }
            guard next.queue.changes.count < MemoQueue.maxItems else { return nil }
            next.queue.changes.append(MemoQueue.Change(block: block, text: text))
        }
        return next
    }

    /// nil: there is no such memo, or no more changes can be kept for Notion.
    public static func remove(_ state: State, key: String) -> State? {
        guard let i = index(of: key, in: state.recent) else { return nil }
        var next = state
        let old = next.recent.remove(at: i)
        if let q = queued(old, in: next.queue) {
            next.queue.items.remove(at: q)
        } else if let block = old.block {
            next.queue.changes.removeAll { $0.block == block }
            guard next.queue.changes.count < MemoQueue.maxItems else { return nil }
            next.queue.changes.append(MemoQueue.Change(block: block, text: nil))
        }
        return next
    }

    public enum Step: Equatable, Sendable {
        case send(MemoQueue.Item)
        case change(MemoQueue.Change)
        /// Memos wait and there is no page to send them to.
        case needsPage
        case nothing
    }

    /// What goes to Notion next: the oldest memo, and when none can go, the oldest change. A change needs no page,
    /// only its line's name, so it does not wait for one.
    public static func step(_ queue: MemoQueue, hasPage: Bool) -> Step {
        if hasPage, let first = queue.items.first { return .send(first) }
        if let change = queue.changes.first { return .change(change) }
        return queue.items.isEmpty ? .nothing : .needsPage
    }

    /// Notion took `sent` (as it read when the request left) and named its line `block` (nil: it did not say).
    /// The memo leaves the queue and its line is remembered. If it was rewritten or removed while the request was
    /// on its way, Notion has the old words: a change follows.
    public static func delivered(_ state: State, sent: MemoQueue.Item, block: String?) -> State {
        var next = state
        if let q = next.queue.items.firstIndex(where: { $0.at == sent.at }) {
            let now = next.queue.items.remove(at: q)
            if let r = next.recent.lastIndex(where: { $0.at == sent.at }) { next.recent[r].block = block }
            if now.text != sent.text, let block { next.queue.changes.append(MemoQueue.Change(block: block, text: now.text)) }
        } else if let block, !next.recent.contains(where: { $0.at == sent.at }) {
            next.queue.changes.append(MemoQueue.Change(block: block, text: nil))
        }
        return next
    }
}

/// The keys of the input window while a line that exists is edited. Removing cannot be undone, so the remove key
/// (⌘⌫) only asks and Enter answers: however long the remove key is held, and however often it repeats, nothing is
/// removed by it. Typing on or changing the kind takes the question back.
public enum EditKeys {
    public enum Key: Sendable { case removeLine, enter, typed, tab }
    public enum Action: Equatable, Sendable { case none, rewrite, remove }

    /// `armed`: the remove key was pressed and nothing else since.
    public static func press(_ key: Key, armed: Bool) -> (armed: Bool, action: Action) {
        switch key {
        case .removeLine: return (true, .none)
        case .enter: return (false, armed ? .remove : .rewrite)
        case .typed, .tab: return (false, .none)
        }
    }
}

/// The Notion calls the HUD makes: add a to-do line at the end of a page, and, for a memo rewritten or removed in
/// the HUD, change that line's words or send it to Notion's trash.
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

    /// A line's name as it goes into an address: 32 hex digits, lower case, no dashes; nil for anything else.
    public static func blockName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let hex = raw.replacingOccurrences(of: "-", with: "").lowercased()
        return hex.count == 32 && hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) ? hex : nil
    }

    /// A request to `path` under /v1/blocks/ with the key; nil when the key cannot be put into a request.
    private static func call(_ method: String, path: String, token: String, body: [String: Any]?) -> URLRequest? {
        let key = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.allSatisfy({ $0.isASCII && !$0.isWhitespace && !$0.isNewline }),
              let url = URL(string: "https://api.notion.com/v1/blocks/" + path) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = method
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue(version, forHTTPHeaderField: "Notion-Version")
        if let body {
            guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
        }
        return request
    }

    /// Notion takes at most 2000 UTF-16 units in one text; whole characters are dropped from the end to fit.
    private static func richText(_ text: String) -> [[String: Any]] {
        var content = EntryText.clean(text)
        while content.utf16.count > maxContentUnits { content.removeLast() }
        return [["type": "text", "text": ["content": content]]]
    }

    /// nil when the page id or the key cannot be put into a request.
    public static func request(pageID: String, token: String, text: String) -> URLRequest? {
        guard pageID.count == 32, pageID.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        let line: [String: Any] = ["object": "block", "type": "to_do", "to_do": ["rich_text": richText(text), "checked": false]]
        return call("PATCH", path: pageID + "/children", token: token, body: ["children": [line]])
    }

    /// The line named `block` gets new words. Whether it is ticked off is not sent, so that stays as it is in Notion.
    public static func updateRequest(block: String, token: String, text: String) -> URLRequest? {
        guard let name = blockName(block), name == block, !EntryText.clean(text).isEmpty else { return nil }
        return call("PATCH", path: name, token: token, body: ["to_do": ["rich_text": richText(text)]])
    }

    /// The line named `block` goes to Notion's trash, where it can be restored for a while.
    public static func deleteRequest(block: String, token: String) -> URLRequest? {
        guard let name = blockName(block), name == block else { return nil }
        return call("DELETE", path: name, token: token, body: nil)
    }

    /// The name of the line a memo became, from the answer to the request that added it: the first of `results`
    /// (200), or the line a 503 says it saved after all.
    public static func blockID(status: Int?, body: Data?) -> String? {
        guard status == 200 || status == 503, let body, body.count <= 1_000_000,
              let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return nil }
        // Later this name is all a rewrite or a removal goes by. It is taken only when the answer lists exactly the
        // one to-do line that was added; anything else, and the memo changes on this Mac only.
        if status == 200 {
            guard let results = object["results"] as? [Any], results.count == 1, let line = results[0] as? [String: Any],
                  line["type"] as? String == "to_do" else { return nil }
            return blockName(line["id"] as? String)
        }
        guard let saved = (object["additional_data"] as? [String: Any])?["committed_child_ids"] as? [Any], saved.count == 1 else { return nil }
        return blockName(saved[0] as? String)
    }

    public enum ChangeOutcome: Equatable, Sendable {
        case done
        /// The line cannot be changed and never will: it is no longer in Notion (404) or no longer a to-do line (400).
        case gone(Int)
        /// The key is wrong (401) or the integration may not change content (403): trying again will not help yet.
        case refused(Int)
        case later
    }

    /// How a rewrite or a removal ended. `status` nil: no answer came.
    public static func changeOutcome(status: Int?) -> ChangeOutcome {
        switch status {
        case 200?: return .done
        case 400?, 404?: return .gone(status ?? 0)
        case 401?, 403?: return .refused(status ?? 0)
        default: return .later
        }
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
