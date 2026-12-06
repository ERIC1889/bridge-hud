import Foundation

/// Spaces automatic page reloads (after the web process died) so a page that keeps dying cannot loop:
/// at most one reload per `interval` seconds.
public struct ReloadThrottle: Equatable, Sendable {
    public let interval: TimeInterval
    private var last: TimeInterval?

    public init(interval: TimeInterval) { self.interval = interval }

    /// Seconds to wait from `now` before the next automatic reload (0: reload at once).
    public func delay(at now: TimeInterval) -> TimeInterval {
        guard let last else { return 0 }
        return max(0, last + interval - now)
    }

    /// Records an automatic reload made at `now`.
    public mutating func reloaded(at now: TimeInterval) { last = now }
}
