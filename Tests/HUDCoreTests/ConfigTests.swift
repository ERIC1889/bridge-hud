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
}
