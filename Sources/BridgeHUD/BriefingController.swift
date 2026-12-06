import AppKit
import HUDCore

/// The briefing line. The schedule makes the app's own sentence; Codex writes the day's briefing once by itself when
/// the HUD first comes on in a day, and again when the line is pressed. Until Codex has written, while it writes and
/// when it cannot, the app's own sentence is shown.
/// What is given to Codex is the request and nothing else: what is left of today's calendar and tomorrow's first
/// entry, the quick memos of the last few days and the records written today. The carry-on line is never in it.
/// The log gets fixed words and numbers only.
@MainActor
final class BriefingController {
    private enum Cause: String { case alone, press }

    private let home: String
    private let file: URL
    private let deliver: ([String: Any]) -> Void
    private var state: CodexBriefing.State
    /// The app's own sentence and today's entries, as the schedule last drew them; nil until it has.
    private var own: String?
    private var events: [CalendarEvent]?
    private var visible = false
    private var running = false
    private var note = ""
    private var noteTimer: Timer?
    /// The day for which "nothing to tell" is already in the log.
    private var emptyDay: String?
    /// The quick memos kept on this Mac, oldest first.
    var memos: (() -> [MemoQueue.Item])?
    /// The records of the project the Log shows.
    var records: (() -> [Record])?

    init(home: String, deliver: @escaping ([String: Any]) -> Void) {
        self.home = home
        self.file = CodexBriefing.file(home: home)
        self.deliver = deliver
        self.state = CodexBriefing.load(from: file)
    }

    /// `on`: the HUD is known to be seen (`VisibilityMonitor.isSeen`), not merely assumed visible.
    func setVisible(_ on: Bool) { visible = on }

    /// From the schedule, whenever it draws. `events` nil: the calendar cannot be read. `settled`: the entries are
    /// today's and nothing is being read, so they can be told to Codex.
    func scheduleChanged(own: String, events: [CalendarEvent]?, settled: Bool) {
        self.own = own
        self.events = events
        if settled, visible, !running {
            let now = Date()
            state = CodexBriefing.today(state, now: now, calendar: .current)
            if CodexBriefing.shouldAskAlone(state, now: now, calendarReadable: events != nil) { ask(.alone) }
        }
        push()
    }

    /// True when the message was `briefing.write`: the line was pressed.
    func handle(_ msg: [String: Any]) -> Bool {
        guard msg["type"] as? String == "briefing.write" else { return false }
        ask(.press)
        return true
    }

    /// A press while Codex is writing does nothing. With nothing to tell, Codex is not asked; by itself it is asked
    /// later in the day, once there is something (an entry, a memo, a record, or the calendar can be read).
    private func ask(_ cause: Cause) {
        guard !running else { return }
        let now = Date()
        state = CodexBriefing.today(state, now: now, calendar: .current)
        let material = CodexBriefing.material(events: events, memos: memos?() ?? [], records: records?() ?? [], now: now, calendar: .current)
        if material.isEmpty {
            if cause == .press {
                Log.write("briefing skip cause=press reason=empty")
                show(CodexBriefing.nothingLabel, seconds: 6)
            } else if emptyDay != state.day { // the schedule draws every minute: one line a day
                emptyDay = state.day
                Log.write("briefing skip cause=alone reason=empty")
            }
            return
        }
        if cause == .alone {
            state = CodexBriefing.tried(state, now: now)
            save()
        }
        running = true
        noteTimer?.invalidate()
        noteTimer = nil
        note = ""
        Log.write("briefing start cause=\(cause.rawValue) calendar=\(material.events == nil ? 0 : 1) events=\(material.events?.count ?? 0) memos=\(material.memos.count) records=\(material.records.count)")
        push()
        let request = CodexBriefing.request(material, now: now, calendar: .current)
        let home = self.home
        let day = state.day
        let readable = material.events != nil
        Task { [weak self] in
            let outcome = await CodexRun.offMain {
                CodexRun.ask(request, home: home, timeout: CodexBriefing.timeout, clean: CodexBriefing.clean)
            }
            self?.finished(outcome, day: day, calendarReadable: readable)
        }
    }

    private func finished(_ outcome: CodexRun.Outcome, day: String, calendarReadable: Bool) {
        running = false
        switch outcome {
        case .text(let text, let events):
            let now = Date()
            state = CodexBriefing.today(state, now: now, calendar: .current)
            // Asked before 05:00 and answered after: the line belongs to the day that is over.
            if state.day == day {
                state = CodexBriefing.wrote(state, text, now: now, calendarReadable: calendarReadable)
                save()
            }
            Log.write("briefing done chars=\(text.count) events=\(events) tools=0")
            push()
        case .noCodex(let reason):
            Log.write("briefing nocodex reason=\(reason)")
            show(CodexBriefing.noCodexLabel, seconds: 8)
        case .failed(let reason):
            Log.write("briefing failed reason=\(reason)")
            show(CodexBriefing.failedLabel, seconds: 8)
        }
    }

    private func save() {
        do { try CodexBriefing.save(state, to: file) } catch { Log.write("briefing save failed") }
    }

    /// The word stays next to the title for a while, then the time Codex wrote the line is back.
    private func show(_ text: String, seconds: TimeInterval) {
        noteTimer?.invalidate()
        note = text
        push()
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.noteTimer = nil
                self.note = ""
                self.push()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        noteTimer = t
    }

    private func push() {
        guard let own else { return } // the schedule has not drawn yet
        deliver(CodexBriefing.payload(own: own, state: state, busy: running, note: note, now: Date(), calendar: .current))
    }
}
