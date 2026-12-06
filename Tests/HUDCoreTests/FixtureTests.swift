import Testing
import Foundation
@testable import HUDCore

private func utc(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}
private func vevent(_ lines: String...) -> String { (["BEGIN:VEVENT"] + lines + ["END:VEVENT"]).joined(separator: "\r\n") }
private func feed(_ events: String...) -> String {
    (["BEGIN:VCALENDAR", "VERSION:2.0"] + events + ["END:VCALENDAR"]).joined(separator: "\r\n") + "\r\n"
}

@Suite struct ICSTests {
    @Test func readsSummaryStartAndStatusOfEachEvent() {
        let text = feed(
            vevent("UID:1", "SUMMARY:Manchester City - Chelsea", "DTSTART:20261212T173000Z", "DTEND:20261212T191500Z", "STATUS:CONFIRMED"),
            vevent("SUMMARY:Chelsea - Aston Villa", "DTSTART:20261221T200000Z", "STATUS:cancelled"))
        #expect(ICS.events(from: text) == [
            ICSEvent(summary: "Manchester City - Chelsea", start: utc(2026, 12, 12, 17, 30), status: "CONFIRMED"),
            ICSEvent(summary: "Chelsea - Aston Villa", start: utc(2026, 12, 21, 20, 0), status: "CANCELLED")])
    }
    @Test func foldedLinesEscapesAndBareLineFeeds() {
        let text = "BEGIN:VEVENT\nSUMMARY:Brighton & Hove\r\n  Albion FC - Chel\n\tsea\\, London\\nSW6\nDTSTART:20261212T173000Z\nEND:VEVENT\n"
        #expect(ICS.events(from: text).map(\.summary) == ["Brighton & Hove Albion FC - Chelsea, London SW6"])
    }
    @Test func timeZonesAndDatesWithoutATime() {
        #expect(ICS.date("20261212T173000", params: "DTSTART;TZID=Europe/London") == utc(2026, 12, 12, 17, 30))
        #expect(ICS.date("20260712T173000", params: "DTSTART;TZID=\"Europe/London\"") == utc(2026, 7, 12, 16, 30))
        #expect(ICS.date("20261212T173000", params: "DTSTART;TZID=Nowhere/Land") == utc(2026, 12, 12, 17, 30))
        #expect(ICS.date("20261212T173000", params: "DTSTART") == utc(2026, 12, 12, 17, 30))
        #expect(ICS.date("20261212", params: "DTSTART;VALUE=DATE") == nil)
        #expect(ICS.date("20261312T173000Z", params: "DTSTART") == nil)
        #expect(ICS.date("2026121xT173000Z", params: "DTSTART") == nil)
        #expect(ICS.date("", params: "DTSTART") == nil)
    }
    @Test func brokenTextGivesWhatCanBeRead() {
        #expect(ICS.events(from: "") == [])
        #expect(ICS.events(from: "<html>not a calendar</html>") == [])
        let text = feed(vevent("SUMMARY:No start"), vevent("DTSTART:20261212T173000Z"), "SUMMARY:outside", "DTSTART:20261212T173000Z",
                        vevent("SUMMARY:Good - One", "DTSTART;VALUE=DATE:20261212"), vevent("SUMMARY:A - B", "DTSTART:20261213T120000Z"))
            + "BEGIN:VEVENT\r\nSUMMARY:Never - Closed\r\nDTSTART:20261214T120000Z\r\n"
        #expect(ICS.events(from: text).map(\.summary) == ["A - B"])
    }
    @Test func anAlarmInsideAnEventAndOddMarkerLines() {
        let text = "begin:vevent \r\nSUMMARY:Chelsea - Arsenal\r\nBEGIN:VALARM\r\nSUMMARY:Reminder\r\nDTSTART:20200101T000000Z\r\nEND:VALARM\r\n"
            + "DTSTART:20261213T120000Z\r\nEnd:VEvent\r\n"
        #expect(ICS.events(from: text) == [ICSEvent(summary: "Chelsea - Arsenal", start: utc(2026, 12, 13, 12, 0), status: "")])
    }
    @Test func aVeryLongSummaryIsCut() {
        let text = feed(vevent("SUMMARY:" + String(repeating: "x", count: 5000), "DTSTART:20261213T120000Z"))
        #expect(ICS.events(from: text).first?.summary.count == 200)
        let marks = feed(vevent("SUMMARY:A" + String(repeating: "\u{301}", count: 5000), "DTSTART:20261213T120000Z"))
        #expect(ICS.events(from: marks).first?.summary.unicodeScalars.count == 200)
    }
}

