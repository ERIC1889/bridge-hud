import AppKit
import ImageIO
import HUDCore

/// The capture folder (`~/Pictures/Captures`) as the HUD and the menu bar list show it, and everything done to a
/// capture: taking one, copying it, opening it, sending it to the Trash, keeping it and releasing it.
/// Nothing is ever deleted: files go to the Trash or are moved inside the folder, and only files inside it.
/// The page names a capture by a short id; the app looks the file up in the list it sent, so the page can never name
/// a file of its own. The log gets fixed words and numbers only: no file names.
@MainActor
final class CaptureController {
    private struct Thumb: Sendable {
        let stamp: Date
        let src: String
    }

    /// The menu bar list shows five pictures, the desktop the first four of them.
    nonisolated static let listCount = 5
    nonisolated private static let thumbPixels = 360
    private static let noteSeconds: TimeInterval = 1.5
    private static let copiedNote = "복사했습니다"
    private static let emptyNote = "아직 캡처가 없습니다"

    private let root: URL
    private let deliver: ([String: Any]) -> Void
    private var keepDays: Int
    private var copyOnShoot: Bool
    private var watcher: FileWatcher?
    private var all: [Capture] = []
    private var thumbs: [String: Thumb] = [:]
    /// The ids the page was given, and the file each stands for.
    private var shown: [String: URL] = [:]
    private var hasScanned = false
    private var scanning = false
    private var scanAgain = false
    private var visible = false
    private var stale = true
    private var shooting = false
    private var note: (id: String, text: String)?
    private var noteTimer: Timer?
    private var minuteTimer: Timer?
    private var cleanTimer: Timer?
    /// "보관" was pressed on this file: the app asks for a name and a project, then calls `keep`.
    var onKeepRequested: ((URL) -> Void)?

    init(home: String, keepDays: Int?, copyOnShoot: Bool, deliver: @escaping ([String: Any]) -> Void) {
        root = CaptureRules.root(home: home)
        self.keepDays = CaptureRules.keepDays(keepDays)
        self.copyOnShoot = copyOnShoot
        self.deliver = deliver
    }

    var folder: URL { root }

