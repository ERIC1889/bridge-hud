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
}
