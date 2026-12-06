import Foundation

/// What a reloaded config file means for the running app.
public struct ConfigChange: Equatable, Sendable {
    public var recreateWindow: Bool
    public var scaleChanged: Bool
    public var launchAtLoginChanged: Bool
    public var tokenRingMaxChanged: Bool
    public var projectsChanged: Bool

    public init(recreateWindow: Bool, scaleChanged: Bool, launchAtLoginChanged: Bool, tokenRingMaxChanged: Bool = false,
                projectsChanged: Bool = false) {
        self.projectsChanged = projectsChanged
        self.tokenRingMaxChanged = tokenRingMaxChanged
        self.recreateWindow = recreateWindow
        self.scaleChanged = scaleChanged
        self.launchAtLoginChanged = launchAtLoginChanged
    }

    public init(from old: Config, to new: Config) {
        self.init(recreateWindow: old.webRoot != new.webRoot,
                  scaleChanged: old.scale != new.scale,
                  launchAtLoginChanged: old.launchAtLogin != new.launchAtLogin,
                  tokenRingMaxChanged: old.tokenRingMax != new.tokenRingMax,
                  projectsChanged: old.projects != new.projects)
    }

    public var isEmpty: Bool { !recreateWindow && !scaleChanged && !launchAtLoginChanged && !tokenRingMaxChanged && !projectsChanged }
}
