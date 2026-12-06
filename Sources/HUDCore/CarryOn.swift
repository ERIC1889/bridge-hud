import Foundation

public struct Memo: Equatable, Sendable {
    public var text: String
    public var editedAt: Date

    public init(text: String, editedAt: Date) {
        self.text = text
        self.editedAt = editedAt
    }
}

public struct CarryOnData: Equatable, Sendable {
    /// Name of the project being shown.
    public var current: String?
    /// By project name; memos of projects no longer registered stay.
    public var memos: [String: Memo]

    public init(current: String? = nil, memos: [String: Memo] = [:]) {
        self.current = current
        self.memos = memos
    }
}

/// The one-line "next thing to do" per project:
/// `{"current": "name", "memos": {"name": {"text": "…", "editedAt": 1796540000}}}`.
public enum CarryOnStore {
    public static let maxMemoLength = 200

    public static func cleanMemo(_ raw: String) -> String {
        let spaced = raw.map { $0.isNewline || $0 == "\t" ? " " : $0 }
        var out = ""
        var lastWasSpace = false
        for ch in spaced {
            if ch == " " {
                if lastWasSpace { continue }
                lastWasSpace = true
            } else {
                lastWasSpace = false
            }
            out.append(ch)
        }
        return String(out.trimmingCharacters(in: .whitespaces).prefix(maxMemoLength))
    }

    /// No file: empty and readable. A file that cannot be understood: empty and not readable.
    /// A malformed memo is skipped on its own and the rest is read, but the file then counts as not readable,
    /// so the first save keeps the old file as `.broken` instead of dropping that memo unseen.
    public static func load(from url: URL) -> (data: CarryOnData, readable: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (CarryOnData(), true) }
        guard let raw = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else {
            return (CarryOnData(), false)
        }
        var memos: [String: Memo] = [:]
        var skipped = false
        if let list = object["memos"] as? [String: Any] {
            for (name, value) in list {
                guard let entry = value as? [String: Any],
                      let text = entry["text"] as? String,
                      let seconds = (entry["editedAt"] as? NSNumber).flatMap({ $0 === kCFBooleanTrue || $0 === kCFBooleanFalse ? nil : $0.doubleValue })
                else { skipped = true; continue }
                memos[name] = Memo(text: text, editedAt: Date(timeIntervalSince1970: seconds))
            }
        }
        return (CarryOnData(current: object["current"] as? String, memos: memos), !skipped)
    }

    /// With `keepBroken`, the file now on disk is first copied to `<name>.broken` (overwriting an older copy).
    public static func save(_ data: CarryOnData, to url: URL, keepBroken: Bool) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if keepBroken, fm.fileExists(atPath: url.path) {
            let kept = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".broken")
            try? fm.removeItem(at: kept)
            try fm.copyItem(at: url, to: kept)
        }
        var memos: [String: Any] = [:]
        for (name, memo) in data.memos {
            memos[name] = ["text": memo.text, "editedAt": memo.editedAt.timeIntervalSince1970]
        }
        var object: [String: Any] = ["memos": memos]
        if let current = data.current { object["current"] = current }
        let bytes = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        try bytes.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public static func currentProject(_ data: CarryOnData, projects: [Project]) -> Project? {
        if let name = data.current, let hit = projects.first(where: { $0.name == name }) { return hit }
        let withMemo = projects.compactMap { p in data.memos[p.name].map { (p, $0.editedAt) } }
        if let latest = withMemo.max(by: { $0.1 < $1.1 }) { return latest.0 }
        return projects.first
    }

    /// How many registered projects have a line written.
    public static func memoCount(_ data: CarryOnData, projects: [Project]) -> Int {
        projects.filter { !(data.memos[$0.name]?.text ?? "").isEmpty }.count
    }

    public static func nextProject(after name: String?, projects: [Project]) -> Project? {
        guard !projects.isEmpty else { return nil }
        guard let name, let i = projects.firstIndex(where: { $0.name == name }) else { return projects[0] }
        return projects[(i + 1) % projects.count]
    }

    public static func settingMemo(_ data: CarryOnData, project: String, text: String, at: Date) -> CarryOnData {
        let clean = cleanMemo(text)
        if (data.memos[project]?.text ?? "") == clean { return data } // no memo reads as the empty line
        var next = data
        next.memos[project] = Memo(text: clean, editedAt: at)
        next.current = project
        return next
    }

    public static func lastLabel(_ editedAt: Date?, now: Date, calendar: Calendar) -> String {
        guard let editedAt else { return "" }
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: editedAt)
        let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        if calendar.isDate(editedAt, inSameDayAs: now) { return "오늘 \(time)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(editedAt, inSameDayAs: yesterday) { return "어제 \(time)" }
        if c.year == calendar.component(.year, from: now) { return "\(c.month ?? 0)월 \(c.day ?? 0)일" }
        return "\(c.year ?? 0)년 \(c.month ?? 0)월 \(c.day ?? 0)일"
    }
}
