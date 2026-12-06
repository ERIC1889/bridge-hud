import Testing
import Foundation
@testable import HUDCore

@Suite struct ConfigTests {
    @Test func missingFileGivesDefaults() {
        let r = Config.load(from: nil)
        #expect(r.config == .default)
        #expect(r.config.launchAtLogin == true)
        #expect(r.problem == nil)
    }
    @Test func knownKeysAreReadAndUnknownKeysIgnored() {
        let r = Config.load(from: Data(#"{"launchAtLogin":false,"tokenRingMax":800000,"later":1}"#.utf8))
        #expect(r.config.launchAtLogin == false)
        #expect(r.config.tokenRingMax == 800000)
        #expect(r.config.webRoot == nil)
        #expect(r.problem == nil)
    }
    @Test func brokenJSONFallsBackToDefaults() {
        let r = Config.load(from: Data("{broken".utf8))
        #expect(r.config == .default)
        #expect(r.problem == "설정 파일을 읽을 수 없습니다")
    }
    @Test func scaleDefaultsAndIsClamped() {
        func scale(_ json: String?) -> Double {
            Config.load(from: json.map { Data($0.utf8) }).config.scale
        }
        #expect(scale(nil) == 0.85)
        #expect(scale("{}") == 0.85)
        #expect(scale(#"{"scale": 0.9}"#) == 0.9)
        #expect(scale(#"{"scale": 0.2}"#) == 0.7)
        #expect(scale(#"{"scale": 3}"#) == 1.0)
        #expect(Config(scale: 5).scale == 1.0)
    }
}
