import Foundation

public enum Phase: String, Codable, Sendable { case idle, working, attention, finished, stalled }

public struct AlertRequest: Equatable, Sendable {
    public var kind: Phase            // attention, finished or stalled
    public var sessionID: String
    public var project: String?
    public var tookSeconds: Int?
    public var hostBundleID: String?

    public init(kind: Phase, sessionID: String, project: String? = nil, tookSeconds: Int? = nil, hostBundleID: String? = nil) {
        self.kind = kind; self.sessionID = sessionID; self.project = project
        self.tookSeconds = tookSeconds; self.hostBundleID = hostBundleID
    }
}

public enum CoreEffect: Equatable, Sendable { case alert(AlertRequest) }

public struct CoreDisplay: Equatable, Sendable {
    public var phase: Phase
    public var workingCount: Int
    public var since: Date?
    public var project: String?

    public init(phase: Phase, workingCount: Int, since: Date? = nil, project: String? = nil) {
        self.phase = phase; self.workingCount = workingCount; self.since = since; self.project = project
    }
}

/// The last path component of a working directory, or nil when there is none.
public func projectName(cwd: String?) -> String? {
    guard let cwd, let last = cwd.split(separator: "/").last else { return nil }
    return String(last)
}

public struct CoreState: Equatable, Sendable {
    struct Session: Equatable, Sendable {
        var phase: Phase
        var since: Double?
        var project: String?
        var hostBundleID: String?
        var claudePID: Int32?
        var lastSeen: Double
    }

    static let attentionNotifications: Set<String> = ["permission_prompt", "elicitation_dialog", "agent_needs_input"]
    static let silentSessionLifetime: TimeInterval = 6 * 3600

    var sessions: [String: Session] = [:]

    public init() {}

    public mutating func apply(_ s: HookSignal) -> [CoreEffect] {
        if s.event == "SessionEnd" { sessions[s.sessionID] = nil; return [] }
        guard Self.isKnown(s) else { return [] }
        if s.isSubagent && sessions[s.sessionID] == nil { return [] }

        var session = sessions[s.sessionID] ?? Session(phase: .idle, since: nil, project: nil, hostBundleID: nil,
                                                      claudePID: nil, lastSeen: s.at)
        let before = sessions[s.sessionID]?.phase
        session.lastSeen = s.at
        session.project = projectName(cwd: s.cwd) ?? session.project
        session.hostBundleID = s.hostBundleID ?? session.hostBundleID
        session.claudePID = s.claudePID ?? session.claudePID

        var kind: Phase?
        switch s.event {
        case "SessionStart":
            break
        case "UserPromptSubmit":
            if before != .working && before != .attention { session.since = s.at }
            session.phase = .working
        case "PostToolUse", "PostToolUseFailure":
            if s.event == "PostToolUseFailure" && s.interrupted {
                session.phase = .idle; session.since = nil
            } else {
                if before != .working && before != .attention { session.since = s.at }
                session.phase = .working
            }
        case "PermissionRequest", "Notification", "PreToolUse":
            if s.event == "Notification" && s.detail == "idle_prompt" {
                if session.phase == .working { session.phase = .idle; session.since = nil }
            } else {
                session.phase = .attention
                if before != .attention { kind = .attention }
            }
        case "Stop": session.phase = .finished; kind = .finished
        case "StopFailure": session.phase = .stalled; kind = .stalled
        default: break
        }

        var effects: [CoreEffect] = []
        if let kind {
            let took = session.since.flatMap { Self.seconds(from: $0, to: s.at) }
            effects = [.alert(AlertRequest(kind: kind, sessionID: s.sessionID, project: session.project,
                                           tookSeconds: took, hostBundleID: session.hostBundleID))]
        }
        if session.phase == .finished || session.phase == .stalled { session.since = nil }
        sessions[s.sessionID] = session
        return effects
    }

    /// Whole seconds from `start` to `end`: 0 when `end` comes first, nil when the times make no sense (not finite,
    /// or more than Int32.max seconds apart). The times come from outside the app, so this must never trap.
    static func seconds(from start: Double, to end: Double) -> Int? {
        let d = end - start
        guard d.isFinite, d <= Double(Int32.max) else { return nil }
        return Int(max(0, d))
    }

    /// Whether the transition table mentions this signal at all.
    private static func isKnown(_ s: HookSignal) -> Bool {
        switch s.event {
        case "SessionStart", "UserPromptSubmit", "PostToolUse", "PostToolUseFailure", "PermissionRequest",
             "Stop", "StopFailure", "SessionEnd":
            return true
        case "Notification":
            guard let d = s.detail else { return false }
            return d == "idle_prompt" || attentionNotifications.contains(d)
        case "PreToolUse":
            return s.detail == "AskUserQuestion"
        default:
            return false
        }
    }

    public mutating func acknowledge() {
        for (id, var session) in sessions where session.phase == .finished || session.phase == .stalled {
            session.phase = .idle
            sessions[id] = session
        }
    }

    public mutating func prune(now: Date, isAlive: (Int32) -> Bool) {
        let t = now.timeIntervalSince1970
        sessions = sessions.filter { _, session in
            if let pid = session.claudePID { return isAlive(pid) }
            return t - session.lastSeen <= Self.silentSessionLifetime
        }
    }

    public func display() -> CoreDisplay {
        let working = sessions.values.filter { $0.phase == .working }
        let order: [Phase] = [.attention, .stalled, .finished, .working, .idle]
        guard let phase = order.first(where: { p in sessions.values.contains { $0.phase == p } }) else {
            return CoreDisplay(phase: .idle, workingCount: 0, since: nil, project: nil)
        }
        let pool = sessions.values.filter { $0.phase == phase }
        let chosen: Session
        if phase == .working {
            chosen = pool.min { ($0.since ?? $0.lastSeen) < ($1.since ?? $1.lastSeen) }!
        } else {
            chosen = pool.max { $0.lastSeen < $1.lastSeen }!
        }
        return CoreDisplay(phase: phase, workingCount: working.count,
                           since: phase == .working ? chosen.since.map { Date(timeIntervalSince1970: $0) } : nil,
                           project: chosen.project)
    }
}
