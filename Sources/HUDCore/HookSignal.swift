import Foundation

/// The small, content-free signal a Claude Code hook sends to the app.
public struct HookSignal: Codable, Equatable, Sendable {
    public var v: Int
    public var sessionID: String
    public var event: String
    public var detail: String?
    public var interrupted: Bool
    public var isSubagent: Bool
    public var cwd: String?
    public var hostBundleID: String?
    public var claudePID: Int32?
    public var at: Double

    public init(v: Int = 1, sessionID: String, event: String, detail: String? = nil,
                interrupted: Bool = false, isSubagent: Bool = false, cwd: String? = nil,
                hostBundleID: String? = nil, claudePID: Int32? = nil, at: Double) {
        self.v = v; self.sessionID = sessionID; self.event = event; self.detail = detail
        self.interrupted = interrupted; self.isSubagent = isSubagent; self.cwd = cwd
        self.hostBundleID = hostBundleID; self.claudePID = claudePID; self.at = at
    }
}

public enum HookPayload {
    /// A datagram must stay well under the 2048-byte local datagram limit.
    public static let maxEncodedBytes = 1800
    static let maxCwdCharacters = 512
    static let maxFieldCharacters = 128

    /// Reads only the fields named below from a hook's stdin JSON; everything else is dropped.
    public static func extract(stdin: Data, env: [String: String], claudePID: Int32?, now: Date) -> HookSignal? {
        guard let object = (try? JSONSerialization.jsonObject(with: stdin)) as? [String: Any],
              let session = object["session_id"] as? String, !session.isEmpty,
              let event = object["hook_event_name"] as? String, !event.isEmpty
        else { return nil }

        func text(_ key: String) -> String? { object[key] as? String }
        let detailKey: String?
        switch event {
        case "Notification": detailKey = "notification_type"
        case "PreToolUse": detailKey = "tool_name"
        case "SessionEnd": detailKey = "reason"
        case "StopFailure": detailKey = "error"
        case "SessionStart": detailKey = "source"
        default: detailKey = nil
        }

        var signal = HookSignal(
            sessionID: clip(session, maxFieldCharacters),
            event: clip(event, maxFieldCharacters),
            detail: detailKey.flatMap { text($0) }.map { clip($0, maxFieldCharacters) },
            interrupted: (object["is_interrupt"] as? Bool) ?? false,
            isSubagent: object["agent_id"] != nil,
            cwd: text("cwd").map { clip($0, maxCwdCharacters) },
            hostBundleID: env["__CFBundleIdentifier"].map { clip($0, maxFieldCharacters) },
            claudePID: claudePID,
            at: now.timeIntervalSince1970)
        // Multi-byte characters or escaping could still overflow; the path is the first thing to give up.
        if let size = try? JSONEncoder().encode(signal).count, size > maxEncodedBytes { signal.cwd = nil }
        return signal
    }

    private static func clip(_ s: String, _ limit: Int) -> String { String(s.prefix(limit)) }
}
