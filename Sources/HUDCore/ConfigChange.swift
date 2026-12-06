import Foundation

/// What a reloaded config file means for the running app.
public struct ConfigChange: Equatable, Sendable {
    public var recreateWindow: Bool
    /// The size changed, or the room left for the desktop's icons: both move the layout.
    public var scaleChanged: Bool
    public var launchAtLoginChanged: Bool
    public var tokenRingMaxChanged: Bool
    public var projectsChanged: Bool
    /// The address that is fetched changed (not the text of the setting: two bad values both mean the default).
    public var fixtureFeedChanged: Bool
    /// The shortcut that is registered changed (two unreadable settings both mean the default).
    public var hotkeyChanged: Bool
    /// The page quick memos go to changed.
    public var notionPageChanged: Bool
    /// The clean-up period that applies, or copying on capture, changed.
    public var captureChanged: Bool

    public init(recreateWindow: Bool, scaleChanged: Bool, launchAtLoginChanged: Bool, tokenRingMaxChanged: Bool = false,
                projectsChanged: Bool = false, fixtureFeedChanged: Bool = false, hotkeyChanged: Bool = false,
                notionPageChanged: Bool = false, captureChanged: Bool = false) {
        self.captureChanged = captureChanged
        self.fixtureFeedChanged = fixtureFeedChanged
        self.hotkeyChanged = hotkeyChanged
        self.notionPageChanged = notionPageChanged
        self.projectsChanged = projectsChanged
        self.tokenRingMaxChanged = tokenRingMaxChanged
        self.recreateWindow = recreateWindow
        self.scaleChanged = scaleChanged
        self.launchAtLoginChanged = launchAtLoginChanged
    }

    public init(from old: Config, to new: Config) {
        self.init(recreateWindow: old.webRoot != new.webRoot,
                  scaleChanged: old.scale != new.scale || old.desktopIcons != new.desktopIcons,
                  launchAtLoginChanged: old.launchAtLogin != new.launchAtLogin,
                  tokenRingMaxChanged: old.tokenRingMax != new.tokenRingMax,
                  projectsChanged: old.projects != new.projects,
                  fixtureFeedChanged: FixtureFeed.url(from: old.fixtureFeed) != FixtureFeed.url(from: new.fixtureFeed),
                  hotkeyChanged: HotKeySpec.from(setting: old.hotkey) != HotKeySpec.from(setting: new.hotkey),
                  notionPageChanged: Notion.pageID(from: old.notionPage) != Notion.pageID(from: new.notionPage),
                  captureChanged: CaptureRules.keepDays(old.captureKeepDays) != CaptureRules.keepDays(new.captureKeepDays)
                      || old.captureCopy != new.captureCopy)
    }

    public var isEmpty: Bool { !recreateWindow && !scaleChanged && !launchAtLoginChanged && !tokenRingMaxChanged && !projectsChanged
        && !fixtureFeedChanged && !hotkeyChanged && !notionPageChanged && !captureChanged }
}
