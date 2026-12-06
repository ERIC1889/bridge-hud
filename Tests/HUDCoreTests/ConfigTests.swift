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
    @Test func badProjectEntriesAreSkipped() {
        let json = #"{"scale":0.8,"projects":[{"name":" Example / 백엔드 ","path":"~/dev/example"},{"name":"","path":"/x"},{"name":"A","path":"  "},{"name":"Example / 백엔드","path":"/other"},{"name":7,"path":"/y"},"junk"]}"#
        let loaded = Config.load(from: Data(json.utf8))
        #expect(loaded.problem == nil)
        #expect(loaded.config.scale == 0.8)
        #expect(loaded.config.projects == [Project(name: "Example / 백엔드", path: "~/dev/example")])
    }
    @Test func projectsOfTheWrongTypeMeanNoProjects() {
        let loaded = Config.load(from: Data(#"{"projects":"x","scale":0.8}"#.utf8))
        #expect(loaded.problem == nil)
        #expect(loaded.config.projects == [])
        #expect(loaded.config.scale == 0.8)
    }
    @Test func atMostTwelveProjectsAndFortyCharacterNames() {
        let many = (1...15).map { #"{"name":"p\#($0)","path":"/p\#($0)"}"# }.joined(separator: ",")
        let long = String(repeating: "가", count: 50)
        let loaded = Config.load(from: Data(#"{"projects":[{"name":"\#(long)","path":"/l"},\#(many)]}"#.utf8))
        #expect(loaded.config.projects.count == 12)
        #expect(loaded.config.projects[0].name == String(repeating: "가", count: 40))
    }
    @Test func pathsStartingWithTildeStartAtHome() {
        #expect(Project(name: "a", path: "~/dev/my app").resolvedPath(home: "/Users/u") == "/Users/u/dev/my app")
        #expect(Project(name: "a", path: "~").resolvedPath(home: "/Users/u") == "/Users/u")
        #expect(Project(name: "a", path: "/abs/한글").resolvedPath(home: "/Users/u") == "/abs/한글")
        #expect(Project(name: "a", path: "~other/x").resolvedPath(home: "/Users/u") == "~other/x")
    }
}
