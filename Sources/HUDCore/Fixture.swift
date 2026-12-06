import Foundation

/// One VEVENT of a calendar feed: what the fixture reader needs of it.
public struct ICSEvent: Equatable, Sendable {
    public var summary: String
    public var start: Date
    public var status: String

    public init(summary: String, start: Date, status: String = "") {
        self.summary = summary
        self.start = start
        self.status = status
    }
}

/// A small reader for iCalendar text from the network: it takes only SUMMARY, DTSTART and STATUS of each VEVENT
/// and gives up nothing but the entries it cannot read.
public enum ICS {
    public static let maxEvents = 5000
    public static let maxSummaryLength = 200

    /// Entries with a summary and a start time, in the order of the text. Date-only entries have no time and are left out.
    public static func events(from text: String) -> [ICSEvent] {
        var result: [ICSEvent] = []
        var open = false
        var summary: String?
        var start: Date?
        var status = ""
        for line in unfolded(text) {
            if line == "BEGIN:VEVENT" {
                open = true
                summary = nil
                start = nil
                status = ""
            } else if line == "END:VEVENT" {
                if open, let summary, let start {
                    result.append(ICSEvent(summary: summary, start: start, status: status))
                    if result.count == maxEvents { break }
                }
                open = false
            } else if open, let colon = line.firstIndex(of: ":") {
                let head = line[..<colon]
                let value = String(line[line.index(after: colon)...])
                let name = head.split(separator: ";", maxSplits: 1).first.map { $0.uppercased() } ?? ""
                switch name {
                case "SUMMARY": summary = String(unescaped(value).prefix(maxSummaryLength))
                case "DTSTART": start = date(value, params: String(head))
                case "STATUS": status = value.trimmingCharacters(in: .whitespaces).uppercased()
                default: break
                }
            }
        }
        return result
    }

