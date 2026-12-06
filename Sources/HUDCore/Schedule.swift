import Foundation

/// One calendar entry as the HUD needs it. The title goes to the page only, never to the log.
public struct CalendarEvent: Equatable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var allDay: Bool

    public init(title: String, start: Date, end: Date, allDay: Bool = false) {
        self.title = title
        self.start = start
        self.end = end
        self.allDay = allDay
    }
}

/// `ask`: the Mac has not asked yet. `denied`: refused, restricted or write-only.
public enum CalendarAccess: String, Sendable { case granted, ask, denied }

/// The `dial` and `today` values the page draws, and the count the briefing uses.
public enum ScheduleView {
    public static let maxRows = 3
    public static let maxArcs = 12
    /// A shorter event is drawn this long, so it can be seen on the ring.
    public static let minArcMinutes = 10
    public static let maxTitleLength = 40
    public static let noEvents = "오늘은 일정이 없습니다"
    public static let askLabel = "캘린더 접근 허용"
    public static let deniedLabel = "설정에서 캘린더 허용"
    public static let untitled = "(제목 없음)"
    public static let allDayLabel = "종일"
    private static let weekdays = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]

    private struct Day {
        let start: Date
        let end: Date
        func touches(_ e: CalendarEvent) -> Bool { e.start < end && (e.end > start || e.start >= start) }
        /// All-day, or timed but covering the whole day: listed as "종일", not drawn on the ring.
        func isFilledBy(_ e: CalendarEvent) -> Bool { e.allDay || (e.start <= start && e.end >= end) }
    }

    private static func day(_ offset: Int, now: Date, calendar: Calendar) -> Day {
        let first = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: offset, to: first) ?? first.addingTimeInterval(Double(offset) * 86400)
        return Day(start: start, end: calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400))
    }

    private static func inOrder(_ a: CalendarEvent, _ b: CalendarEvent) -> Bool {
        a.start != b.start ? a.start < b.start : a.title < b.title
    }

    private static func minuteOfDay(_ date: Date, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private static func clock(_ date: Date, _ calendar: Calendar) -> String {
        let m = minuteOfDay(date, calendar)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    static func cleanTitle(_ raw: String) -> String {
        let flat = raw.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if flat.isEmpty { return untitled }
        return flat.count > maxTitleLength ? String(flat.prefix(maxTitleLength - 1)) + "…" : flat
    }

    /// What to read from the calendar: today and tomorrow.
    public static func readRange(now: Date, calendar: Calendar) -> (start: Date, end: Date) {
        (day(0, now: now, calendar: calendar).start, day(1, now: now, calendar: calendar).end)
    }

    /// Today's entries that are not over: timed ones by start, then the all-day ones.
    private static func remaining(_ events: [CalendarEvent], now: Date, calendar: Calendar) -> (timed: [CalendarEvent], whole: [CalendarEvent]) {
        let today = day(0, now: now, calendar: calendar)
        let todays = events.filter(today.touches)
        return (todays.filter { !today.isFilledBy($0) && $0.end > now }.sorted(by: inOrder),
                todays.filter(today.isFilledBy).sorted(by: inOrder))
    }

    public static func remainingToday(events: [CalendarEvent], now: Date, calendar: Calendar) -> Int {
        let left = remaining(events, now: now, calendar: calendar)
        return left.timed.count + left.whole.count
    }

    /// `{state, events: [{time, title, far}], note, allow, unsent, canStart}`: at most three rows of today; when there
    /// is room, tomorrow's first entry follows, dimmed. Without access there are no rows and `allow` is the button's
    /// label. `unsent` (quick memos not yet in Notion) and `canStart` (a project to start work on) are for the two
    /// buttons under the list.
    public static func today(access: CalendarAccess, events: [CalendarEvent], now: Date, calendar: Calendar,
                             unsent: Int = 0, canStart: Bool = false, memos: [[String: Any]] = []) -> [String: Any] {
        var value: [String: Any] = ["state": access == .granted ? "ok" : access.rawValue, "events": [[String: Any]](), "note": "", "allow": "",
                                    "unsent": max(0, unsent), "canStart": canStart, "memos": memos]
        switch access {
        case .ask: value["allow"] = askLabel
        case .denied: value["allow"] = deniedLabel
        case .granted:
            let rows = rows(events: events, now: now, calendar: calendar, limit: maxRows)
            value["events"] = rows.map { ["time": $0.time, "title": $0.title, "far": $0.far] as [String: Any] }
            if rows.isEmpty { value["note"] = noEvents }
        }
        return value
    }

    /// One line of the list: when, what, and whether it is tomorrow's.
    public struct Row: Equatable, Sendable {
        public var time: String
        public var title: String
        public var far: Bool
    }

    /// At most `limit` rows of what is left of today (timed entries by start, then the all-day ones); when there is
    /// room, tomorrow's first entry follows.
    public static func rows(events: [CalendarEvent], now: Date, calendar: Calendar, limit: Int) -> [Row] {
        let today = day(0, now: now, calendar: calendar), tomorrow = day(1, now: now, calendar: calendar)
        func row(_ time: String, _ e: CalendarEvent, far: Bool) -> Row { Row(time: time, title: cleanTitle(e.title), far: far) }
        let left = remaining(events, now: now, calendar: calendar)
        var rows = left.timed.map { row($0.start >= today.start ? clock($0.start, calendar) : "~" + clock($0.end, calendar), $0, far: false) }
        rows += left.whole.map { row(allDayLabel, $0, far: false) }
        rows = Array(rows.prefix(max(0, limit)))
        if rows.count < limit {
            let next = events.filter { tomorrow.touches($0) && $0.start >= tomorrow.start }.sorted(by: inOrder)
            if let first = next.first(where: { !tomorrow.isFilledBy($0) }) {
                rows.append(row("내일 " + clock(first.start, calendar), first, far: true))
            } else if let first = next.first {
                rows.append(row("내일 " + allDayLabel, first, far: true))
            }
        }
        return rows
    }

    /// `{hours, minutes, day, weekday, arcs: [{start, end}]}`: the arcs are today's timed entries in minutes of the
    /// day, past ones too, cut to the day.
    public static func dial(events: [CalendarEvent], now: Date, calendar: Calendar) -> [String: Any] {
        let today = day(0, now: now, calendar: calendar)
        let spans = events.filter { today.touches($0) && !today.isFilledBy($0) }.map { e -> (Int, Int) in
            var start = e.start <= today.start ? 0 : minuteOfDay(e.start, calendar)
            var end = e.end >= today.end ? 1440 : minuteOfDay(e.end, calendar)
            if end - start < minArcMinutes { end = min(1440, start + minArcMinutes) }
            if end - start < minArcMinutes { start = end - minArcMinutes }
            return (start, end)
        }.sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
        let c = calendar.dateComponents([.day, .weekday], from: now)
        let m = minuteOfDay(now, calendar)
        return ["hours": m / 60, "minutes": m % 60, "day": String(format: "%02d", c.day ?? 0),
                "weekday": weekdays[((c.weekday ?? 1) - 1 + 7) % 7],
                "arcs": spans.prefix(maxArcs).map { ["start": $0.0, "end": $0.1] }]
    }
}
