import Testing
@testable import HUDCore

@Suite struct SentValuesTests {
    @Test func anUnchangedValueIsNotSentAgain() {
        var s = SentValues()
        let answers = [
            s.shouldSend("core", json: #"{"phase":"idle"}"#),
            s.shouldSend("core", json: #"{"phase":"idle"}"#),
            s.shouldSend("core", json: #"{"phase":"working"}"#),
            s.shouldSend("env", json: #"{"phase":"working"}"#), // each key on its own
            s.shouldSend("core", json: #"{"phase":"working"}"#),
        ]
        #expect(answers == [true, false, true, true, false])
    }
    @Test func aNewPageGetsEverythingOnceMore() {
        var s = SentValues()
        _ = s.shouldSend("core", json: "1")
        s.reset()
        let answers = [s.shouldSend("core", json: "1"), s.shouldSend("core", json: "1")]
        #expect(answers == [true, false])
    }
}
