import Testing
import Foundation
@testable import HUDCore

@Suite struct ConfigChangeTests {
    @Test func identicalConfigsChangeNothing() {
        let c = ConfigChange(from: .default, to: .default)
        #expect(c == ConfigChange(recreateWindow: false, scaleChanged: false, launchAtLoginChanged: false))
        #expect(c.isEmpty)
    }
    @Test func webRootChangeRecreatesWindow() {
        let c = ConfigChange(from: .default, to: Config(webRoot: "/x"))
        #expect(c.recreateWindow)
        #expect(!c.scaleChanged)
    }
    @Test func scaleChangeIsDetectedAfterClamping() {
        #expect(ConfigChange(from: .default, to: Config(scale: 0.7)).scaleChanged)
        #expect(!ConfigChange(from: Config(scale: 1.0), to: Config(scale: 4)).scaleChanged)
        // The room left for the desktop's icons moves the layout the same way.
        #expect(ConfigChange(from: .default, to: Config(desktopIcons: 1)).scaleChanged)
        #expect(!ConfigChange(from: Config(desktopIcons: 5), to: Config(desktopIcons: 9)).scaleChanged)
    }
    @Test func launchAtLoginChangeIsDetected() {
        let c = ConfigChange(from: .default, to: Config(launchAtLogin: false))
        #expect(c.launchAtLoginChanged)
        #expect(!c.recreateWindow)
    }
    @Test func shortcutAndNotionPageChanges() {
        let set = Config.load(from: Data(#"{"hotkey":"cmd+shift+space","notionPage":"https://www.notion.so/Memo-0123456789abcdef0123456789abcdef?pvs=4"}"#.utf8)).config
        #expect(set.hotkey == "cmd+shift+space")
        let c = ConfigChange(from: .default, to: set)
        #expect(c.hotkeyChanged && c.notionPageChanged && !c.isEmpty && !c.recreateWindow)
        // The same shortcut and the same page written another way change nothing.
        let same = Config.load(from: Data(#"{"hotkey":"Shift+Command+Space","notionPage":"01234567-89ab-cdef-0123-456789abcdef"}"#.utf8)).config
        #expect(ConfigChange(from: set, to: same).isEmpty)
        // An unreadable shortcut is the default; a wrong type is ignored and the rest of the file still counts.
        let bad = Config.load(from: Data(#"{"hotkey":"l","notionPage":7,"scale":0.8}"#.utf8))
        #expect(bad.problem == nil && bad.config.notionPage == nil && bad.config.scale == 0.8)
        let change = ConfigChange(from: .default, to: bad.config)
        #expect(!change.hotkeyChanged && !change.notionPageChanged && change.scaleChanged)
    }
    @Test func captureSettings() {
        #expect(Config.default.captureCopy && Config.default.captureKeepDays == nil)
        let set = Config.load(from: Data(#"{"captureKeepDays":14,"captureCopy":false}"#.utf8)).config
        #expect(set.captureKeepDays == 14 && !set.captureCopy)
        #expect(ConfigChange(from: .default, to: set).captureChanged)
        // Seven days written out is the default; a number out of range or of the wrong type is the default too.
        for text in [#"{"captureKeepDays":7}"#, #"{"captureKeepDays":0}"#, #"{"captureKeepDays":"soon","captureCopy":"yes"}"#] {
            let loaded = Config.load(from: Data(text.utf8))
            #expect(loaded.problem == nil)
            #expect(ConfigChange(from: .default, to: loaded.config).isEmpty)
        }
    }
    @Test func fixtureFeedChangeIsAChangeOfTheAddressFetched() {
        let other = Config.load(from: Data(#"{"fixtureFeed":"https://example.org/team.ics"}"#.utf8)).config
        #expect(other.fixtureFeed == "https://example.org/team.ics")
        let c = ConfigChange(from: .default, to: other)
        #expect(c.fixtureFeedChanged)
        #expect(!c.recreateWindow && !c.isEmpty)
        let bad = Config.load(from: Data(#"{"fixtureFeed":"http://example.org/a.ics"}"#.utf8)).config
        #expect(ConfigChange(from: .default, to: bad).isEmpty) // not https: the default stays
        let wrongType = Config.load(from: Data(#"{"fixtureFeed":7,"scale":0.8}"#.utf8))
        #expect(wrongType.problem == nil)
        #expect(wrongType.config.fixtureFeed == nil && wrongType.config.scale == 0.8)
    }
    @Test func tokenRingMaxChangeIsDetectedWithoutRecreatingTheWindow() {
        let c = ConfigChange(from: .default, to: Config(tokenRingMax: 5_000_000))
        #expect(c.tokenRingMaxChanged)
        #expect(!c.isEmpty)
        #expect(!c.recreateWindow)
        #expect(!ConfigChange(from: Config(tokenRingMax: 5), to: Config(tokenRingMax: 5)).tokenRingMaxChanged)
    }
    @Test func projectListChangeIsReported() {
        let a = Config(projects: [Project(name: "a", path: "/a")])
        let b = Config(projects: [Project(name: "a", path: "/b")])
        #expect(ConfigChange(from: a, to: b).projectsChanged)
        #expect(!ConfigChange(from: a, to: b).isEmpty)
        #expect(!ConfigChange(from: a, to: a).projectsChanged)
        #expect(ConfigChange(from: a, to: a).isEmpty)
    }
}