@Suite struct FixtureTests {
    private func e(_ summary: String, _ start: Date, _ status: String = "CONFIRMED") -> ICSEvent { ICSEvent(summary: summary, start: start, status: status) }

    @Test func fixturesAreTheUnplayedHomeAwayEntriesByKickoff() {
        let events = [
            e("Chelsea - Aston Villa", utc(2026, 12, 21, 20, 0)),
            e("Chelsea - Liverpool (3-0)", utc(2026, 12, 5, 12, 30)),
            e("Chelsea - Nottingham Forest [FA] (2-0)", utc(2026, 1, 5, 14, 1)),
            e("⚠️ Postponed: Chelsea - West Ham United", utc(2026, 12, 9, 20, 0)),
            e("Chelsea - Everton", utc(2026, 12, 10, 20, 0), "CANCELLED"),
            e("Real Madrid - Chelsea [CL]", utc(2026, 12, 16, 20, 0)),
            e("Club World Cup draw", utc(2026, 12, 8, 12, 0)),
            e("A - B - C", utc(2026, 12, 8, 13, 0)),
            e(" - Chelsea", utc(2026, 12, 8, 14, 0)),
            e("Manchester City - Chelsea", utc(2026, 12, 12, 17, 30)),
        ]
        #expect(FixtureFeed.fixtures(from: events) == [
            Fixture(home: "Manchester City", away: "Chelsea", kickoff: utc(2026, 12, 12, 17, 30)),
            Fixture(home: "Real Madrid", away: "Chelsea", kickoff: utc(2026, 12, 16, 20, 0)),
            Fixture(home: "Chelsea", away: "Aston Villa", kickoff: utc(2026, 12, 21, 20, 0))])
    }
    @Test func otherWaysFeedsWriteAFixture() {
        let k = utc(2026, 12, 12, 17, 30)
        let events = ["Chelsea v Arsenal", "Chelsea vs Arsenal", "Chelsea VS. Arsenal", "Chelsea – Arsenal", "Chelsea - Arsenal (2nd leg)",
                      "Paris Saint-Germain - Chelsea", "Bayer 04 Leverkusen - Chelsea", "Chelsea - Arsenal (2-1 aet)", "Chelsea - Arsenal (4 - 3 p)",
                      "Chelsea v Arsenal v Spurs"].map { e($0, k) }
        #expect(FixtureFeed.fixtures(from: events).map { "\($0.home)|\($0.away)" } == [
            "Chelsea|Arsenal", "Chelsea|Arsenal", "Chelsea|Arsenal", "Chelsea|Arsenal", "Chelsea|Arsenal",
            "Paris Saint-Germain|Chelsea", "Bayer 04 Leverkusen|Chelsea"])
    }
    @Test func nextIsTheFirstThatHasNotKickedOff() {
        let list = [Fixture(home: "A", away: "B", kickoff: utc(2026, 12, 12, 17, 30)), Fixture(home: "C", away: "D", kickoff: utc(2026, 12, 21, 20, 0))]
        #expect(FixtureFeed.next(list, now: utc(2026, 12, 7, 0, 0))?.home == "A")
        #expect(FixtureFeed.next(list, now: utc(2026, 12, 12, 17, 30))?.home == "C")
        #expect(FixtureFeed.next(list, now: utc(2026, 12, 22, 0, 0)) == nil)
        #expect(FixtureFeed.next([], now: utc(2026, 12, 7, 0, 0)) == nil)
    }
    @Test func codesComeFromTheTableOrTheFirstLetters() {
        #expect(["Chelsea", "Manchester City", "Manchester United", "Brighton & Hove Albion FC", "AFC Bournemouth", "Brentford FC",
                 "Bayern München", "Atlético Madrid", "FC Porto", "Paris Saint-Germain"].map(TeamCode.code)
                == ["CHE", "MCI", "MUN", "BHA", "BOU", "BRE", "BAY", "ATM", "POR", "PSG"])
        #expect(TeamCode.code(for: "Malmö FF") == "MAL")
        #expect(TeamCode.code(for: "FC Kopenhagen") == "KOP")
        #expect(TeamCode.code(for: "Noah") == "NOA")
        #expect(TeamCode.code(for: "서울") == "서울")
        #expect(TeamCode.code(for: "  ") == "?")
        #expect(TeamCode.code(for: "e\u{301}\u{302}\u{303}") == "E") // the marks do not come along
    }
    @Test func whenIsTheKoreanWeekdayAndTime() {
        #expect(FixtureView.when(utc(2026, 12, 12, 17, 30)) == "Sun 02:30 KST")
        #expect(FixtureView.when(utc(2026, 12, 21, 20, 0)) == "Tue 05:00 KST")
        #expect(FixtureView.when(utc(2026, 12, 12, 6, 5)) == "Sat 15:05 KST")
    }
    @Test func payloadForAFixtureAndForNone() {
        let value = FixtureView.payload(next: Fixture(home: "Manchester City", away: "Chelsea", kickoff: utc(2026, 12, 12, 17, 30)), stale: true)
        #expect(value["hidden"] as? Bool == false)
        #expect(value["home"] as? String == "MCI")
        #expect(value["away"] as? String == "CHE")
        #expect(value["when"] as? String == "Sun 02:30 KST")
        #expect(value["kickoff"] as? Int == Int(utc(2026, 12, 12, 17, 30).timeIntervalSince1970))
        #expect(value["stale"] as? Bool == true)
        let none = FixtureView.payload(next: nil, stale: true)
        #expect(none["hidden"] as? Bool == true)
        #expect(none["stale"] as? Bool == false)
    }
    @Test func onlyHttpsAddressesAreTaken() {
        #expect(FixtureFeed.url(from: nil).absoluteString == "https://ics.fixtur.es/v2/chelsea.ics")
        #expect(FixtureFeed.url(from: "  https://example.org/team.ics \n").absoluteString == "https://example.org/team.ics")
        #expect(FixtureFeed.url(from: "webcal://example.org/a.ics").absoluteString == "https://example.org/a.ics")
        for bad in ["", "http://example.org/a.ics", "file:///etc/passwd", "example.org/a.ics", "https://"] {
            #expect(FixtureFeed.url(from: bad).absoluteString == FixtureFeed.defaultURL)
        }
        #expect(FixtureFeed.isIgnored("http://example.org/a.ics"))
        #expect(!FixtureFeed.isIgnored(nil) && !FixtureFeed.isIgnored("  ") && !FixtureFeed.isIgnored("https://example.org/a.ics"))
    }
    @Test func whenToFetch() {
        let now = utc(2026, 12, 7, 12, 0)
        let h: TimeInterval = 3600
        #expect(FixtureFeed.isDue(now: now, lastSuccess: nil, lastAttempt: nil))
        #expect(!FixtureFeed.isDue(now: now, lastSuccess: now - 5 * h, lastAttempt: nil)) // launched with a fresh copy
        #expect(FixtureFeed.isDue(now: now, lastSuccess: now - 6 * h, lastAttempt: nil))
        #expect(!FixtureFeed.isDue(now: now, lastSuccess: now - 23 * h, lastAttempt: now - 23 * h))
        #expect(FixtureFeed.isDue(now: now, lastSuccess: now - 24 * h, lastAttempt: now - 24 * h))
        #expect(!FixtureFeed.isDue(now: now, lastSuccess: nil, lastAttempt: now - 0.5 * h)) // failed half an hour ago
        #expect(FixtureFeed.isDue(now: now, lastSuccess: nil, lastAttempt: now - h))
        #expect(FixtureFeed.isDue(now: now, lastSuccess: now + 2 * h, lastAttempt: nil)) // the clock went back
        // A copy 7 hours old and a fetch that failed an hour ago: tried again now, not when the copy is a day old.
        #expect(!FixtureFeed.isDue(now: now, lastSuccess: now - 7 * h, lastAttempt: now - h))
        #expect(FixtureFeed.isDue(now: now, lastSuccess: now - 7 * h, lastAttempt: now - h, failed: true))
        #expect(!FixtureFeed.isDue(now: now, lastSuccess: now - 7 * h, lastAttempt: now - 0.5 * h, failed: true))
    }
}
