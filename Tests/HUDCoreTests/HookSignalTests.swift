import Testing
import Foundation
@testable import HUDCore

@Suite struct HookSignalTests {
    let env = ["__CFBundleIdentifier": "com.googlecode.iterm2"]
    let now = Date(timeIntervalSince1970: 1000)
    func extract(_ json: String) -> HookSignal? {
        HookPayload.extract(stdin: Data(json.utf8), env: env, claudePID: 77, now: now)
    }
    @Test func commonFields() {
        let s = extract(#"{"session_id":"abc","hook_event_name":"UserPromptSubmit","cwd":"/Users/x/example","prompt":"secret"}"#)!
        #expect(s.v == 1); #expect(s.sessionID == "abc"); #expect(s.event == "UserPromptSubmit")
        #expect(s.cwd == "/Users/x/example"); #expect(s.hostBundleID == "com.googlecode.iterm2")
        #expect(s.claudePID == 77); #expect(s.at == 1000); #expect(!s.isSubagent); #expect(!s.interrupted)
    }
    @Test func detailPerEvent() {
        #expect(extract(#"{"session_id":"a","hook_event_name":"Notification","notification_type":"permission_prompt"}"#)?.detail == "permission_prompt")
        #expect(extract(#"{"session_id":"a","hook_event_name":"PreToolUse","tool_name":"AskUserQuestion"}"#)?.detail == "AskUserQuestion")
        #expect(extract(#"{"session_id":"a","hook_event_name":"StopFailure","error":"rate_limit"}"#)?.detail == "rate_limit")
        #expect(extract(#"{"session_id":"a","hook_event_name":"SessionEnd","reason":"logout"}"#)?.detail == "logout")
    }
    @Test func flags() {
        #expect(extract(#"{"session_id":"a","hook_event_name":"PostToolUseFailure","is_interrupt":true}"#)?.interrupted == true)
        #expect(extract(#"{"session_id":"a","hook_event_name":"PostToolUse","agent_id":"ag1"}"#)?.isSubagent == true)
    }
    @Test func unusableInputGivesNil() {
        #expect(extract("not json") == nil)
        #expect(extract(#"{"hook_event_name":"Stop"}"#) == nil)
        #expect(extract(#"{"session_id":"a"}"#) == nil)
    }
    @Test func largePayloadStaysSmallAndDropsContent() throws {
        let big = String(repeating: "x", count: 3_000_000), longDir = "/" + String(repeating: "d", count: 4000)
        let s = extract(#"{"session_id":"a","hook_event_name":"PostToolUse","cwd":"\#(longDir)","tool_response":"\#(big)","tool_input":{"content":"PRIVATE"}}"#)!
        let encoded = try JSONEncoder().encode(s)
        #expect(encoded.count <= HookPayload.maxEncodedBytes)
        #expect(!String(decoding: encoded, as: UTF8.self).contains("PRIVATE"))
    }
}
