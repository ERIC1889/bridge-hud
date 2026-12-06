import AppKit
import EventKit
import HUDCore

/// Owns what the dial, the today list and the briefing's own sentence show: the clock, the Mac calendar's events of today and
/// tomorrow, and the permission to read them. Each value goes to `send` under its page key; the receiver drops a
/// value the page already has. The log gets fixed words and numbers only, never an event's title or time.
@MainActor
final class ScheduleController {
    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")

    private var store = EKEventStore()
    private let deliver: (String, [String: Any]) -> Void
    private let memoCount: () -> Int
    private let queue = DispatchQueue(label: "local.bridgehud.calendar", qos: .utility)
    private var events: [CalendarEvent] = []
    /// The day the events were read for; nil when they have to be read again before anything is shown.
    private var readDay: Date?
    private var visible = false
    private var timer: Timer?
    private var reading = false
    private var readAgain = false
    private var loggedAccess: CalendarAccess?
    private var loggedCount: Int?
    private var observer: NSObjectProtocol?
    private var storeIsOld = false
    /// What the two buttons under the list need: unsent quick memos, and whether there is a project to start.
    var buttons: (() -> (unsent: Int, canStart: Bool, memos: [[String: Any]]))?
    /// Who draws the briefing line, when someone else does: the app's own sentence and today's entries (nil without
    /// access), whenever they are drawn. `settled`: the entries are today's and nothing is being read.
    var onBriefing: ((_ own: String, _ events: [CalendarEvent]?, _ settled: Bool) -> Void)?

    init(memoCount: @escaping () -> Int, send: @escaping (String, [String: Any]) -> Void) {
        self.memoCount = memoCount
        self.deliver = send
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.storeChanged() }
        }
    }

    private var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .ask
        default: return .denied
        }
    }

    /// The calendar is read and the clock moves only while the HUD can be seen: at once, then on every minute.
    func setVisible(_ on: Bool) {
        guard on != visible else { return }
        visible = on
        timer?.invalidate()
        timer = nil
        guard on else { return }
        refresh()
        let next = Calendar.current.nextDate(after: Date(), matching: DateComponents(second: 0), matchingPolicy: .nextTime)
        let t = Timer(fire: next ?? Date().addingTimeInterval(60), interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func pageReady() { push() }

    /// Whether the HUD is known to be seen changed: what is drawn is told again (the briefing listens).
    func seenChanged() { push() }

    /// A number shown here changed elsewhere (a line was saved, the projects changed, a quick memo was kept or sent).
    func memosChanged() { push() }

    /// True when the message was `calendar.allow`: the Mac asks, or, once refused, its settings open.
    @discardableResult
    func handle(_ msg: [String: Any]) -> Bool {
        guard msg["type"] as? String == "calendar.allow" else { return false }
        switch access {
        case .granted:
            refresh()
        case .ask:
            Log.write("calendar ask")
            store.requestFullAccessToEvents { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.accessAnswered() } }
            }
        case .denied:
            Log.write("calendar settings")
            if let url = Self.settingsURL { NSWorkspace.shared.open(url) }
        }
        return true
    }

    private func accessAnswered() { refresh() }

    /// Hidden, nothing is read: becoming visible reads anyway.
    private func storeChanged() {
        if visible { refresh() }
    }

    /// Access is looked at on every minute: allowed or taken away in System Settings, it shows within a minute.
    private func tick() {
        if access == .granted, readDay == Calendar.current.startOfDay(for: Date()) { push() } else { refresh() }
    }

    /// Reads today's and tomorrow's events off the main thread, then pushes. Without access there is nothing to read.
    private func refresh() {
        guard access == .granted else {
            events = []
            readDay = nil
            storeIsOld = true
            push()
            return
        }
        if reading {
            readAgain = true
            return
        }
        if storeIsOld { // a store made while access was missing may not see the events
            store = EKEventStore()
            storeIsOld = false
        }
        reading = true
        let now = Date()
        let calendar = Calendar.current
        let range = ScheduleView.readRange(now: now, calendar: calendar)
        let day = calendar.startOfDay(for: now)
        let reader = EventReader(store: store)
        queue.async { [weak self] in
            let found = reader.events(from: range.start, to: range.end)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.eventsRead(found, day: day) } }
        }
    }

    private func eventsRead(_ found: [CalendarEvent], day: Date) {
        reading = false
        events = found
        readDay = day
        push()
        if readAgain {
            readAgain = false
            refresh()
        }
    }

    private func push() {
        let access = self.access
        if access != loggedAccess {
            loggedAccess = access
            Log.write("calendar access=\(access.rawValue)")
        }
        // With access, nothing is shown before the first read: an empty list would claim a free day.
        if access == .granted && readDay == nil { return }
        let shown = access == .granted ? events : []
        if access == .granted, shown.count != loggedCount {
            loggedCount = shown.count
            Log.write("calendar events=\(shown.count)")
        }
        let now = Date()
        let calendar = Calendar.current
        deliver("dial", ScheduleView.dial(events: shown, now: now, calendar: calendar))
        let state = buttons?() ?? (unsent: 0, canStart: false, memos: [])
        deliver("today", ScheduleView.today(access: access, events: shown, now: now, calendar: calendar,
                                            unsent: state.unsent, canStart: state.canStart, memos: state.memos))
        let left = access == .granted ? ScheduleView.remainingToday(events: shown, now: now, calendar: calendar) : nil
        guard let onBriefing else {
            deliver("briefing", Briefing.payload(now: now, calendar: calendar, eventsLeft: left, memos: memoCount()))
            return
        }
        let own = Briefing.text(hour: calendar.component(.hour, from: now), eventsLeft: left, memos: memoCount())
        let settled = !reading && (access != .granted || readDay == calendar.startOfDay(for: now))
        onBriefing(own, access == .granted ? shown : nil, settled)
    }
}

/// Carries the store to the reading queue. Cancelled events and ones the user declined are left out.
private final class EventReader: @unchecked Sendable {
    private let store: EKEventStore
    init(store: EKEventStore) { self.store = store }

    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).compactMap { e in
            if e.status == .canceled { return nil }
            if let me = e.attendees?.first(where: \.isCurrentUser), me.participantStatus == .declined { return nil }
            guard let s = e.startDate, let t = e.endDate else { return nil }
            return CalendarEvent(title: e.title ?? "", start: s, end: t, allDay: e.isAllDay)
        }
    }
}
