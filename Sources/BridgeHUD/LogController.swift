import AppKit
import HUDCore

/// The Log widget: the newest records of the project Carry on shows, read from that project's journal file.
/// The log gets fixed words and numbers only, never a record's text or a project's name.
@MainActor
final class LogController {
    private let home: String
    private let deliver: ([String: Any]) -> Void
    private var project: String?
    private var hotkey = ""
    private(set) var records: [Record] = []
    private var visible = false
    private var watcher: FileWatcher?
    private var minuteTimer: Timer?

    /// "기록하기" was pressed.
    var onWrite: (() -> Void)?
    /// The records that are shown changed (another project, a new record, the file edited by hand).
    var onRecordsChanged: (() -> Void)?

    init(home: String, deliver: @escaping ([String: Any]) -> Void) {
        self.home = home
        self.deliver = deliver
    }

    /// Watches the journal folder: the files may be edited by hand.
    func start() {
        let dir = Journal.dir(home: home)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        watcher = FileWatcher(paths: [dir], latency: 0.5) { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func setProject(_ name: String?) {
        guard name != project else { return }
        project = name
        reload()
    }

    func setHotkey(_ label: String) {
        guard label != hotkey else { return }
        hotkey = label
        push()
    }

    /// While something shows the Log, its times are brought up to date once a minute ("12:02" becomes "어제 12:02").
    func setVisible(_ on: Bool) {
        guard on != visible else { return }
        visible = on
        minuteTimer?.invalidate()
        minuteTimer = nil
        guard on else { return }
        push()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.push() } }
        RunLoop.main.add(t, forMode: .common)
        minuteTimer = t
    }

    func pageReady() { push() }

    /// Reads the project's journal again. The file is small (a line per record, read up to `Journal.maxBytes`).
    func reload() {
        let next = project.map { Journal.read(Journal.file(home: home, project: $0), calendar: .current) } ?? []
        let changed = next != records
        records = next
        push()
        if changed { onRecordsChanged?() }
    }

    func handle(_ msg: [String: Any]) -> Bool {
        switch msg["type"] as? String {
        case "log.write":
            if project != nil { onWrite?() }
            return true
        case "log.open":
            openFile()
            return true
        default:
            return false
        }
    }

    /// The count was pressed: the journal opens in the Mac's app for Markdown files, to be read or edited there.
    private func openFile() {
        guard let project else { return }
        let file = Journal.file(home: home, project: project)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        Log.write(NSWorkspace.shared.open(file) ? "log open" : "log open failed")
    }

    private func push() {
        deliver(LogView.payload(project: project, records: records, hotkey: hotkey, now: Date(), calendar: .current))
    }
}
