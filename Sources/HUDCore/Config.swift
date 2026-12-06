import Foundation

public struct Project: Codable, Equatable, Sendable {
    public var name: String
    /// The folder that is opened (in Cursor).
    public var path: String
    /// The folder git is read in when it is not `path`: absolute, "~/…", or relative to `path`.
    public var git: String?

    public init(name: String, path: String, git: String? = nil) {
        self.name = name
        self.path = path
        self.git = git
    }

    private enum CodingKeys: String, CodingKey { case name, path, git }

    /// A `git` of the wrong type is ignored; the entry still counts.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        path = try c.decode(String.self, forKey: .path)
        git = (try? c.decodeIfPresent(String.self, forKey: .git)) ?? nil
    }

    /// "~" and "~/x" start at `home`; anything else is returned as it is.
    public func resolvedPath(home: String) -> String { Project.expand(path, home: home) }

    /// Where git is read: `git` when given (a relative one is inside `path`), else `path`.
    public func resolvedGitPath(home: String) -> String {
        let root = resolvedPath(home: home)
        guard let git else { return root }
        if git == "~" || git.hasPrefix("~/") || git.hasPrefix("/") { return Project.expand(git, home: home) }
        return root.hasSuffix("/") ? root + git : root + "/" + git
    }

    private static func expand(_ path: String, home: String) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + String(path.dropFirst(1)) }
        return path
    }
}

public struct Config: Codable, Equatable, Sendable {
    public var webRoot: String?
    public var launchAtLogin: Bool
    public var tokenRingMax: Int?
    /// The https address of the fixtures calendar; nil or anything else means the default (`FixtureFeed.url`).
    public var fixtureFeed: String?
    /// The input window's shortcut, like "ctrl+alt+l"; nil or anything unreadable means the default (`HotKeySpec.from`).
    public var hotkey: String?
    /// The Notion page quick memos go to: its address or its id (`Notion.pageID`). The integration key is never here.
    public var notionPage: String?
    /// Days a capture stays before the automatic clean-up sends it to the Trash; nil or out of range means the
    /// default (`CaptureRules.keepDays`).
    public var captureKeepDays: Int?
    /// Whether a capture taken with the HUD's button is also copied to the clipboard.
    public var captureCopy: Bool
    /// Overall HUD size factor, kept within `scaleRange`.
    public var scale: Double
    /// How many desktop icons stand one under the other at the right edge of the screen: the HUD's right column
    /// starts under them. 0 when there are none. Kept within `desktopIconsRange`.
    public var desktopIcons: Int
    /// Registered projects: trimmed, no empty name or path, an empty `git` dropped, names cut to `maxProjectNameLength`,
    /// first of a name wins, at most `maxProjects`.
    public var projects: [Project]

    public static let maxProjects = 12
    public static let maxProjectNameLength = 40
    public static let defaultScale: Double = 0.75
    public static let scaleRange: ClosedRange<Double> = 0.7...1.0
    public static let defaultDesktopIcons = 3
    public static let desktopIconsRange = 0...5

    public init(webRoot: String? = nil, launchAtLogin: Bool = true, tokenRingMax: Int? = nil,
                scale: Double = Config.defaultScale, projects: [Project] = [], fixtureFeed: String? = nil,
                hotkey: String? = nil, notionPage: String? = nil, captureKeepDays: Int? = nil, captureCopy: Bool = true,
                desktopIcons: Int = Config.defaultDesktopIcons) {
        self.desktopIcons = Config.clampIcons(desktopIcons)
        self.captureKeepDays = captureKeepDays
        self.captureCopy = captureCopy
        self.fixtureFeed = fixtureFeed
        self.hotkey = hotkey
        self.notionPage = notionPage
        self.webRoot = webRoot
        self.launchAtLogin = launchAtLogin
        self.tokenRingMax = tokenRingMax
        self.scale = Config.clampScale(scale)
        self.projects = Config.cleanProjects(projects)
    }

    public static let `default` = Config()

    private enum CodingKeys: String, CodingKey { case webRoot, launchAtLogin, tokenRingMax, scale, projects, fixtureFeed, hotkey, notionPage, captureKeepDays, captureCopy, desktopIcons }

    private static func clampIcons(_ n: Int) -> Int {
        min(desktopIconsRange.upperBound, max(desktopIconsRange.lowerBound, n))
    }

    private static func clampScale(_ v: Double) -> Double {
        min(scaleRange.upperBound, max(scaleRange.lowerBound, v))
    }

    /// Decodes one list entry without failing the whole list.
    private struct LossyProject: Decodable {
        let project: Project?
        init(from decoder: Decoder) throws { project = try? Project(from: decoder) }
    }

    private static func cleanProjects(_ list: [Project]) -> [Project] {
        var seen = Set<String>()
        // Two names that are written to the same journal file ("A/B" and "A:B", "web" and "Web" on a disk that
        // does not tell capitals apart) would show and send each other's records: the first one stays.
        var files = Set<String>()
        var result: [Project] = []
        for item in list {
            let name = String(item.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxProjectNameLength))
            let path = item.path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !path.isEmpty, !seen.contains(name),
                  files.insert(Journal.fileName(for: name).lowercased()).inserted else { continue }
            seen.insert(name)
            let git = item.git?.trimmingCharacters(in: .whitespacesAndNewlines)
            result.append(Project(name: name, path: path, git: (git ?? "").isEmpty || git == path ? nil : git))
            if result.count == maxProjects { break }
        }
        return result
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        webRoot = try c.decodeIfPresent(String.self, forKey: .webRoot)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        tokenRingMax = try c.decodeIfPresent(Int.self, forKey: .tokenRingMax)
        fixtureFeed = (try? c.decodeIfPresent(String.self, forKey: .fixtureFeed)) ?? nil
        hotkey = (try? c.decodeIfPresent(String.self, forKey: .hotkey)) ?? nil
        notionPage = (try? c.decodeIfPresent(String.self, forKey: .notionPage)) ?? nil
        captureKeepDays = (try? c.decodeIfPresent(Int.self, forKey: .captureKeepDays)) ?? nil
        captureCopy = ((try? c.decodeIfPresent(Bool.self, forKey: .captureCopy)) ?? nil) ?? true
        scale = Config.clampScale(try c.decodeIfPresent(Double.self, forKey: .scale) ?? Config.defaultScale)
        desktopIcons = Config.clampIcons(((try? c.decodeIfPresent(Int.self, forKey: .desktopIcons)) ?? nil) ?? Config.defaultDesktopIcons)
        let entries = (try? c.decodeIfPresent([LossyProject].self, forKey: .projects)) ?? nil
        projects = Config.cleanProjects((entries ?? []).compactMap(\.project))
    }

    /// `nil` data means the file does not exist: defaults, no problem.
    public static func load(from data: Data?) -> (config: Config, problem: String?) {
        guard let data else { return (.default, nil) }
        do {
            return (try JSONDecoder().decode(Config.self, from: data), nil)
        } catch {
            return (.default, "설정 파일을 읽을 수 없습니다")
        }
    }
}
