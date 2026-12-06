import Testing
import Foundation
@testable import HUDCore

private let seoul: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return c
}()
private func at(_ d: Int, _ h: Int, _ mi: Int, _ s: Int = 0) -> Date {
    seoul.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: mi, second: s))!
}
private func ev(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
    CalendarEvent(title: title, start: start, end: end, allDay: allDay)
}
private func lines(_ value: [String: Any]) -> [String] {
    (value["events"] as? [[String: Any]] ?? []).map {
        "\($0["time"] as? String ?? "?")|\($0["title"] as? String ?? "?")|\($0["far"] as? Bool == true ? "far" : "")"
    }
}
private func arcs(_ value: [String: Any]) -> [[Int]] {
    (value["arcs"] as? [[String: Int]] ?? []).map { [$0["start"] ?? -1, $0["end"] ?? -1] }
}

/// 2026-12-07 is a Monday; "now" is 13:00 unless a test says otherwise.
@Suite struct ScheduleTests {
    let now = at(7, 13, 0)
    private func today(_ events: [CalendarEvent], at time: Date? = nil) -> [String: Any] {
        ScheduleView.today(access: .granted, events: events, now: time ?? now, calendar: seoul)
    }

    @Test func remainingEventsOfTodayThenTomorrowsFirstDimmed() {
        let events = [ev("발표 준비", at(8, 10, 0), at(8, 11, 0)), ev("주간 회의", at(7, 16, 30), at(7, 17, 30)),
                      ev("끝난 회의", at(7, 9, 0), at(7, 10, 0)), ev("워크숍", at(7, 14, 0), at(7, 15, 0)),
                      ev("저녁", at(8, 19, 0), at(8, 20, 0))]
        let value = today(events)
        #expect(lines(value) == ["14:00|워크숍|", "16:30|주간 회의|", "내일 10:00|발표 준비|far"])
        #expect(value["state"] as? String == "ok")
        #expect(value["note"] as? String == "")
        #expect(value["allow"] as? String == "")
        #expect(ScheduleView.remainingToday(events: events, now: now, calendar: seoul) == 2)
    }
    @Test func atMostThreeRowsAndNoTomorrowWhenFull() {
        let events = [ev("a", at(7, 14, 0), at(7, 15, 0)), ev("b", at(7, 15, 0), at(7, 16, 0)), ev("c", at(7, 16, 0), at(7, 17, 0)),
                      ev("d", at(7, 17, 0), at(7, 18, 0)), ev("내일", at(8, 9, 0), at(8, 10, 0))]
        #expect(lines(today(events)) == ["14:00|a|", "15:00|b|", "16:00|c|"])
        #expect(ScheduleView.remainingToday(events: events, now: now, calendar: seoul) == 4)
    }
    @Test func anEventInProgressStaysUntilItEnds() {
        let events = [ev("진행", at(7, 12, 30), at(7, 13, 30))]
        #expect(lines(today(events)) == ["12:30|진행|"])
        #expect(lines(today(events, at: at(7, 13, 30))) == [])
    }
    @Test func allDayEventsComeAfterTimedOnesAndOnlyInTheList() {
        let events = [ev("휴가", at(7, 0, 0), at(7, 23, 59, 59), allDay: true), ev("회의", at(7, 15, 0), at(7, 16, 0)),
                      ev("어제 종일", at(6, 0, 0), at(6, 23, 59, 59), allDay: true)]
        #expect(lines(today(events)) == ["15:00|회의|", "종일|휴가|"])
        #expect(arcs(ScheduleView.dial(events: events, now: now, calendar: seoul)) == [[900, 960]])
        #expect(ScheduleView.remainingToday(events: events, now: now, calendar: seoul) == 2)
    }
    @Test func nothingLeftTodayShowsTomorrowsFirst() {
        let events = [ev("끝남", at(7, 9, 0), at(7, 10, 0)), ev("늦은 것", at(8, 15, 0), at(8, 16, 0)), ev("이른 것", at(8, 8, 5), at(8, 9, 0)),
                      ev("내일 종일", at(8, 0, 0), at(8, 23, 59, 59), allDay: true)]
        let value = today(events)
        #expect(lines(value) == ["내일 08:05|이른 것|far"])
        #expect(value["note"] as? String == "")
    }
    @Test func tomorrowsAllDayEventIsUsedWhenNothingElseIsThere() {
        #expect(lines(today([ev("워크숍", at(8, 0, 0), at(8, 23, 59, 59), allDay: true)])) == ["내일 종일|워크숍|far"])
    }
    @Test func noEventsSaysSo() {
        let value = today([ev("끝남", at(7, 9, 0), at(7, 10, 0))])
        #expect(lines(value) == [])
        #expect(value["note"] as? String == "오늘은 일정이 없습니다")
    }
    @Test func eventsAcrossMidnight() {
        let events = [ev("밤샘", at(6, 23, 0), at(7, 14, 0)), ev("야간", at(7, 23, 0), at(8, 1, 0))]
        #expect(lines(today(events)) == ["~14:00|밤샘|", "23:00|야간|"]) // the late one is not repeated as tomorrow's
        #expect(lines(today([ev("출장", at(6, 20, 0), at(8, 2, 0))])) == ["종일|출장|"])
    }
    @Test func titlesAreCleaned() {
        let long = String(repeating: "가", count: 50)
        let events = [ev("  줄\n바꿈  ", at(7, 14, 0), at(7, 15, 0)), ev(" \n ", at(7, 15, 0), at(7, 16, 0)), ev(long, at(7, 16, 0), at(7, 17, 0))]
        #expect(lines(today(events)) == ["14:00|줄 바꿈|", "15:00|(제목 없음)|", "16:00|\(String(repeating: "가", count: 39))…|"])
    }
    @Test func withoutAccessThereAreNoRowsButAButton() {
        let events = [ev("워크숍", at(7, 14, 0), at(7, 15, 0))]
        let ask = ScheduleView.today(access: .ask, events: events, now: now, calendar: seoul)
        #expect(ask["state"] as? String == "ask")
        #expect(ask["allow"] as? String == "캘린더 접근 허용")
        #expect(lines(ask) == [])
        #expect(ask["note"] as? String == "")
        let denied = ScheduleView.today(access: .denied, events: events, now: now, calendar: seoul)
        #expect(denied["state"] as? String == "denied")
        #expect(denied["allow"] as? String == "설정에서 캘린더 허용")
    }
    @Test func theButtonsGetTheirNumbers() {
        let plain = today([])
        #expect(plain["unsent"] as? Int == 0)
        #expect(plain["canStart"] as? Bool == false)
        let value = ScheduleView.today(access: .ask, events: [], now: now, calendar: seoul, unsent: 3, canStart: true)
        #expect(value["unsent"] as? Int == 3)
        #expect(value["canStart"] as? Bool == true)
        #expect(ScheduleView.today(access: .granted, events: [], now: now, calendar: seoul, unsent: -2)["unsent"] as? Int == 0)
    }
    @Test func dialShowsTheTimeAndTodaysTimedEvents() {
        let events = [ev("끝난 회의", at(7, 9, 0), at(7, 10, 0)), ev("워크숍", at(7, 14, 0), at(7, 15, 0)), ev("짧은 것", at(7, 16, 0), at(7, 16, 5)),
                      ev("자정 넘김", at(7, 23, 55), at(8, 0, 30)), ev("어제부터", at(6, 23, 0), at(7, 1, 0)), ev("내일", at(8, 10, 0), at(8, 11, 0)),
                      ev("순간", at(7, 18, 0), at(7, 18, 0))]
        let value = ScheduleView.dial(events: events, now: at(7, 13, 5), calendar: seoul)
        #expect(value["hours"] as? Int == 13)
        #expect(value["minutes"] as? Int == 5)
        #expect(value["day"] as? String == "07")
        #expect(value["weekday"] as? String == "MONDAY")
        #expect(arcs(value) == [[0, 60], [540, 600], [840, 900], [960, 970], [1080, 1090], [1430, 1440]])
    }
    @Test func atMostTwelveArcs() {
        let events = (0..<20).map { ev("e\($0)", at(7, $0, 0), at(7, $0, 30)) }
        #expect(arcs(ScheduleView.dial(events: events, now: now, calendar: seoul)).count == 12)
    }
    @Test func readRangeIsTodayAndTomorrow() {
        let range = ScheduleView.readRange(now: now, calendar: seoul)
        #expect(range.start == at(7, 0, 0))
        #expect(range.end == at(9, 0, 0))
    }
}

