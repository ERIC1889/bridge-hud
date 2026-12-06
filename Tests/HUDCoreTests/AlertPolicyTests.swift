import Testing
@testable import HUDCore

@Suite struct AlertPolicyTests {
    func req(_ kind: Phase, took: Int?, host: String? = "com.googlecode.iterm2") -> AlertRequest {
        AlertRequest(kind: kind, sessionID: "s1", project: "demo", tookSeconds: took, hostBundleID: host)
    }
    @Test func finishedNeedsMoreThanThirtySecondsAndNotWatching() {
        #expect(AlertPolicy.decide(req(.finished, took: 31), frontmostBundleID: "com.apple.Safari", screenLocked: false) == nil)
        #expect(AlertPolicy.decide(req(.finished, took: 30), frontmostBundleID: "com.apple.Safari", screenLocked: false) == .short)
        #expect(AlertPolicy.decide(req(.finished, took: nil), frontmostBundleID: "com.apple.Safari", screenLocked: false) == .short)
        #expect(AlertPolicy.decide(req(.finished, took: 90), frontmostBundleID: "com.googlecode.iterm2", screenLocked: false) == .watching)
        #expect(AlertPolicy.decide(req(.stalled, took: 90), frontmostBundleID: "com.apple.Safari", screenLocked: false) == nil)
    }
    @Test func attentionIgnoresDuration() {
        #expect(AlertPolicy.decide(req(.attention, took: nil), frontmostBundleID: "com.apple.Safari", screenLocked: false) == nil)
        #expect(AlertPolicy.decide(req(.attention, took: nil), frontmostBundleID: "com.googlecode.iterm2", screenLocked: false) == .watching)
    }
    @Test func unknownHostFallsBackToTerminalOrEditorInFront() {
        #expect(AlertPolicy.decide(req(.finished, took: 90, host: nil), frontmostBundleID: "com.todesktop.230313mzl4w4u92", screenLocked: false) == .watching)
        #expect(AlertPolicy.decide(req(.finished, took: 90, host: nil), frontmostBundleID: "com.apple.Safari", screenLocked: false) == nil)
        #expect(AlertPolicy.decide(req(.finished, took: 90, host: nil), frontmostBundleID: nil, screenLocked: false) == nil)
    }
    @Test func lockedScreenNeverAlerts() {
        #expect(AlertPolicy.decide(req(.attention, took: nil), frontmostBundleID: "com.apple.Safari", screenLocked: true) == .locked)
    }
    @Test func queueShowsOneAtATimeInOrder() {
        var q = AlertQueue(); let a = req(.finished, took: 40), b = req(.attention, took: nil)
        #expect(q.push(a) == a); #expect(q.push(b) == nil); #expect(q.current == a)
        #expect(q.dismissCurrent() == b); #expect(q.dismissCurrent() == nil); #expect(q.current == nil)
    }
}
