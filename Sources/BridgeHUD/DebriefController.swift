import AppKit
import HUDCore

/// The Debrief widget: Codex writes a text from the project's records and commit subjects, only when one of the
/// two buttons is pressed. The text is saved, shown and copied to the clipboard.
/// What is given to Codex is the request and nothing else: the project's name, its records, and the day and
/// subject of its commits. Codex's tools are switched off, and a run in which it used one anyway is thrown away
/// (`CodexRun`).
/// The log gets fixed words and numbers only.
@MainActor
final class DebriefController {
    private let home: String
    private let deliver: ([String: Any]) -> Void
    private var project: Project?
    private var records: [Record] = []
    private var latest: DebriefFile?
    /// The run in progress and the project it is for. One at a time, whatever project is shown.
    private var running: (project: String, state: DebriefView.Running)?
    private var note: DebriefView.Note = .none
    private var noteTimer: Timer?

    init(home: String, deliver: @escaping ([String: Any]) -> Void) {
        self.home = home
        self.deliver = deliver
        CodexRun.clearLeftovers()
    }

    func setProject(_ project: Project?, records: [Record]) {
        let changed = project?.name != self.project?.name
        self.project = project
        self.records = records
        if changed {
            noteTimer?.invalidate()
            noteTimer = nil
            note = .none
            latest = readLatest()
        }
        push()
    }

    func setRecords(_ records: [Record]) {
        self.records = records
        push()
    }

    func pageReady() { push() }

    /// The time in the title ("오늘 12:05") is brought up to date when the HUD comes back.
    func setVisible(_ on: Bool) { if on { push() } }

    func handle(_ msg: [String: Any]) -> Bool {
        switch msg["type"] as? String {
        case "debrief.run":
            if let kind = (msg["kind"] as? String).flatMap(DebriefKind.init(rawValue:)) { run(kind) }
            return true
        case "debrief.open":
            open()
            return true
        default:
            return false
        }
    }

    private func readLatest() -> DebriefFile? {
        project.flatMap { Debrief.latest(in: Debrief.dir(home: home, project: $0.name), calendar: .current) }
    }

    /// "파일 열기": the saved text opens in the Mac's app for Markdown files, also while a run is in progress.
    private func open() {
        guard let latest else { return }
        Log.write(NSWorkspace.shared.open(latest.url) ? "debrief open" : "debrief open failed")
    }

    /// A press while a run is in progress, or with no record, does nothing.
    private func run(_ kind: DebriefKind) {
        guard running == nil, let project, !records.isEmpty else { return }
        let name = project.name
        let used = Array(records.suffix(Debrief.maxRecords))
        running = (name, DebriefView.Running(kind: kind, records: used.count, commits: nil))
        noteTimer?.invalidate()
        noteTimer = nil
        note = .none
        Log.write("debrief start kind=\(kind.rawValue) records=\(used.count)")
        push()
        let repo = project.resolvedGitPath(home: home)
        let home = self.home
        Task { [weak self] in
            let commits = await CodexRun.offMain { GitReader.commits(repoPath: repo, since: Debrief.since(used, calendar: .current)) }
            self?.counted(commits.count)
            let request = Debrief.prompt(kind: kind, project: name, records: used, commits: commits, calendar: .current)
            let outcome = await CodexRun.offMain { CodexRun.ask(request, home: home, timeout: Debrief.timeout, clean: Debrief.clean) }
            self?.finished(outcome, kind: kind, project: name, records: used.count, commits: commits.count)
        }
    }

    private func counted(_ commits: Int) {
        guard running != nil else { return }
        running?.state.commits = commits
        Log.write("debrief commits=\(commits)")
        push()
    }

    private func finished(_ outcome: CodexRun.Outcome, kind: DebriefKind, project name: String, records: Int, commits: Int) {
        running = nil
        switch outcome {
        case .text(let text, let events):
            let fm = FileManager.default
            let dir = Debrief.dir(home: home, project: name)
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                let url = Debrief.freeURL(dir: dir, name: Debrief.fileName(kind: kind, at: Date(), calendar: .current)) {
                    fm.fileExists(atPath: $0.path)
                }
                let saved = Debrief.header(kind: kind, records: records, commits: commits) + text + "\n"
                try Data(saved.utf8).write(to: url, options: .withoutOverwriting)
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            } catch {
                Log.write("debrief failed reason=save")
                tell(.failed, seconds: 8, about: name)
                return
            }
            let board = NSPasteboard.general
            board.clearContents()
            board.setString(text, forType: .string)
            Log.write("debrief done chars=\(text.count) events=\(events) tools=0")
            if project?.name == name { latest = readLatest() }
            tell(.copied, seconds: 4, about: name)
        case .noCodex(let reason):
            Log.write("debrief nocodex reason=\(reason)")
            tell(.noCodex, seconds: 8, about: name)
        case .failed(let reason):
            Log.write("debrief failed reason=\(reason)")
            tell(.failed, seconds: 8, about: name)
        }
    }

    /// The word about how a run ended belongs to the run's project: with another project shown, the buttons just
    /// come back.
    private func tell(_ next: DebriefView.Note, seconds: TimeInterval, about name: String) {
        if project?.name == name { show(next, seconds: seconds) } else { push() }
    }

    /// The note stays for a while, then "전체 보기" is back.
    private func show(_ next: DebriefView.Note, seconds: TimeInterval) {
        noteTimer?.invalidate()
        note = next
        push()
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.noteTimer = nil
                self.note = .none
                self.push()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        noteTimer = t
    }

    private func push() {
        // Another project's run is not this one's "정리 중", but no second run starts beside it.
        let shown = running.flatMap { $0.project == project?.name ? $0.state : nil }
        deliver(DebriefView.payload(latest: latest, running: shown, note: note,
                                    recordCount: running == nil ? records.count : 0, now: Date(), calendar: .current))
    }
}
