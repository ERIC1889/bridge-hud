import AppKit
import HUDCore

extension NSScreen {
    var displayID: UInt32? { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }

    var info: ScreenInfo? {
        guard let id = displayID else { return nil }
        return ScreenInfo(id: id, isBuiltin: CGDisplayIsBuiltin(id) != 0, frame: frame, visibleFrame: visibleFrame)
    }

    /// The screen of that kind now connected; nil when there is none.
    static func of(_ kind: DisplayKind) -> NSScreen? {
        let infos = screens.compactMap(\.info)
        guard let wanted = pickScreen(infos, kind: kind) else { return nil }
        return screens.first { $0.displayID == wanted.id }
    }
}

/// Which screen the widgets were last put on, kept between launches.
enum DisplayChoice {
    static func get(_ part: DisplayPart) -> DisplayKind? {
        UserDefaults.standard.string(forKey: key(part)).flatMap(DisplayKind.init(rawValue:))
    }

    static func set(_ part: DisplayPart, _ kind: DisplayKind) {
        UserDefaults.standard.set(kind.rawValue, forKey: key(part))
    }

    private static func key(_ part: DisplayPart) -> String { "hudDisplay" }
}
