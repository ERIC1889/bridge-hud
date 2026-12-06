import Foundation

/// One capture on disk.
public struct Capture: Equatable, Sendable {
    public var url: URL
    public var taken: Date
    /// When it came into the folder it is in, when the Mac knows: later than `taken` for a capture put back from the
    /// Trash, moved or copied in, or released. The clean-up counts its days from the later of the two.
    public var arrived: Date?
    /// It lies under `Keep/`: never cleaned up automatically.
    public var kept: Bool
    /// The folder under `Keep/` it is in, when it was kept for a project.
    public var project: String?

    public init(url: URL, taken: Date, kept: Bool = false, project: String? = nil, arrived: Date? = nil) {
        self.url = url
        self.taken = taken
        self.arrived = arrived
        self.kept = kept
        self.project = project
    }
}

/// The rules of the capture folder: what counts as a capture, what is cleaned up, where a kept one goes.
/// Nothing here deletes anything; the app sends files to the Trash and only the ones `expired` names.
public enum CaptureRules {
    public static let keepFolder = "Keep"
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif"]
    public static let defaultKeepDays = 7
    public static let keepDaysRange = 1...365
    public static let maxNameLength = 60
    /// Names the Mac and the HUD give a capture by themselves; a kept file with another name was named by the user.
    private static let defaultPrefixes = ["캡처 ", "스크린샷 ", "Screenshot ", "Screen Shot "]

    public static func root(home: String) -> URL {
        URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent("Pictures/Captures", isDirectory: true)
    }

    /// An image file that is not hidden (the Mac writes a capture under a hidden name first).
    public static func isCaptureName(_ name: String) -> Bool {
        !name.hasPrefix(".") && imageExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Days within `keepDaysRange`; anything else is the default.
    public static func keepDays(_ setting: Int?) -> Int {
        guard let setting, keepDaysRange.contains(setting) else { return defaultKeepDays }
        return setting
    }

    /// Every capture under `root`: its top folder (not kept), `Keep/` and the project folders inside `Keep/`.
    /// Only regular files count: no folders, no links, nothing hidden, nothing empty (still being written).
    public static func scan(root: URL) -> [Capture] {
        let keep = root.appendingPathComponent(keepFolder, isDirectory: true)
        var result = files(in: root).map { Capture(url: $0.url, taken: $0.taken, arrived: $0.arrived) }
        result += files(in: keep).map { Capture(url: $0.url, taken: $0.taken, kept: true, arrived: $0.arrived) }
        for folder in folders(in: keep) {
            result += files(in: folder).map {
                Capture(url: $0.url, taken: $0.taken, kept: true, project: folder.lastPathComponent, arrived: $0.arrived)
            }
        }
        return result
    }

    private static let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey, .fileSizeKey,
                                                    .creationDateKey, .contentModificationDateKey, .addedToDirectoryDateKey]

