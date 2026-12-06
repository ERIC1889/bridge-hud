import Foundation

/// Keeps the log file small: it is cut down at launch, and the token total is written at most once a minute.
public enum LogLimits {
    public static let maxBytes = 2 * 1024 * 1024
    public static let keepBytes = 1024 * 1024

    /// The log to keep at launch: nil while `log` is at most `maxBytes`; otherwise its last `keepBytes` at most,
    /// starting at the beginning of a line (nothing when no whole line fits).
    public static func trimmed(_ log: Data, maxBytes: Int = maxBytes, keepBytes: Int = keepBytes) -> Data? {
        guard log.count > maxBytes else { return nil }
        var from = max(log.startIndex, log.endIndex - keepBytes)
        if from > log.startIndex, log[from - 1] != 0x0A { // the cut falls inside a line: start at the next one
            guard let newline = log[from...].firstIndex(of: 0x0A) else { return Data() }
            from = newline + 1
        }
        return Data(log[from...])
    }
}

/// Decides when a line about a changing value is written: when it differs from the last one written, and
/// at least `interval` seconds after it, or at once when the day has changed since.
public struct ThrottledLine: Sendable {
    public let interval: TimeInterval
    private var lastLine: String?
    private var lastAt: Date?

    public init(interval: TimeInterval) { self.interval = interval }

    public mutating func shouldWrite(_ line: String, at now: Date, calendar: Calendar) -> Bool {
        guard line != lastLine else { return false }
        if let lastAt, now.timeIntervalSince(lastAt) < interval, calendar.isDate(now, inSameDayAs: lastAt) { return false }
        lastLine = line
        lastAt = now
        return true
    }
}
