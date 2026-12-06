import Testing
import Foundation
@testable import HUDCore

@Suite struct CoreStateTests {
    func sig(_ event: String, _ id: String = "s1", detail: String? = nil, at: Double = 1000, cwd: String? = "/Users/x/demo",
             interrupted: Bool = false, sub: Bool = false, pid: Int32? = 77) -> HookSignal {
        HookSignal(v: 1, sessionID: id, event: event, detail: detail, interrupted: interrupted, isSubagent: sub,
                   cwd: cwd, hostBundleID: "com.googlecode.iterm2", claudePID: pid, at: at)
    }
    @Test func promptThenStopFinishesAndAsksForAnAlert() {
        var st = CoreState()
        #expect(st.apply(sig("UserPromptSubmit", at: 1000)).isEmpty)
        #expect(st.display() == CoreDisplay(phase: .working, workingCount: 1, since: Date(timeIntervalSince1970: 1000), project: "demo"))
        #expect(st.apply(sig("Stop", at: 1045)) == [.alert(AlertRequest(kind: .finished, sessionID: "s1", project: "demo",
                                                                    tookSeconds: 45, hostBundleID: "com.googlecode.iterm2"))])
        #expect(st.display().phase == .finished); #expect(st.display().since == nil)
    }
    @Test func attentionAlertsOnceAndToolResultClearsIt() {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit"))
        #expect(st.apply(sig("PermissionRequest", at: 1005)).count == 1)
        #expect(st.apply(sig("Notification", detail: "permission_prompt", at: 1011)).isEmpty)
        #expect(st.display().phase == .attention)
        _ = st.apply(sig("PostToolUse", at: 1020))
        #expect(st.display() == CoreDisplay(phase: .working, workingCount: 1, since: Date(timeIntervalSince1970: 1000), project: "demo"))
    }
    @Test func askingAQuestionCountsAsAttention() {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit"))
        _ = st.apply(sig("PreToolUse", detail: "AskUserQuestion")); #expect(st.display().phase == .attention)
        _ = st.apply(sig("PreToolUse", "s2", detail: "Bash")); #expect(st.display().workingCount == 0)
    }
    @Test func interruptAndIdlePromptReturnToIdle() {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit"))
        #expect(st.apply(sig("PostToolUseFailure", interrupted: true)).isEmpty); #expect(st.display().phase == .idle)
        _ = st.apply(sig("UserPromptSubmit", at: 2000))
        #expect(st.apply(sig("Notification", detail: "idle_prompt", at: 2070)).isEmpty); #expect(st.display().phase == .idle)
    }
    @Test func stopFailureStalls() {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit", at: 1000))
        let fx = st.apply(sig("StopFailure", detail: "rate_limit", at: 1100))
        #expect(fx == [.alert(AlertRequest(kind: .stalled, sessionID: "s1", project: "demo", tookSeconds: 100, hostBundleID: "com.googlecode.iterm2"))])
        #expect(st.display().phase == .stalled)
    }
    @Test func acknowledgeAndNewPromptLeaveFinished() {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit")); _ = st.apply(sig("Stop", at: 1040))
        st.acknowledge(); #expect(st.display().phase == .idle)
        _ = st.apply(sig("Stop", at: 1050)); _ = st.apply(sig("UserPromptSubmit", at: 1060)); #expect(st.display().phase == .working)
    }
    @Test func severalSessionsShowTheMostUrgentAndCountTheWorking() {
        var st = CoreState()
        _ = st.apply(sig("UserPromptSubmit", "s1", at: 1000, cwd: "/a/alpha")); _ = st.apply(sig("UserPromptSubmit", "s2", at: 1200, cwd: "/a/beta"))
        #expect(st.display() == CoreDisplay(phase: .working, workingCount: 2, since: Date(timeIntervalSince1970: 1000), project: "alpha"))
        _ = st.apply(sig("Stop", "s2", at: 1300, cwd: "/a/beta"))
        #expect(st.display() == CoreDisplay(phase: .finished, workingCount: 1, since: nil, project: "beta"))
        _ = st.apply(sig("PermissionRequest", "s1", at: 1310, cwd: "/a/alpha"))
        #expect(st.display() == CoreDisplay(phase: .attention, workingCount: 0, since: nil, project: "alpha"))
    }
    @Test func subagentSignalsNeverCreateSessions() {
        var st = CoreState(); _ = st.apply(sig("PostToolUse", "ghost", sub: true))
        #expect(st.display() == CoreDisplay(phase: .idle, workingCount: 0, since: nil, project: nil))
    }
    @Test func sessionEndRemovesAndStopWithoutStartHasNoDuration() {
        var st = CoreState()
        #expect(st.apply(sig("Stop", at: 500)) == [.alert(AlertRequest(kind: .finished, sessionID: "s1", project: "demo",
                                                                   tookSeconds: nil, hostBundleID: "com.googlecode.iterm2"))])
        _ = st.apply(sig("SessionEnd", detail: "logout")); #expect(st.display().phase == .idle)
    }
    /// tookSeconds of the alert a Stop raises; the outer nil means no alert at all.
    func took(promptAt start: Double, stopAt end: Double) -> Int?? {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit", at: start))
        guard case .alert(let r)? = st.apply(sig("Stop", at: end)).first else { return nil }
        return .some(r.tookSeconds)
    }
    @Test func brokenSignalTimesNeverTrap() {
        #expect(took(promptAt: 1000, stopAt: .infinity) == .some(nil))
        #expect(took(promptAt: 1000, stopAt: .nan) == .some(nil))
        #expect(took(promptAt: 1000, stopAt: 1e300) == .some(nil))
        #expect(took(promptAt: 1000, stopAt: 400) == .some(0))       // earlier than the start
        #expect(took(promptAt: .nan, stopAt: 1000) == .some(nil))
        #expect(took(promptAt: 1e300, stopAt: 1000) == .some(0))
        #expect(took(promptAt: -1e300, stopAt: 1000) == .some(nil))
        #expect(took(promptAt: 1000, stopAt: 1000 + Double(Int32.max)) == .some(Int(Int32.max)))
        #expect(took(promptAt: 1000, stopAt: 1001 + Double(Int32.max)) == .some(nil))
    }
    @Test func pruneRemovesSessionsWhoseProcessDied() {
        var st = CoreState(); _ = st.apply(sig("UserPromptSubmit", "dead", pid: 10)); _ = st.apply(sig("UserPromptSubmit", "alive", pid: 11))
        _ = st.apply(sig("UserPromptSubmit", "nopid", at: 1000, pid: nil))
        st.prune(now: Date(timeIntervalSince1970: 1060)) { $0 == 11 }; #expect(st.display().workingCount == 2)
        st.prune(now: Date(timeIntervalSince1970: 1000 + 6 * 3600 + 1)) { $0 == 11 }; #expect(st.display().workingCount == 1)
    }
}
