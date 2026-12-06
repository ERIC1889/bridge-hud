import Foundation

/// What the current web page was last sent under each patch key, so an unchanged value is not sent again.
/// A new or reloaded page starts empty: `reset()` on its "ready".
public struct SentValues: Equatable, Sendable {
    private var last: [String: String] = [:]

    public init() {}

    /// True, and remembered, when `json` differs from what was last sent under `key`.
    public mutating func shouldSend(_ key: String, json: String) -> Bool {
        guard last[key] != json else { return false }
        last[key] = json
        return true
    }

    public mutating func reset() { last = [:] }
}
