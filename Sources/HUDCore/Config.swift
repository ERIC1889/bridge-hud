import Foundation

public struct Config: Codable, Equatable, Sendable {
    public var webRoot: String?
    public var launchAtLogin: Bool
    public var tokenRingMax: Int?

    public init(webRoot: String? = nil, launchAtLogin: Bool = true, tokenRingMax: Int? = nil) {
        self.webRoot = webRoot
        self.launchAtLogin = launchAtLogin
        self.tokenRingMax = tokenRingMax
    }

    public static let `default` = Config()

    private enum CodingKeys: String, CodingKey { case webRoot, launchAtLogin, tokenRingMax }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        webRoot = try c.decodeIfPresent(String.self, forKey: .webRoot)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        tokenRingMax = try c.decodeIfPresent(Int.self, forKey: .tokenRingMax)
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
