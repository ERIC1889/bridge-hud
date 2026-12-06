import Foundation

public struct UsageRecord: Equatable, Sendable {
    public var key: String
    public var at: Date
    public var tokens: Int
    public init(key: String, at: Date, tokens: Int) { self.key = key; self.at = at; self.tokens = tokens }
}

public enum TokenLine {
    /// Returns a usage record for an assistant line that carries `message.usage`; nil for anything else.
    public static func parse(_ line: Data) -> UsageRecord? {
        guard let root = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              root["type"] as? String == "assistant",
              let message = root["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let stamp = root["timestamp"] as? String,
              let at = parseTimestamp(stamp) else { return nil }
        if message["model"] as? String == "<synthetic>" { return nil }
        func count(_ k: String) -> Int { (usage[k] as? NSNumber)?.intValue ?? 0 }
        let tokens = count("input_tokens") + count("output_tokens") + count("cache_creation_input_tokens")
        let key = ((message["id"] as? String) ?? "") + ":" + ((root["requestId"] as? String) ?? "")
        return UsageRecord(key: key, at: at, tokens: tokens)
    }

    private static func parseTimestamp(_ s: String) -> Date? {
        if let d = try? Date(s, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return d }
        return try? Date(s, strategy: Date.ISO8601FormatStyle())
    }
}

public struct TokenLedger: Sendable {
    private var records: [String: UsageRecord] = [:]
    public init() {}

    public mutating func add(_ r: UsageRecord) { records[r.key] = r }

    public func total(onDayContaining d: Date, calendar: Calendar) -> Int {
        records.values.reduce(0) { calendar.isDate($1.at, inSameDayAs: d) ? $0 + $1.tokens : $0 }
    }

    /// Largest single-day total among the `days` local days ending with the day containing `d`.
    public func maxDailyTotal(days: Int, endingAt d: Date, calendar: Calendar) -> Int {
        var perDay: [Date: Int] = [:]
        let first = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: d)) ?? .distantPast
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: d)) ?? .distantFuture
        for r in records.values where r.at >= first && r.at < end {
            perDay[calendar.startOfDay(for: r.at), default: 0] += r.tokens
        }
        return perDay.values.max() ?? 0
    }

    /// Drops records from days earlier than the day `n` days before the day containing `d`.
    public mutating func dropRecords(olderThanDays n: Int, from d: Date, calendar: Calendar) {
        let cutoff = calendar.date(byAdding: .day, value: -n, to: calendar.startOfDay(for: d)) ?? .distantPast
        records = records.filter { $0.value.at >= cutoff }
    }
}

public func formatTokens(_ n: Int) -> String {
    if n < 1000 { return "\(n)" }
    if n < 1_000_000 { return "\(n / 1000)K" }
    let tenths = n / 100_000
    return "\(tenths / 10).\(tenths % 10)M"
}

public func ringFraction(today: Int, max: Int) -> Double {
    guard max > 0 else { return 0 }
    return Swift.min(1, Double(today) / Double(max))
}
