import Foundation

/// The one line typed when the screen comes on: a greeting, today's remaining events and the projects with a
/// next thing to do. A fixed frame; nothing is generated.
public enum Briefing {
    public static let delayMs = 500
    private static let words = ["한", "두", "세", "네", "다섯", "여섯", "일곱", "여덟", "아홉", "열"]

    public static func greeting(hour: Int) -> String {
        switch hour {
        case 5..<12: return "좋은 아침입니다"
        case 12..<18: return "좋은 오후입니다"
        case 18..<22: return "좋은 저녁입니다"
        default: return "늦은 밤입니다"
        }
    }

    /// "한 건" … "열 건", then "11건".
    public static func count(_ n: Int) -> String {
        (1...words.count).contains(n) ? words[n - 1] + " 건" : "\(n)건"
    }

    /// `eventsLeft` nil: the calendar cannot be read, so the sentence says nothing about events.
    public static func text(hour: Int, eventsLeft: Int?, memos: Int) -> String {
        let todo = memos > 0 ? "이어서 할 일은 \(count(memos))입니다." : nil
        let rest: String?
        switch eventsLeft {
        case nil: rest = todo
        case let n? where n > 0: rest = todo.map { "오늘 일정은 \(count(n)), \($0)" } ?? "오늘 일정은 \(count(n))입니다."
        default: rest = todo.map { "오늘 남은 일정은 없고, \($0)" } ?? "오늘 남은 일정은 없습니다."
        }
        return greeting(hour: hour) + "." + (rest.map { " " + $0 } ?? "")
    }

    public static func payload(now: Date, calendar: Calendar, eventsLeft: Int?, memos: Int) -> [String: Any] {
        ["text": text(hour: calendar.component(.hour, from: now), eventsLeft: eventsLeft, memos: memos), "delayMs": delayMs]
    }
}
