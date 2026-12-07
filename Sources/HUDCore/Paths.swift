import Foundation

public enum Paths {
    public static func configDir(home: String) -> URL {
        URL(fileURLWithPath: home).appendingPathComponent(".config/bridge-hud", isDirectory: true)
    }
    public static func configFile(home: String) -> URL {
        configDir(home: home).appendingPathComponent("config.json")
    }
    public static func stateFile(home: String) -> URL {
        configDir(home: home).appendingPathComponent("state.json")
    }
    /// The user's own themes.
    public static func themesFile(home: String) -> URL {
        configDir(home: home).appendingPathComponent("themes.json")
    }
    public static func carryOnFile(home: String) -> URL {
        configDir(home: home).appendingPathComponent("carryon.json")
    }
    public static func supportDir(home: String) -> URL {
        URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/BridgeHUD", isDirectory: true)
    }
    public static func socket(home: String) -> URL {
        supportDir(home: home).appendingPathComponent("hook.sock")
    }
    public static func logFile(home: String) -> URL {
        URL(fileURLWithPath: home).appendingPathComponent("Library/Logs/BridgeHUD/hud.log")
    }
}