    private static func entries(in folder: URL) -> [(url: URL, values: URLResourceValues)] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys),
                                                                 options: [.skipsHiddenFiles])) ?? []
        return urls.compactMap { url in (try? url.resourceValues(forKeys: keys)).map { (url, $0) } }
    }

    private static func files(in folder: URL) -> [(url: URL, taken: Date, arrived: Date?)] {
        entries(in: folder).compactMap { url, values in
            guard values.isRegularFile == true, values.isSymbolicLink != true, (values.fileSize ?? 0) > 0,
                  isCaptureName(url.lastPathComponent),
                  let taken = values.creationDate ?? values.contentModificationDate else { return nil }
            return (url, taken, values.addedToDirectoryDate)
        }
    }

    private static func folders(in folder: URL) -> [URL] {
        entries(in: folder).compactMap { url, values in
            values.isDirectory == true && values.isSymbolicLink != true ? url : nil
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Newest first; captures taken at the same moment are ordered by name, so the list does not jump.
    public static func recent(_ all: [Capture], limit: Int) -> [Capture] {
        Array(all.sorted { $0.taken != $1.taken ? $0.taken > $1.taken : $0.url.path < $1.url.path }.prefix(max(0, limit)))
    }

    /// What the automatic clean-up sends to the Trash: captures in the top folder, taken more than `days` days ago
    /// and in that folder for as long (one put back from the Trash, moved in or released gets its days again).
    /// Kept ones never.
    public static func expired(_ all: [Capture], now: Date, days: Int) -> [Capture] {
        let limit = now.addingTimeInterval(-Double(keepDays(days)) * 86400)
        return all.filter { !$0.kept && max($0.taken, $0.arrived ?? $0.taken) < limit }
    }

    /// "최근 7일 12장": how many captures of the last `days` days there are, kept ones included.
    public static func summary(_ all: [Capture], now: Date, days: Int) -> String {
        let limit = now.addingTimeInterval(-Double(keepDays(days)) * 86400)
        return "최근 \(keepDays(days))일 \(all.filter { $0.taken >= limit }.count)장"
    }

    /// "방금", "2분 전", "1시간 전", "3일 전".
    public static func age(_ taken: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(taken))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(Int(seconds / 60))분 전" }
        if seconds < 86400 { return "\(Int(seconds / 3600))시간 전" }
        return "\(Int(seconds / 86400))일 전"
    }

    /// Under the picture: a kept capture the user named shows that name, everything else how long ago it was taken.
    public static func label(_ capture: Capture, now: Date) -> String {
        let base = (capture.url.lastPathComponent as NSString).deletingPathExtension
        if capture.kept, !defaultPrefixes.contains(where: base.hasPrefix) { return base }
        return age(capture.taken, now: now)
    }

    /// The name of a capture the HUD's button takes: "캡처 2026-12-07 14.32.05.png".
    public static func fileName(at date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "캡처 %04d-%02d-%02d %02d.%02d.%02d.png", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// A name typed by the user (or a project's name) as one path component: separators and control characters become
    /// "-", the ends lose spaces and dots, at most `maxNameLength` characters. Empty when nothing is left.
    public static func cleanName(_ raw: String) -> String {
        let mapped = String(raw.map { ch -> Character in
            ch == "/" || ch == ":" || ch == "\\" || ch.isNewline || ch.unicodeScalars.contains { $0.properties.generalCategory == .control } ? "-" : ch
        })
        return String(mapped.trimmingCharacters(in: CharacterSet(charactersIn: " .")).prefix(maxNameLength))
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    }

    /// Where a capture goes when it is kept: `Keep/` or `Keep/<project>/`, under the typed name when there is one,
    /// else under its own. A name already there gets " 2", " 3" …; `exists` says whether a place is taken.
    public static func keepURL(root: URL, file: URL, name: String?, project: String?, exists: (URL) -> Bool) -> URL {
        var folder = root.appendingPathComponent(keepFolder, isDirectory: true)
        let projectName = cleanName(project ?? "")
        if !projectName.isEmpty { folder.appendPathComponent(projectName, isDirectory: true) }
        let typed = cleanName(name ?? "")
        let base = typed.isEmpty ? (file.lastPathComponent as NSString).deletingPathExtension : typed
        return free(folder: folder, base: base, ext: file.pathExtension, exists: exists)
    }

    /// Where a kept capture goes when it is released: back to the top folder, under its name.
    public static func releaseURL(root: URL, file: URL, exists: (URL) -> Bool) -> URL {
        free(folder: root, base: (file.lastPathComponent as NSString).deletingPathExtension, ext: file.pathExtension, exists: exists)
    }

    private static func free(folder: URL, base: String, ext: String, exists: (URL) -> Bool) -> URL {
        func url(_ name: String) -> URL { folder.appendingPathComponent(ext.isEmpty ? name : name + "." + ext) }
        var candidate = url(base)
        var n = 2
        while exists(candidate), n < 10_000 {
            candidate = url("\(base) \(n)")
            n += 1
        }
        return candidate
    }

    /// Whether `url` lies inside `root` (after links are resolved): the app moves and trashes nothing outside it.
    /// A place that does not exist yet is judged by the nearest folder above it that does: links are only resolved
    /// for what exists, so a new file under a `Keep/` that is a link would otherwise pass as inside.
    public static func isInside(_ url: URL, root: URL) -> Bool {
        let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
        var existing = url.standardizedFileURL
        var missing: [String] = []
        while existing.path != "/", !FileManager.default.fileExists(atPath: existing.path) {
            missing.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        let path = missing.reduce(existing.resolvingSymlinksInPath()) { $0.appendingPathComponent($1) }.standardizedFileURL.path
        return path.hasPrefix(rootPath.hasSuffix("/") ? rootPath : rootPath + "/")
    }
}
