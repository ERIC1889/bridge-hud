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
    /// In unicode scalars.
    public static let maxSummaryLength = 200

    /// Entries with a summary and a start time, in the order of the text. Date-only entries have no time and are left out.
    public static func events(from text: String) -> [ICSEvent] {
        var result: [ICSEvent] = []
        var open = false
        var summary: String?
        var start: Date?
        var status = ""
        var nested = 0 // components inside the event (an alarm has a SUMMARY of its own)
        for line in unfolded(text) {
            let marker = line.trimmingCharacters(in: .whitespaces).uppercased()
            if !open {
                if marker == "BEGIN:VEVENT" {
                    open = true
                    nested = 0
                    summary = nil
                    start = nil
                    status = ""
                }
            } else if marker.hasPrefix("BEGIN:") {
                nested += 1
            } else if nested > 0 {
                if marker.hasPrefix("END:") { nested -= 1 }
            } else if marker == "END:VEVENT" {
                if let summary, let start {
                    result.append(ICSEvent(summary: summary, start: start, status: status))
                    if result.count == maxEvents { break }
                }
                open = false
            } else if let colon = line.firstIndex(of: ":") {
                let head = line[..<colon]
                let value = String(line[line.index(after: colon)...])
                let name = head.split(separator: ";", maxSplits: 1).first.map { $0.uppercased() } ?? ""
                switch name {
                // Cut on scalars: one character can carry any number of combining marks.
                case "SUMMARY": summary = String(String.UnicodeScalarView(unescaped(value).unicodeScalars.prefix(maxSummaryLength)))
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
    private static let separators = [" - ", " – ", " vs. ", " vs ", " v "]

    /// Fixtures by kickoff. Left out: entries with a score (played), postponed or cancelled ones, and summaries
    /// that are not two sides ("Home - Away", "Home v Away", "Home vs Away"). Tags like "[CL]" and a closing note
    /// like "(2nd leg)" are dropped.
    public static func fixtures(from events: [ICSEvent]) -> [Fixture] {
        events.compactMap { event -> Fixture? in
            guard event.status != "CANCELLED" else { return nil }
            var text = event.summary
            let lower = text.lowercased()
            guard !offWords.contains(where: lower.contains) else { return nil }
            while let a = text.firstIndex(of: "["), let b = text[a...].firstIndex(of: "]") { text.removeSubrange(a...b) }
            // "(2-1)", "(2-1 aet)", "(4-3 p)": played.
            if text.range(of: #"\(\s*\d+\s*[-–:]\s*\d+[^()]*\)\s*$"#, options: .regularExpression) != nil { return nil }
            while let note = text.range(of: #"\s*\([^()]*\)\s*$"#, options: .regularExpression) { text.removeSubrange(note) }
            guard let (home, away) = sides(of: text) else { return nil }
            return Fixture(home: home, away: away, kickoff: event.start)
        }.sorted { $0.kickoff < $1.kickoff }
    }

    /// The two names around the one separator the text has; nil for none or for more than two sides.
    static func sides(of text: String) -> (String, String)? {
        for separator in separators {
            guard let cut = text.range(of: separator, options: .caseInsensitive) else { continue }
            let rest = text[cut.upperBound...]
            guard rest.range(of: separator, options: .caseInsensitive) == nil else { continue }
            let home = text[..<cut.lowerBound].trimmingCharacters(in: .whitespaces)
            let away = rest.trimmingCharacters(in: .whitespaces)
            if !home.isEmpty, !away.isEmpty { return (home, away) }
        }
        return nil
    }

    /// The first fixture that has not kicked off.
    public static func next(_ fixtures: [Fixture], now: Date) -> Fixture? {
        fixtures.filter { $0.kickoff > now }.min { $0.kickoff < $1.kickoff }
    }

    /// The setting as an address, or nil when it cannot be used: only https is fetched, and a calendar's
    /// `webcal://` subscribe link is read as https.
    public static func usable(_ setting: String?) -> URL? {
        guard var text = setting?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        if text.lowercased().hasPrefix("webcal://") { text = "https://" + text.dropFirst("webcal://".count) }
        guard let url = URL(string: text), url.scheme?.lowercased() == "https", url.host?.isEmpty == false else { return nil }
        return url
    }

    /// The address to fetch: the setting when it can be used, else the default.
    public static func url(from setting: String?) -> URL { usable(setting) ?? URL(string: defaultURL)! }

    /// Something is written in the setting but it is not used.
    public static func isIgnored(_ setting: String?) -> Bool {
        setting?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false && usable(setting) == nil
    }

    /// Whether to fetch now. `lastSuccess` is when the copy on disk was fetched, `lastAttempt` the last try since
    /// launch, `failed` whether that try failed: a failed try is repeated after `retryInterval`, whatever the copy's age.
    public static func isDue(now: Date, lastSuccess: Date?, lastAttempt: Date?, failed: Bool = false) -> Bool {
        if let lastAttempt {
            let waited = now.timeIntervalSince(lastAttempt)
            if waited >= 0 && waited < retryInterval { return false }
        }
        if failed { return true }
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
        // A name in another script: its first three letters or digits, scalar by scalar, so no pile of combining
        // marks comes along.
        let plainKinds: Set<Unicode.GeneralCategory> = [.uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber]
        let rest = String(String.UnicodeScalarView(name.unicodeScalars.filter { plainKinds.contains($0.properties.generalCategory) }.prefix(3))).uppercased()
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