    /// Lines with CRLF or LF ends; a line that starts with a space or a tab continues the one before.
    static func unfolded(_ text: String) -> [String] {
        var lines: [String] = []
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").split(separator: "\n", omittingEmptySubsequences: true) {
            if let first = raw.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else {
                lines.append(String(raw))
            }
        }
        return lines
    }

    static func unescaped(_ value: String) -> String {
        var out = ""
        var escaped = false
        for ch in value {
            if escaped {
                out.append(ch == "n" || ch == "N" ? " " : ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else {
                out.append(ch)
            }
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// `20261212T173000Z` is UTC; without the Z the time is in the TZID of `params`, or UTC when there is none or
    /// it is unknown. A date without a time is nil.
    static func date(_ value: String, params: String) -> Date? {
        let text = value.trimmingCharacters(in: .whitespaces)
        let utc = text.hasSuffix("Z")
        let digits = Array((utc ? String(text.dropLast()) : text).utf8)
        guard digits.count == 15, digits[8] == UInt8(ascii: "T") else { return nil }
        func number(_ from: Int, _ count: Int) -> Int? {
            var n = 0
            for b in digits[from..<from + count] {
                guard b >= 48, b <= 57 else { return nil }
                n = n * 10 + Int(b - 48)
            }
            return n
        }
        guard let y = number(0, 4), let mo = number(4, 2), let d = number(6, 2), let h = number(9, 2), let mi = number(11, 2), let s = number(13, 2),
              (1...12).contains(mo), (1...31).contains(d), h < 24, mi < 60, s < 61 else { return nil }
        var zone = TimeZone(identifier: "UTC")
        if !utc, let range = params.range(of: "TZID=", options: .caseInsensitive) {
            let id = params[range.upperBound...].prefix { $0 != ";" && $0 != ":" }.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            zone = TimeZone(identifier: id) ?? zone
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone ?? .gmt
        return calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))
    }
}

public struct Fixture: Equatable, Sendable {
    public var home: String
    public var away: String
    public var kickoff: Date

    public init(home: String, away: String, kickoff: Date) {
        self.home = home
        self.away = away
        self.kickoff = kickoff
    }
}

/// The feed's entries as fixtures, and when to fetch it again.
public enum FixtureFeed {
    public static let defaultURL = "https://ics.fixtur.es/v2/chelsea.ics"
    public static let maxBytes = 2_000_000
    public static let refreshInterval: TimeInterval = 24 * 3600
    /// At launch a copy younger than this is used as it is.
    public static let launchFreshness: TimeInterval = 6 * 3600
    public static let retryInterval: TimeInterval = 3600
    private static let offWords = ["postponed", "cancelled", "canceled", "abandoned"]

    /// Fixtures by kickoff. Left out: entries with a score (played), postponed or cancelled ones, and summaries
    /// that are not "Home - Away". Tags like "[CL]" are dropped.
    public static func fixtures(from events: [ICSEvent]) -> [Fixture] {
        events.compactMap { event -> Fixture? in
            guard event.status != "CANCELLED" else { return nil }
            var text = event.summary
            let lower = text.lowercased()
            guard !offWords.contains(where: lower.contains) else { return nil }
            while let a = text.firstIndex(of: "["), let b = text[a...].firstIndex(of: "]") { text.removeSubrange(a...b) }
            text = text.trimmingCharacters(in: .whitespaces)
            if text.hasSuffix(")"), let a = text.lastIndex(of: "("), text[a...].contains(where: \.isNumber) { return nil }
            let sides = text.components(separatedBy: " - ").map { $0.trimmingCharacters(in: .whitespaces) }
            guard sides.count == 2, !sides[0].isEmpty, !sides[1].isEmpty else { return nil }
            return Fixture(home: sides[0], away: sides[1], kickoff: event.start)
        }.sorted { $0.kickoff < $1.kickoff }
    }

    /// The first fixture that has not kicked off.
    public static func next(_ fixtures: [Fixture], now: Date) -> Fixture? {
        fixtures.filter { $0.kickoff > now }.min { $0.kickoff < $1.kickoff }
    }

    /// The address to fetch: the setting when it is an https address, else the default.
    public static func url(from setting: String?) -> URL {
        let fallback = URL(string: defaultURL)!
        guard let text = setting?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.isEmpty == false else { return fallback }
        return url
    }

    /// Whether to fetch now. `lastSuccess` is when the copy on disk was fetched, `lastAttempt` the last try since launch.
    public static func isDue(now: Date, lastSuccess: Date?, lastAttempt: Date?) -> Bool {
        if let lastAttempt {
            let waited = now.timeIntervalSince(lastAttempt)
            if waited >= 0 && waited < retryInterval { return false }
        }
        guard let lastSuccess else { return true }
        let age = now.timeIntervalSince(lastSuccess)
        return age < 0 || age >= (lastAttempt == nil ? launchFreshness : refreshInterval)
    }
}

/// Three letters for a club.
public enum TeamCode {
    private static let known: [String: String] = [
        "chelsea": "CHE", "arsenal": "ARS", "manchester city": "MCI", "manchester united": "MUN", "liverpool": "LIV",
        "tottenham hotspur": "TOT", "newcastle united": "NEW", "aston villa": "AVL", "brighton & hove albion": "BHA",
        "crystal palace": "CRY", "everton": "EVE", "wolverhampton wanderers": "WOL", "leeds united": "LEE",
        "west ham united": "WHU", "brentford": "BRE", "leicester city": "LEI", "fulham": "FUL", "nottingham forest": "NFO",
        "bournemouth": "BOU", "burnley": "BUR", "southampton": "SOU", "sheffield united": "SHU", "luton town": "LUT",
        "ipswich town": "IPS", "sunderland": "SUN", "coventry city": "COV", "hull city": "HUL", "watford": "WAT",
        "norwich city": "NOR", "middlesbrough": "MID", "west bromwich albion": "WBA", "real madrid": "RMA",
        "bayern munchen": "BAY", "bayern munich": "BAY", "juventus": "JUV", "ac milan": "MIL", "paris saint-germain": "PSG",
        "barcelona": "BAR", "atletico madrid": "ATM", "borussia dortmund": "BVB", "inter": "INT", "internazionale": "INT",
        "benfica": "BEN", "porto": "POR", "ajax": "AJA", "napoli": "NAP", "sevilla": "SEV",
    ]
    private static let fillers: Set<String> = ["fc", "afc", "cf", "sc"]

    public static func code(for name: String) -> String {
        let plain = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        let words = plain.split(whereSeparator: \.isWhitespace).map(String.init).filter { !fillers.contains($0) }
        if let hit = known[words.joined(separator: " ")] { return hit }
        let letters = words.joined().filter { $0.isASCII && $0.isLetter }
        if letters.count >= 3 { return String(letters.prefix(3)).uppercased() }
        let rest = String(name.trimmingCharacters(in: .whitespaces).prefix(3)).uppercased()
        return rest.isEmpty ? "?" : rest
    }
}

/// The `fixture` value the page draws.
public enum FixtureView {
    private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    /// "Sun 02:30 KST": the weekday and the time in Korea.
    public static func when(_ kickoff: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .gmt
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: kickoff)
        return String(format: "%@ %02d:%02d KST", weekdays[((c.weekday ?? 1) - 1 + 7) % 7], c.hour ?? 0, c.minute ?? 0)
    }

    /// `{hidden, home, away, when, kickoff, stale}`. No fixture to show: `hidden`. `stale`: the last fetch failed,
    /// so this is what was received before.
    public static func payload(next: Fixture?, stale: Bool) -> [String: Any] {
        guard let next else { return ["hidden": true, "home": "", "away": "", "when": "", "kickoff": 0, "stale": false] }
        return ["hidden": false, "home": TeamCode.code(for: next.home), "away": TeamCode.code(for: next.away),
                "when": when(next.kickoff), "kickoff": Int(next.kickoff.timeIntervalSince1970), "stale": stale]
    }
}
