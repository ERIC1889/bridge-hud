import Foundation

/// One record of a project's journal: a problem, a decision or a fix, written at a time.
public struct Record: Equatable, Sendable {
    public var kind: EntryKind
    public var text: String
    public var at: Date

    public init(kind: EntryKind, text: String, at: Date) {
        self.kind = kind
        self.text = text
        self.at = at
    }
}

extension Record {
    /// What a row names its record by: when, what kind, and a mark of its words. Records alike in all three share
    /// the name; the newest of them is then meant.
    public var key: String { "\(Int(at.timeIntervalSince1970))-\(kind.rawValue)-\(Fingerprint.of(text))" }
}

extension Journal {
    /// A journal larger than this is not read: the HUD shows a few lines of it and Codex gets it in one request.
    public static let maxBytes = 1_000_000

    /// `text` (a journal file's content) with the lowest line that reads as `record` rewritten as `replacement` (its
    /// time and its indent stay), or taken out when `replacement` is nil. Every other line, and every line ending,
    /// stays as it is; so does the line itself when the replacement says what it already says.
    /// nil: no line reads as `record`, or the replacement cannot be a record line.
    public static func changing(_ record: Record, to replacement: (kind: EntryKind, text: String)?, in text: String, calendar: Calendar) -> String? {
        var line: String?
        var same = false
        if let replacement {
            let words = EntryText.clean(replacement.text)
            guard replacement.kind != .memo, !words.isEmpty else { return nil }
            line = self.line(kind: replacement.kind, text: words, at: record.at, calendar: calendar)
            same = replacement.kind == record.kind && words == record.text
        }
        // The lines with their own endings ("\n", "\r\n", or none at the end of the file).
        var parts: [(body: Substring, end: Substring)] = []
        var start = text.startIndex
        for i in text.indices where text[i].isNewline {
            let after = text.index(after: i)
            parts.append((text[start..<i], text[i..<after]))
            start = after
        }
        if start < text.endIndex { parts.append((text[start...], "")) }
        guard let found = parts.lastIndex(where: { records(in: String($0.body), calendar: calendar) == [record] }) else { return nil }
        var out = ""
        for (n, part) in parts.enumerated() {
            if n == found, !same {
                if let line { out += part.body.prefix { $0 == " " || $0 == "\t" } + line + part.end }
            } else {
                out += part.body + part.end
            }
        }
        return out
    }

    /// Rewrites or takes out `record` in `file`. False when the file is missing, too large, not text, or holds no
    /// line that reads as `record` (it was edited meanwhile); the file is then left alone.
    public static func change(_ record: Record, to replacement: (kind: EntryKind, text: String)?, in file: URL, calendar: Calendar) throws -> Bool {
        guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= maxBytes,
              let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8),
              let next = changing(record, to: replacement, in: text, calendar: calendar) else { return false }
        guard next != text else { return true } // it already says so: the file is not touched
        try Data(next.utf8).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return true
    }

    /// The records in a journal's text, in the file's order. Anything that is not a record line (the heading, notes
    /// written by hand, a line whose date does not exist) is skipped.
    public static func records(in text: String, calendar: Calendar) -> [Record] {
        var out: [Record] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("- ") else { continue }
            let parts = line.dropFirst(2).split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4,
                  let kind = EntryKind.allCases.first(where: { $0 != .memo && "[\($0.label)]" == String(parts[2]) }),
                  let at = date(day: String(parts[0]), time: String(parts[1]), calendar: calendar) else { continue }
            let text = parts[3].trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { out.append(Record(kind: kind, text: text, at: at)) }
        }
        return out
    }

    /// "2026-12-07" and "14:32" as a time in `calendar`; nil for anything else, also for a day like 02-31.
    static func date(day: String, time: String, calendar: Calendar) -> Date? {
        let d = day.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        let t = time.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard d.count == 3, t.count == 2, let year = d[0], let month = d[1], let dayOfMonth = d[2], let hour = t[0], let minute = t[1],
              (1...9999).contains(year), (1...12).contains(month), (1...31).contains(dayOfMonth),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        var c = DateComponents()
        c.year = year
        c.month = month
        c.day = dayOfMonth
        c.hour = hour
        c.minute = minute
        guard let date = calendar.date(from: c) else { return nil }
        let back = calendar.dateComponents([.month, .day], from: date)
        return back.month == month && back.day == dayOfMonth ? date : nil
    }

    /// The records of the file; none when it is missing, too large or unreadable.
    public static func read(_ file: URL, calendar: Calendar) -> [Record] {
        guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= maxBytes,
              let data = try? Data(contentsOf: file) else { return [] }
        return records(in: String(decoding: data, as: UTF8.self), calendar: calendar)
    }
}

public enum RecordTime {
    /// "12:02" for today (after `todayPrefix`), "어제 23:05" for yesterday, "12월 5일" before that, with the year when
    /// it is another year. A time ahead of today (a hand edit) is written as a date too.
    public static func label(_ date: Date, now: Date, calendar: Calendar, todayPrefix: String = "") -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let clock = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return todayPrefix + clock }
        if days == 1 { return "어제 " + clock }
        let day = "\(c.month ?? 0)월 \(c.day ?? 0)일"
        return c.year == calendar.component(.year, from: now) ? day : "\(c.year ?? 0)년 " + day
    }
}

/// What the Log widget shows: the project's newest records.
public enum LogView {
    public static let shown = 4
    public static let emptyLabel = "아직 기록이 없습니다"

    public static func countLabel(_ count: Int) -> String { "기록 \(count)건" }

    /// `project` nil: no project is registered, so nothing can be written.
    public static func payload(project: String?, records: [Record], hotkey: String, now: Date, calendar: Calendar) -> [String: Any] {
        // Newest first; of two records in the same minute the one further down the file is the newer.
        let recent = records.enumerated().sorted { ($0.element.at, $0.offset) > ($1.element.at, $1.offset) }.prefix(shown)
        return [
            "project": project ?? "",
            "count": countLabel(records.count),
            "empty": records.isEmpty ? emptyLabel : "",
            "canWrite": project != nil,
            "canOpen": project != nil && !records.isEmpty,
            "hotkey": hotkey,
            "items": recent.map { entry -> [String: Any] in
                let r = entry.element
                var row: [String: Any] = ["kind": r.kind.rawValue, "label": r.kind.label, "text": r.text,
                                          "when": RecordTime.label(r.at, now: now, calendar: calendar),
                                          "old": !calendar.isDate(r.at, inSameDayAs: now)]
                // The name is what lets a row be pressed and rewritten in the input window. A line written by hand
                // that the window would not give back whole (too long, a tab in it) gets none: it is edited in the file.
                if EntryText.clean(r.text) == r.text { row["id"] = r.key }
                return row
            },
        ]
    }
}
