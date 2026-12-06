import Testing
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
    }
    @Test func launchAtLoginChangeIsDetected() {
        let c = ConfigChange(from: .default, to: Config(launchAtLogin: false))
        #expect(c.launchAtLoginChanged)
        #expect(!c.recreateWindow)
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
