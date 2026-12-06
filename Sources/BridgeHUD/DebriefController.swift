import AppKit
import HUDCore

/// The Debrief widget: Codex writes a text from the project's records and commit subjects, only when one of the
/// two buttons is pressed. The text is saved, shown and copied to the clipboard.
/// What is given to Codex is the request and nothing else: the project's name, its records, and the day and
/// subject of its commits. Codex's tools are switched off, and a run in which it used one anyway is thrown away.
/// The log gets fixed words and numbers only.
@MainActor
final class DebriefController {
    private enum Outcome: Sendable {
        case text(String, events: Int)
        case noCodex(String)
        case failed(String)
    }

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
        Self.clearLeftovers()
    }

    /// A run cut short by the app quitting leaves its folder behind, with the request in it.
    private static func clearLeftovers() {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory
        for name in (try? fm.contentsOfDirectory(atPath: temp.path)) ?? [] where name.hasPrefix(Debrief.tempPrefix) {
            try? fm.removeItem(at: temp.appendingPathComponent(name))
        }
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
            let commits = await Self.offMain { GitReader.commits(repoPath: repo, since: Debrief.since(used, calendar: .current)) }
            self?.counted(commits.count)
            let request = Debrief.prompt(kind: kind, project: name, records: used, commits: commits, calendar: .current)
            let outcome = await Self.offMain { Self.askCodex(request, home: home) }
            self?.finished(outcome, kind: kind, project: name, records: used.count, commits: commits.count)
        }
    }

    private func counted(_ commits: Int) {
        guard running != nil else { return }
        running?.state.commits = commits
        Log.write("debrief commits=\(commits)")
        push()
    }

    nonisolated private static func offMain<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { continuation.resume(returning: work()) }
        }
    }

    /// Blocks for up to three minutes. Codex runs without a screen, read-only, in an empty folder that is removed
    /// afterwards together with the request file.
    nonisolated private static func askCodex(_ request: String, home: String) -> Outcome {
        let fm = FileManager.default
        guard let tool = Debrief.toolPath(home: home, exists: { fm.isExecutableFile(atPath: $0) }) else { return .noCodex("missing") }
        let environment = Debrief.environment(base: ProcessInfo.processInfo.environment, tool: tool)
        let login = ToolRun.run(tool, ["login", "status"], environment: environment, timeout: 15)
        guard login.status == 0 else { return .noCodex(login.timedOut ? "logincheck" : login.status == nil ? "start" : "login") }

        let root = fm.temporaryDirectory.appendingPathComponent(Debrief.tempPrefix + UUID().uuidString, isDirectory: true)
        let work = root.appendingPathComponent("work", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let requestFile = root.appendingPathComponent("request.txt")
            guard fm.createFile(atPath: requestFile.path, contents: Data(request.utf8), attributes: [.posixPermissions: 0o600]) else {
                return .failed("temp")
            }
            let answer = root.appendingPathComponent("answer.md")
            let events = root.appendingPathComponent("events.jsonl")
            let run = ToolRun.run(tool, Debrief.codexArguments(work: work, answer: answer), input: requestFile, output: events,
                                  directory: work, environment: environment, timeout: Debrief.timeout)
            if run.timedOut { return .failed("timeout") }
            guard let status = run.status else { return .failed("nostatus") }
            guard status == 0 else { return .failed("exit status=\(status)") }
            // What Codex did besides writing. A run in which it ran a command, searched the web or used any other
            // tool is thrown away: more than the request may have left this Mac, and the text may rest on it.
            guard let listed = (try? events.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, listed <= 16_000_000 else {
                return .failed("events")
            }
            let used = Debrief.toolUse(events: (try? Data(contentsOf: events)).map { String(decoding: $0, as: UTF8.self) } ?? "")
            guard used.tools == 0 else { return .failed("tool tools=\(used.tools)") }
            guard let size = (try? answer.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= Debrief.maxAnswerBytes * 4,
                  let data = try? Data(contentsOf: answer),
                  let text = Debrief.clean(String(decoding: data, as: UTF8.self)) else { return .failed("empty") }
            return .text(text, events: used.items)
        } catch {
            return .failed("temp")
        }
    }

    private func finished(_ outcome: Outcome, kind: DebriefKind, project name: String, records: Int, commits: Int) {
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
