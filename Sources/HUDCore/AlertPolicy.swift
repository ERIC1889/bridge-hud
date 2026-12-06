import Foundation

public enum AlertSkip: String, Sendable { case watching, short, locked }

public enum AlertPolicy {
    public static let minSeconds = 30
    public static let knownHosts: Set<String> = ["com.googlecode.iterm2", "com.apple.Terminal",
        "com.todesktop.230313mzl4w4u92", "com.microsoft.VSCode", "com.anthropic.claudefordesktop"]

    /// nil means: show the alert.
    public static func decide(_ r: AlertRequest, frontmostBundleID: String?, screenLocked: Bool) -> AlertSkip? {
        if screenLocked { return .locked }
        if let front = frontmostBundleID {
            let watching = r.hostBundleID.map { $0 == front } ?? knownHosts.contains(front)
            if watching { return .watching }
        }
        if r.kind == .attention { return nil }
        guard let took = r.tookSeconds, took > minSeconds else { return .short }
        return nil
    }
}

/// Alerts wait in line and are shown one at a time.
public struct AlertQueue: Sendable {
    private var items: [AlertRequest] = []

    public init() {}

    public var current: AlertRequest? { items.first }

    /// Returns the alert to show right now, if this one can be shown at once.
    public mutating func push(_ r: AlertRequest) -> AlertRequest? {
        items.append(r)
        return items.count == 1 ? r : nil
    }

    /// Drops the shown alert and returns the next one to show.
    public mutating func dismissCurrent() -> AlertRequest? {
        guard !items.isEmpty else { return nil }
        items.removeFirst()
        return items.first
    }
}
