import Testing
import Foundation
@testable import HUDCore

@Suite struct TokensTests {
    func line(id: String = "msg_1", req: String = "req_1", ts: String = "2026-12-02T14:45:28.715Z", model: String = "claude-fable-5-2") -> Data {
        Data(#"{"type":"assistant","timestamp":"\#(ts)","requestId":"\#(req)","message":{"id":"\#(id)","model":"\#(model)","usage":{"input_tokens":2,"output_tokens":375,"cache_creation_input_tokens":27565,"cache_read_input_tokens":27500}}}"#.utf8)
    }
    var seoul: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Seoul")!; return c }
    func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    @Test func parsesUsageWithoutCacheReads() {
        let r = TokenLine.parse(line())!
        #expect(r.key == "msg_1:req_1"); #expect(r.tokens == 27942)
        #expect(abs(r.at.timeIntervalSince1970 - 1796222728.715) < 0.001)
    }
    @Test func garbageLinesAreSkipped() {
        #expect(TokenLine.parse(Data("{broken".utf8)) == nil)
        #expect(TokenLine.parse(Data(#"{"type":"user","message":{"usage":{"input_tokens":5}}}"#.utf8)) == nil)
        #expect(TokenLine.parse(Data(#"{"type":"assistant","timestamp":"2026-12-02T14:45:28.715Z","message":{"id":"m"}}"#.utf8)) == nil)
        #expect(TokenLine.parse(line(model: "<synthetic>")) == nil)
    }
    @Test func repeatedLinesCountOnce() {
        var l = TokenLedger()
        for _ in 0..<3 { l.add(TokenLine.parse(line())!) }
        l.add(TokenLine.parse(line(id: "msg_2"))!)
        #expect(l.total(onDayContaining: date("2026-12-02T14:50:00Z"), calendar: seoul) == 55884)
    }
    @Test func daysSplitAtLocalMidnight() {
        var l = TokenLedger()
        l.add(TokenLine.parse(line(id: "a", ts: "2026-12-02T14:59:59.000Z"))!)   // 서울 12월 2일 23:59:59
        l.add(TokenLine.parse(line(id: "b", ts: "2026-12-02T15:00:00.000Z"))!)   // 서울 12월 3일 00:00:00
        l.add(TokenLine.parse(line(id: "c", ts: "2026-12-02T16:00:00.000Z"))!)
        #expect(l.total(onDayContaining: date("2026-12-02T10:00:00Z"), calendar: seoul) == 27942)
        #expect(l.total(onDayContaining: date("2026-12-02T20:00:00Z"), calendar: seoul) == 55884)
        #expect(l.maxDailyTotal(days: 7, endingAt: date("2026-12-02T20:00:00Z"), calendar: seoul) == 55884)
        l.dropRecords(olderThanDays: 1, from: date("2026-12-04T20:00:00Z"), calendar: seoul)
        #expect(l.maxDailyTotal(days: 7, endingAt: date("2026-12-04T20:00:00Z"), calendar: seoul) == 0)
    }
    @Test func labelsAndRing() {
        #expect(formatTokens(950) == "950"); #expect(formatTokens(1000) == "1K"); #expect(formatTokens(412_300) == "412K")
        #expect(formatTokens(999_999) == "999K"); #expect(formatTokens(1_250_000) == "1.2M")
        #expect(ringFraction(today: 400_000, max: 800_000) == 0.5)
        #expect(ringFraction(today: 5, max: 0) == 0); #expect(ringFraction(today: 9, max: 3) == 1)
    }
}