    /// Makes the folder, starts watching it, and cleans up now and then every hour.
    func start() {
        guard makeFolder() else { return }
        watcher = FileWatcher(paths: [root], latency: 0.4) { [weak self] in
            MainActor.assumeIsolated { self?.folderChanged() }
        }
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.clean() } }
        t.tolerance = 300
        RunLoop.main.add(t, forMode: .common)
        cleanTimer = t
        clean()
        rescan()
    }

    func setSettings(keepDays: Int?, copyOnShoot: Bool) {
        let days = CaptureRules.keepDays(keepDays)
        self.copyOnShoot = copyOnShoot
        guard days != self.keepDays else { return }
        self.keepDays = days
        clean()
        push()
    }

    /// Something can see the list (the HUD is uncovered, or the menu bar list is open): it is read again when the
    /// folder changed meanwhile, and the "2분 전" labels move on once a minute.
    func setVisible(_ on: Bool) {
        guard on != visible else { return }
        visible = on
        minuteTimer?.invalidate()
        minuteTimer = nil
        guard on else { return }
        if stale { rescan() } else { push() }
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.push() } }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        minuteTimer = t
    }

    /// A new or reloaded page has nothing yet.
    func pageReady() { push() }

    // MARK: messages from the page

    /// True when the message was one of the capture actions.
    func handle(_ msg: [String: Any]) -> Bool {
        guard let type = msg["type"] as? String, type.hasPrefix("capture.") else { return false }
        let id = msg["id"] as? String
        let file = id.flatMap { shown[$0] }.flatMap { usable($0) ? $0 : nil }
        switch type {
        case "capture.shoot": shoot()
        case "capture.folder": openFolder()
        case "capture.copy":
            guard let id, let file else { break }
            if copyImage(at: file) { show(note: Self.copiedNote, on: id) }
        case "capture.open":
            guard let file else { break }
            Log.write("capture open")
            NSWorkspace.shared.open(file)
        case "capture.trash":
            guard let file else { break }
            trash(file)
        case "capture.keep":
            guard let file else { break }
            onKeepRequested?(file)
        case "capture.release":
            guard let file else { break }
            release(file)
        default: break
        }
        return true
    }

    /// The file a page id stands for, for a drag that starts on its picture.
    func file(for id: String) -> URL? { shown[id].flatMap { usable($0) ? $0 : nil } }

    /// Still there, a plain file, and inside the capture folder.
    private func usable(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return CaptureRules.isInside(url, root: root) && FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && !isDirectory.boolValue
    }

    // MARK: taking a capture

    /// The Mac's own selection: drag an area, or press space and pick a window; Esc saves nothing.
    func shoot() {
        guard !shooting, makeFolder() else { return }
        let named = root.appendingPathComponent(CaptureRules.fileName(at: Date(), calendar: .current))
        let file = CaptureRules.releaseURL(root: root, file: named) { FileManager.default.fileExists(atPath: $0.path) }
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        tool.arguments = ["-i", file.path]
        tool.standardInput = FileHandle.nullDevice
        tool.standardOutput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        tool.terminationHandler = { [weak self] ended in
            let status = ended.terminationStatus
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.shot(file, status: status) } }
        }
        do {
            try tool.run()
            shooting = true
            // Without the Mac's permission to record the screen the tool ends at once with nothing saved.
            // Asking whether it is there shows no dialog.
            Log.write("capture shoot access=\(CGPreflightScreenCaptureAccess() ? 1 : 0)")
        } catch {
            Log.write("capture shoot failed")
        }
    }

    private func shot(_ file: URL, status: Int32) {
        shooting = false
        guard usable(file) else {
            // Esc and a refused shot both leave no file; the tool's exit number tells them apart in the log.
            Log.write("capture cancelled status=\(status)")
            return
        }
        Log.write("capture saved")
        if copyOnShoot { _ = copyImage(at: file) }
        rescan()
    }

    // MARK: using a capture

    /// The picture itself goes to the clipboard, as PNG, so it pastes wherever a screenshot pastes.
    private func copyImage(at file: URL) -> Bool {
        guard let data = Self.pngData(of: file) else {
            Log.write("capture copy failed")
            return false
        }
        let board = NSPasteboard.general
        board.clearContents()
        let copied = board.setData(data, forType: .png)
        Log.write(copied ? "capture copied" : "capture copy failed")
        return copied
    }

    private static func pngData(of file: URL) -> Data? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        if file.pathExtension.lowercased() == "png" { return data }
        guard let image = NSBitmapImageRep(data: data) else { return nil }
        return image.representation(using: .png, properties: [:])
    }

    private func openFolder() {
        guard makeFolder() else { return }
        Log.write("capture folder open")
        NSWorkspace.shared.open(root)
    }

    private func trash(_ file: URL) {
        do {
            try FileManager.default.trashItem(at: file, resultingItemURL: nil)
            Log.write("capture trashed")
        } catch {
            Log.write("capture trash failed")
        }
        rescan()
    }

    /// Moves the capture under `Keep/` (or `Keep/<project>/`), under `name` when one was typed. A file already
    /// there is never replaced: the new one gets a number.
    func keep(_ file: URL, name: String?, project: String?) {
        guard usable(file) else { return }
        let target = CaptureRules.keepURL(root: root, file: file, name: name, project: project) { FileManager.default.fileExists(atPath: $0.path) }
        move(file, to: target, word: "kept")
    }

    private func release(_ file: URL) {
        let target = CaptureRules.releaseURL(root: root, file: file) { FileManager.default.fileExists(atPath: $0.path) }
        move(file, to: target, word: "released")
    }

    private func move(_ file: URL, to target: URL, word: String) {
        do {
            guard CaptureRules.isInside(target, root: root) else { throw CocoaError(.fileWriteInvalidFileName) }
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: file, to: target) // fails when the name was taken meanwhile
            Log.write("capture \(word)")
        } catch {
            Log.write("capture move failed")
        }
        rescan()
    }

    private func show(note text: String, on id: String) {
        note = (id, text)
        noteTimer?.invalidate()
        let t = Timer(timeInterval: Self.noteSeconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.note = nil
                self?.push()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        noteTimer = t
        push()
    }

    // MARK: the folder

    private func makeFolder() -> Bool {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            return true
        } catch {
            Log.write("capture folder failed")
            return false
        }
    }

    private func folderChanged() {
        if visible { rescan() } else { stale = true }
    }

    /// Reads the folder and makes the small pictures off the main thread; one read at a time.
    private func rescan() {
        guard !scanning else {
            scanAgain = true
            return
        }
        scanning = true
        stale = false
        let root = self.root, known = thumbs
        Task { [weak self] in
            let (all, thumbs) = await Self.read(root: root, known: known)
            self?.scanned(all, thumbs: thumbs)
        }
    }

    /// Off the main thread. A picture already made for a file that has not changed since is used again.
    nonisolated private static func read(root: URL, known: [String: Thumb]) async -> ([Capture], [String: Thumb]) {
        let all = CaptureRules.scan(root: root)
        var made: [String: Thumb] = [:]
        for capture in CaptureRules.recent(all, limit: listCount + 3) {
            let path = capture.url.path
            let stamp = (try? capture.url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? capture.taken
            if let old = known[path], old.stamp == stamp {
                made[path] = old
            } else if let src = thumbnail(of: capture.url) {
                made[path] = Thumb(stamp: stamp, src: src)
            }
        }
        return (all, made)
    }

    private func scanned(_ all: [Capture], thumbs: [String: Thumb]) {
        scanning = false
        let countChanged = all.count != self.all.count
        self.all = all
        self.thumbs = thumbs
        if !hasScanned || countChanged { Log.write("capture list count=\(all.count)") }
        hasScanned = true
        push()
        if scanAgain {
            scanAgain = false
            rescan()
        }
    }

    /// `{summary, empty, items: [{id, src, label, kept}]}`. A file whose picture cannot be made (still being written,
    /// not an image after all) is left out until it can. Nothing is sent before the first read: the page keeps its
    /// sample until then.
    private func push() {
        guard hasScanned else { return }
        let now = Date()
        var ids: [String: URL] = [:]
        var items: [[String: Any]] = []
        for capture in CaptureRules.recent(all, limit: all.count) {
            guard let thumb = thumbs[capture.url.path] else { continue }
            let id = Self.id(for: capture.url)
            ids[id] = capture.url
            items.append(["id": id, "src": thumb.src, "kept": capture.kept,
                          "label": note?.id == id ? note?.text ?? "" : CaptureRules.label(capture, now: now)])
            if items.count == Self.listCount { break }
        }
        shown = ids
        deliver(["summary": CaptureRules.summary(all, now: now, days: keepDays), "items": items,
                 "empty": items.isEmpty ? Self.emptyNote : ""])
    }

    /// A short name for a file that says nothing about it: FNV-1a over its path.
    private static func id(for url: URL) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in url.path.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }

    /// A JPEG at most `thumbPixels` on its long side, as a data address the page can show.
    nonisolated private static func thumbnail(of file: URL) -> String? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: thumbPixels, kCGImageSourceShouldCacheImmediately: true]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let data = NSMutableData()
        guard let out = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary)
        guard CGImageDestinationFinalize(out) else { return nil }
        return "data:image/jpeg;base64," + (data as Data).base64EncodedString()
    }

    // MARK: cleaning up

    /// Captures in the top folder older than the setting go to the Trash. Kept ones, sub-folders and files that are
    /// not images are never touched (`CaptureRules.scan` and `expired` decide), and nothing is deleted for good.
    private func clean() {
        let root = self.root, days = keepDays
        Task { [weak self] in
            let moved = await Self.trashExpired(root: root, days: days)
            guard moved > 0 else { return }
            Log.write("capture cleaned n=\(moved)")
            self?.rescan()
        }
    }

    /// Off the main thread; returns how many files went to the Trash.
    nonisolated private static func trashExpired(root: URL, days: Int) async -> Int {
        var moved = 0
        for capture in CaptureRules.expired(CaptureRules.scan(root: root), now: Date(), days: days)
        where !capture.kept && CaptureRules.isInside(capture.url, root: root) {
            if (try? FileManager.default.trashItem(at: capture.url, resultingItemURL: nil)) != nil { moved += 1 }
        }
        return moved
    }
}
