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
        #expect(scale(nil) == 0.75)
        #expect(scale("{}") == 0.75)
        #expect(scale(#"{"scale": 0.9}"#) == 0.9)
        #expect(scale(#"{"scale": 0.2}"#) == 0.7)
        #expect(scale(#"{"scale": 3}"#) == 1.0)
        #expect(Config(scale: 5).scale == 1.0)
    }
    @Test func theDesktopIconCountDefaultsToThreeAndIsClamped() {
        func icons(_ json: String?) -> Int { Config.load(from: json.map { Data($0.utf8) }).config.desktopIcons }
        #expect(icons(nil) == 3 && icons("{}") == 3)
        #expect(icons(#"{"desktopIcons": 0}"#) == 0)
        #expect(icons(#"{"desktopIcons": 4}"#) == 4)
        #expect(icons(#"{"desktopIcons": 40}"#) == 5)
        #expect(icons(#"{"desktopIcons": -2}"#) == 0)
        #expect(icons(#"{"desktopIcons": "many"}"#) == 3)
        #expect(Config(desktopIcons: 9).desktopIcons == 5)
    }
    @Test func badProjectEntriesAreSkipped() {
        let json = #"{"scale":0.8,"projects":[{"name":" Example / 백엔드 ","path":"~/dev/example"},{"name":"","path":"/x"},{"name":"A","path":"  "},{"name":"Example / 백엔드","path":"/other"},{"name":7,"path":"/y"},"junk"]}"#
        let loaded = Config.load(from: Data(json.utf8))
        #expect(loaded.problem == nil)
        #expect(loaded.config.scale == 0.8)
        #expect(loaded.config.projects == [Project(name: "Example / 백엔드", path: "~/dev/example")])
    }
    @Test func aProjectWhoseRecordsWouldLandInAnothersFileIsSkipped() {
        // "A/B" and "A:B" are written to the same journal file, and so are "web" and "Web" on this disk.
        let json = #"{"projects":[{"name":"A/B","path":"/1"},{"name":"A:B","path":"/2"},{"name":"web","path":"/3"},{"name":"Web","path":"/4"},{"name":"api.","path":"/5"},{"name":"api","path":"/6"},{"name":"C","path":"/7"}]}"#
        #expect(Config.load(from: Data(json.utf8)).config.projects.map(\.name) == ["A/B", "web", "api.", "C"])
    }
    @Test func gitFolderCanDifferFromTheFolderToOpen() {
        let json = #"{"projects":[{"name":"A","path":"~/dev/a","git":"~/dev/a/server"},{"name":"B","path":"/b","git":" api "},{"name":"C","path":"/c"},{"name":"D","path":"/d","git":"  "},{"name":"E","path":"/e","git":7},{"name":"F","path":"/f","git":"/elsewhere/f"},{"name":"G","path":"/g","git":"/g"}]}"#
        let ps = Config.load(from: Data(json.utf8)).config.projects
        #expect(ps.map(\.name) == ["A", "B", "C", "D", "E", "F", "G"])
        #expect(ps[0].resolvedPath(home: "/Users/u") == "/Users/u/dev/a")
        #expect(ps[0].resolvedGitPath(home: "/Users/u") == "/Users/u/dev/a/server")
        #expect(ps[1].resolvedGitPath(home: "/Users/u") == "/b/api")
        #expect(ps[1].resolvedPath(home: "/Users/u") == "/b")
        #expect(ps[2].git == nil && ps[2].resolvedGitPath(home: "/Users/u") == "/c")
        #expect(ps[3].git == nil)
        #expect(ps[4].git == nil && ps[4].resolvedGitPath(home: "/Users/u") == "/e")
        #expect(ps[5].resolvedGitPath(home: "/Users/u") == "/elsewhere/f")
        #expect(ps[6].git == nil)
        #expect(Project(name: "a", path: "~", git: "x").resolvedGitPath(home: "/Users/u") == "/Users/u/x")
        #expect(Config(projects: [Project(name: "a", path: "/a")]) != Config(projects: [Project(name: "a", path: "/a", git: "s")]))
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
