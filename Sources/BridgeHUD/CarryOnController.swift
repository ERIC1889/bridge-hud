import AppKit
import HUDCore

/// Owns the carry-on panel's state: the registered projects, the memo file and the last git answer.
/// Every change goes to `send` as the whole `carryon` value; the receiver drops a value the page already has.
/// The log gets only fixed words and numbers, never a project name, a path, a branch or memo text.
@MainActor
final class CarryOnController {
    private static let cursorBundleID = "com.todesktop.230313mzl4w4u92"
    private static let itermBundleID = "com.googlecode.iterm2"
    private static let refreshInterval: TimeInterval = 30
    private static let openFailedSeconds: TimeInterval = 4

    private let home: String
    private let deliver: ([String: Any]) -> Void
    private let file: URL
    private var data: CarryOnData
    /// The file read at launch could not be understood: the first save keeps a copy of it.
    private var keepBroken: Bool
    private var projects: [Project] = []
    /// What git said about the current project; nil until it has answered for this project.
    private var repo: RepoState?
    private var loggedGitWord: String?
    private var visible = false
    private var editing = false
    private var openFailed = false
    private var refreshTimer: Timer?
    private var openFailedTimer: Timer?
    private let gitQueue = DispatchQueue(label: "local.bridgehud.git", qos: .utility)
    /// The project git is being read for; one read at a time.
    private var reading: Project?
    /// The current project changed while a read was running: read again when it ends.
    private var readAgain = false

    init(home: String, send: @escaping ([String: Any]) -> Void) {
        self.home = home
        self.deliver = send
        file = Paths.carryOnFile(home: home)
        let loaded = CarryOnStore.load(from: file)
        data = loaded.data
        keepBroken = !loaded.readable
        if !loaded.readable { Log.write("carryon store unreadable") } // a missing file counts as readable
    }

    var currentProject: Project? { CarryOnStore.currentProject(data, projects: projects) }

    /// Registered projects with a line written; `onMemosChanged` is called when this may have changed.
    var memoCount: Int { CarryOnStore.memoCount(data, projects: projects) }
    var onMemosChanged: (() -> Void)?
    /// Called after every push: Log and Debrief follow the project that is shown.
    var onProjectShown: (() -> Void)?

    var currentMemoText: String {
        guard let project = currentProject else { return "" }
        return data.memos[project.name]?.text ?? ""
    }

    func setProjects(_ projects: [Project]) {
        let before = currentProject
        self.projects = projects
        Log.write("carryon projects=\(projects.count)")
        if currentProject != before { repo = nil }
        push()
        readGit()
        onMemosChanged?()
    }

    /// Git is read only while the HUD can be seen: at once, then every 30 s.
    func setVisible(_ on: Bool) {
        guard on != visible else { return }
        visible = on
        refreshTimer?.invalidate()
        refreshTimer = nil
        guard on else { return }
        let t = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.push() // "오늘" becomes "어제" after midnight
                self.readGit()
            }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        refreshTimer = t
        push()
        readGit()
    }

    /// A new or reloaded page has nothing yet.
    func pageReady() { push() }

    /// True when the message was `carryon.next` or `carryon.open`.
    @discardableResult
    func handle(_ msg: [String: Any]) -> Bool {
        switch msg["type"] as? String {
        case "carryon.next": showNextProject(); return true
        case "carryon.open": openInCursor(); return true
        default: return false
        }
    }

    func setEditing(_ on: Bool) {
        editing = on
        push()
    }

    /// Saves the current project's line; an unchanged line is not saved again.
    func commitMemo(_ text: String) {
        guard let project = currentProject else { return }
        let next = CarryOnStore.settingMemo(data, project: project.name, text: text, at: Date())
        guard next != data else { return }
        data = next
        if save() { Log.write("carryon memo saved len=\(data.memos[project.name]?.text.count ?? 0)") }
        push()
        onMemosChanged?()
    }

    // MARK: actions

    private func showNextProject() {
        guard projects.count >= 2,
              let next = CarryOnStore.nextProject(after: currentProject?.name, projects: projects) else { return }
        data.current = next.name
        Log.write("carryon next")
        save()
        repo = nil
        push()
        readGit()
    }

    /// The "작업 시작" button: the current project's folder opens in Cursor and in a new iTerm window.
    func startWork() {
        guard let project = currentProject else { return }
        let folder = URL(fileURLWithPath: project.resolvedPath(home: home), isDirectory: true)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            Log.write("start nofolder")
            return
        }
        Log.write("start")
        if let iterm = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.itermBundleID) {
            NSWorkspace.shared.open([folder], withApplicationAt: iterm, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                Log.write(error == nil ? "start iterm ok" : "start iterm failed")
            }
        } else {
            Log.write("start iterm missing")
        }
        openInCursor()
    }

    var projectNames: [String] { projects.map(\.name) }

    private func openInCursor() {
        guard let project = currentProject else { return }
        let path = project.resolvedPath(home: home)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            Log.write("carryon open nofolder")
            return
        }
        guard let cursor = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.cursorBundleID) else {
            Log.write("carryon open missing")
            showOpenFailed()
            return
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        NSWorkspace.shared.open([folder], withApplicationAt: cursor, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            Log.write(error == nil ? "carryon open ok" : "carryon open failed")
        }
    }

    /// "Cursor를 찾을 수 없습니다" for 4 s; another press starts the 4 s again.
    private func showOpenFailed() {
        openFailedTimer?.invalidate()
        openFailed = true
        push()
        let t = Timer(timeInterval: Self.openFailedSeconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.openFailedTimer = nil
                self.openFailed = false
                self.push()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        openFailedTimer = t
    }

    // MARK: git

    /// Reads off the main thread. A request during a read of the same project is covered by that read;
    /// one for another project waits for it to end.
    private func readGit() {
        guard visible, let project = currentProject else { return }
        if let reading {
            if reading != project { readAgain = true }
            return
        }
        reading = project
        let path = project.resolvedGitPath(home: home)
        gitQueue.async { [weak self] in
            let state = GitReader.read(repoPath: path)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.gitAnswered(state, for: project) }
            }
        }
    }

    private func gitAnswered(_ state: RepoState, for project: Project) {
        reading = nil
        if project == currentProject { apply(state) } // an answer for a project no longer shown is dropped
        if readAgain {
            readAgain = false
            readGit()
        }
    }

    /// A timed-out read is logged as `slow` but keeps what was read before, so a slow repository is not shown as missing.
    private func apply(_ state: RepoState) {
        let word: String
        switch state {
        case .timedOut: word = "slow"
        case .ok: word = "ok"
        case .notARepo: word = "norepo"
        case .denied: word = "denied"
        }
        if word != loggedGitWord {
            loggedGitWord = word
            Log.write("carryon git state=\(word)")
        }
        guard state != .timedOut else { return }
        repo = state
        push()
    }

    // MARK: output

    private func push() {
        defer { onProjectShown?() }
        deliver(CarryOnView.payload(project: currentProject, projectCount: projects.count,
                                    memo: currentProject.flatMap { data.memos[$0.name] }, repo: repo,
                                    editing: editing, openFailed: openFailed, now: Date(), calendar: .current))
    }

    /// Writes the whole file; after a failure the next save writes everything again.
    @discardableResult
    private func save() -> Bool {
        do {
            try CarryOnStore.save(data, to: file, keepBroken: keepBroken)
            keepBroken = false
            return true
        } catch {
            Log.write("carryon save failed")
            return false
        }
    }
}
