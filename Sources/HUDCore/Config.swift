import Foundation

public struct Config: Codable, Equatable, Sendable {
    public var webRoot: String?
    public var launchAtLogin: Bool
    public var tokenRingMax: Int?
    /// Overall HUD size factor, kept within `scaleRange`.
    public var scale: Double

    public static let defaultScale: Double = 0.85
    public static let scaleRange: ClosedRange<Double> = 0.7...1.0

    public init(webRoot: String? = nil, launchAtLogin: Bool = true, tokenRingMax: Int? = nil,
                scale: Double = Config.defaultScale) {
        self.webRoot = webRoot
        self.launchAtLogin = launchAtLogin
        self.tokenRingMax = tokenRingMax
        self.scale = Config.clampScale(scale)
    }

    public static let `default` = Config()

    private enum CodingKeys: String, CodingKey { case webRoot, launchAtLogin, tokenRingMax, scale }

    private static func clampScale(_ v: Double) -> Double {
        min(scaleRange.upperBound, max(scaleRange.lowerBound, v))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        webRoot = try c.decodeIfPresent(String.self, forKey: .webRoot)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        tokenRingMax = try c.decodeIfPresent(Int.self, forKey: .tokenRingMax)
        scale = Config.clampScale(try c.decodeIfPresent(Double.self, forKey: .scale) ?? Config.defaultScale)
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