@Suite struct BriefingTests {
    @Test func sentences() {
        #expect(Briefing.text(hour: 14, eventsLeft: 2, memos: 1) == "좋은 오후입니다. 오늘 일정은 두 건, 이어서 할 일은 한 건입니다.")
        #expect(Briefing.text(hour: 9, eventsLeft: 1, memos: 0) == "좋은 아침입니다. 오늘 일정은 한 건입니다.")
        #expect(Briefing.text(hour: 19, eventsLeft: 0, memos: 3) == "좋은 저녁입니다. 오늘 남은 일정은 없고, 이어서 할 일은 세 건입니다.")
        #expect(Briefing.text(hour: 23, eventsLeft: 0, memos: 0) == "늦은 밤입니다. 오늘 남은 일정은 없습니다.")
        #expect(Briefing.text(hour: 3, eventsLeft: nil, memos: 2) == "늦은 밤입니다. 이어서 할 일은 두 건입니다.")
        #expect(Briefing.text(hour: 12, eventsLeft: nil, memos: 0) == "좋은 오후입니다.")
    }
    @Test func greetingsByHour() {
        #expect([4, 5, 11, 12, 17, 18, 21, 22, 0].map(Briefing.greeting) == ["늦은 밤입니다", "좋은 아침입니다", "좋은 아침입니다", "좋은 오후입니다",
                                                                              "좋은 오후입니다", "좋은 저녁입니다", "좋은 저녁입니다", "늦은 밤입니다", "늦은 밤입니다"])
    }
    @Test func countsAreWordsUpToTen() {
        #expect(Briefing.count(4) == "네 건")
        #expect(Briefing.count(10) == "열 건")
        #expect(Briefing.count(11) == "11건")
    }
    @Test func payloadCarriesTheTextAndTheDelay() {
        let value = Briefing.payload(now: at(7, 14, 0), calendar: seoul, eventsLeft: 2, memos: 1)
        #expect(value["text"] as? String == "좋은 오후입니다. 오늘 일정은 두 건, 이어서 할 일은 한 건입니다.")
        #expect(value["delayMs"] as? Int == 500)
    }
    @Test func memoCountIsRegisteredProjectsWithALine() {
        let projects = [Project(name: "A", path: "/a"), Project(name: "B", path: "/b"), Project(name: "C", path: "/c")]
        let data = CarryOnData(current: nil, memos: ["A": Memo(text: "할 일", editedAt: at(7, 9, 0)), "B": Memo(text: "", editedAt: at(7, 9, 0)),
                                                     "Gone": Memo(text: "남은 것", editedAt: at(7, 9, 0))])
        #expect(CarryOnStore.memoCount(data, projects: projects) == 1)
    }
}
