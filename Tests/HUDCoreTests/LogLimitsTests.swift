import Testing
import Foundation
@testable import HUDCore

@Suite struct LogLimitsTests {
    @Test func aSmallLogIsLeftAlone() {
        #expect(LogLimits.trimmed(Data("a\nb\n".utf8), maxBytes: 10, keepBytes: 5) == nil)
        #expect(LogLimits.trimmed(Data(repeating: 0x41, count: 10), maxBytes: 10, keepBytes: 5) == nil)
    }
    @Test func aLargeLogKeepsItsLastWholeLines() {
        let log = Data("aaaa\nbbbb\ncccc\ndddd\n".utf8) // 20 bytes, lines start at 0, 5, 10, 15
        #expect(LogLimits.trimmed(log, maxBytes: 12, keepBytes: 12) == Data("cccc\ndddd\n".utf8)) // cut inside "bbbb"
        #expect(LogLimits.trimmed(log, maxBytes: 12, keepBytes: 10) == Data("cccc\ndddd\n".utf8)) // cut at a line start
        #expect(LogLimits.trimmed(log, maxBytes: 12, keepBytes: 3) == Data())                     // no whole line fits
    }
    @Test func theRealLimitsKeepAtMostOneMegabyte() throws {
        let log = Data((0..<60_000).map { "2026-12-06T09:00:00Z hook PostToolUse session=\($0)\n" }.joined().utf8)
        #expect(log.count > LogLimits.maxBytes)
        let kept = try #require(LogLimits.trimmed(log))
        #expect(kept.count <= 1024 * 1024 && kept.count > 1024 * 1024 - 100)
        #expect(log.suffix(kept.count) == kept)
        #expect(log[log.count - kept.count - 1] == 0x0A) // the line before the kept part is whole, so it starts a line
    }

    @Test func aChangingLineIsWrittenAtMostOncePerInterval() {
        var gate = ThrottledLine(interval: 60)
        let cal = Calendar(identifier: .gregorian)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let answers = [
            gate.shouldWrite("tokens today=1 max=1", at: t0, calendar: cal),
            gate.shouldWrite("tokens today=1 max=1", at: t0 + 100, calendar: cal), // unchanged
            gate.shouldWrite("tokens today=2 max=2", at: t0 + 110, calendar: cal),
            gate.shouldWrite("tokens today=3 max=3", at: t0 + 150, calendar: cal), // inside the minute
            gate.shouldWrite("tokens today=3 max=3", at: t0 + 170, calendar: cal), // a minute on: the value not yet written
            gate.shouldWrite("tokens today=3 max=3", at: t0 + 400, calendar: cal),
        ]
        #expect(answers == [true, false, true, false, true, false])
    }
    @Test func aNewDayIsWrittenAtOnce() {
        var gate = ThrottledLine(interval: 60)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let beforeMidnight = ISO8601DateFormatter().date(from: "2026-12-06T14:59:50Z")! // 23:59:50 in Seoul
        let answers = [
            gate.shouldWrite("tokens today=500 max=500", at: beforeMidnight, calendar: cal),
            gate.shouldWrite("tokens today=0 max=500", at: beforeMidnight + 20, calendar: cal),
        ]
        #expect(answers == [true, true])
    }
}
