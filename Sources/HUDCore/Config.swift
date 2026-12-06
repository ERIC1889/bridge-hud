import Foundation

public struct Project: Codable, Equatable, Sendable {
    public var name: String
    public var path: String

    public init(name: String, path: String) {
        self.name = name
        self.path = path
    }

    /// "~" and "~/x" start at `home`; anything else is returned as it is.
    public func resolvedPath(home: String) -> String {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + String(path.dropFirst(1)) }
        return path
    }
}

public struct Config: Codable, Equatable, Sendable {
    public var webRoot: String?
    public var launchAtLogin: Bool
    public var tokenRingMax: Int?
    /// Overall HUD size factor, kept within `scaleRange`.
    public var scale: Double
    /// Registered projects: trimmed, no empty name or path, names cut to `maxProjectNameLength`,
    /// first of a name wins, at most `maxProjects`.
    public var projects: [Project]

    public static let maxProjects = 12
    public static let maxProjectNameLength = 40
    public static let defaultScale: Double = 0.85
    public static let scaleRange: ClosedRange<Double> = 0.7...1.0

    public init(webRoot: String? = nil, launchAtLogin: Bool = true, tokenRingMax: Int? = nil,
                scale: Double = Config.defaultScale, projects: [Project] = []) {
        self.webRoot = webRoot
        self.launchAtLogin = launchAtLogin
        self.tokenRingMax = tokenRingMax
        self.scale = Config.clampScale(scale)
        self.projects = Config.cleanProjects(projects)
    }

    public static let `default` = Config()

    private enum CodingKeys: String, CodingKey { case webRoot, launchAtLogin, tokenRingMax, scale, projects }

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
        var result: [Project] = []
        for item in list {
            let name = String(item.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxProjectNameLength))
            let path = item.path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !path.isEmpty, seen.insert(name).inserted else { continue }
            result.append(Project(name: name, path: path))
            if result.count == maxProjects { break }
        }
        return result
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        webRoot = try c.decodeIfPresent(String.self, forKey: .webRoot)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        tokenRingMax = try c.decodeIfPresent(Int.self, forKey: .tokenRingMax)
        scale = Config.clampScale(try c.decodeIfPresent(Double.self, forKey: .scale) ?? Config.defaultScale)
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
