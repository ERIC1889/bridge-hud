import Foundation

/// What the HUD looks like, as the user chose it: the theme's name, the widgets that are off, and the sizes the
/// user gave widgets (1 is a widget's own size). The page draws it (web/js/themes.js); this side remembers it.
public struct Look: Equatable, Sendable {
    public var theme: String
    /// Widget ids, in the page's order.
    public var hidden: [String]
    public var sized: [String: Double]

    public init(theme: String = LookStore.defaultTheme, hidden: [String] = [], sized: [String: Double] = [:]) {
        self.theme = theme
        self.hidden = hidden
        self.sized = sized
    }
}

/// Keeps the look in the state file the other stores share: `{"theme": "Glass", "hidden": ["fixture"],
/// "sized": {"today": 1.2}}`. Also reads the user's own themes (themes.json):
/// they go to the page as they are, and the page checks every value.
public enum LookStore {
    public static let defaultTheme = "Bridge Original"
    /// The page's themes, in its order (web/js/themes.js).
    public static let builtInThemes = [
        "Ísland Dusk", "Arsenal Matchday", "Glass", "Minimal", "Daybook", "Clarity", "Soft Tile", "Edge Rail",
        "Flip Clock", "Editorial", "Stamford Night", "Graphite", "Jarvis Amber", "Bridge Original",
    ]
    /// The widgets, in the page's order (web/js/fold.js), with the names the menus show.
    public static let widgets: [(id: String, label: String)] = [
        ("briefing", "브리핑"), ("today", "오늘 일정"), ("carryon", "이어서 할 일"), ("captures", "캡처"),
        ("fixture", "다음 경기"), ("core", "AI 코어"), ("log", "작업 기록"), ("debrief", "회고"),
    ]
    public static let sizeRange = 0.6...1.5
    static let nameLimit = 40
    static let customLimit = 40
    static let themesFileLimit = 256 * 1024

    static func isWidget(_ id: String) -> Bool { widgets.contains { $0.id == id } }

    /// A theme's name: trimmed, at most `nameLimit` characters; nil when nothing is left.
    static func cleanName(_ raw: String) -> String? {
        let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(nameLimit))
        return name.isEmpty ? nil : name
    }

    /// A size within `sizeRange`, to a hundredth; nil for what is not a number.
    static func cleanSize(_ raw: Double) -> Double? {
        guard raw.isFinite else { return nil }
        return (min(max(raw, sizeRange.lowerBound), sizeRange.upperBound) * 100).rounded() / 100
    }

    public static func load(from url: URL) -> Look {
        let object = StateFile.object(at: url)
        var look = Look()
        if let name = (object["theme"] as? String).flatMap(cleanName) { look.theme = name }
        if let list = object["hidden"] as? [Any] {
            let ids = Set(list.compactMap { $0 as? String })
            look.hidden = widgets.map(\.id).filter(ids.contains)
        }
        if let sizes = object["sized"] as? [String: Any] {
            for (id, value) in sizes where isWidget(id) {
                if let n = (value as? NSNumber)?.doubleValue, let size = cleanSize(n) { look.sized[id] = size }
            }
        }
        return look
    }

    /// Writes the three keys; what else the file holds (folds, moved widgets) stays.
    public static func save(_ look: Look, to url: URL) throws {
        try StateFile.set(payload(look), in: url)
    }

    /// `look` with the theme called `name`; a name that is not one changes nothing.
    public static func choosing(_ name: String, in look: Look) -> Look {
        guard let name = cleanName(name) else { return look }
        var next = look
        next.theme = name
        return next
    }

    /// `look` with the widget `id` on or off; an id that is not a widget's changes nothing.
    public static func showing(_ id: String, _ on: Bool, in look: Look) -> Look {
        guard isWidget(id) else { return look }
        var next = look
        next.hidden = widgets.map(\.id).filter { $0 == id ? !on : look.hidden.contains($0) }
        return next
    }

    /// `look` with the widget `id` at `size`, or back at its theme's size when `size` is nil. A size that is not a
    /// number, or an id that is not a widget's, changes nothing.
    public static func sizing(_ id: String, to size: Double?, in look: Look) -> Look {
        guard isWidget(id) else { return look }
        var next = look
        if let size {
            guard let clean = cleanSize(size) else { return look }
            next.sized[id] = clean
        } else {
            next.sized[id] = nil
        }
        return next
    }

    /// The `size` of a size message: `.some(size)` for a number, `.some(nil)` for null (the widget's own size, to
    /// forget), nil for anything else.
    public static func requestedSize(_ value: Any?) -> Double?? {
        if value is NSNull { return .some(nil) }
        if let n = value as? NSNumber, !(value is Bool) { return .some(n.doubleValue) }
        return nil
    }

    public static func payload(_ look: Look) -> [String: Any] {
        ["theme": look.theme, "hidden": look.hidden, "sized": look.sized]
    }

    /// The user's own themes: `{name: theme}`, or one exported theme `{name, look, …}`. Nothing when the file is
    /// missing, larger than `themesFileLimit` or not such an object; at most `customLimit` themes.
    public static func customThemes(at url: URL) -> [String: Any] {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber,
              size.intValue <= themesFileLimit,
              let data = try? Data(contentsOf: url), data.count <= themesFileLimit,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        let pairs: [(String, Any)]
        if let name = object["name"] as? String, object["look"] is String {
            pairs = [(name, object)]
        } else {
            pairs = object.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        }
        var out: [String: Any] = [:]
        for (raw, value) in pairs where out.count < customLimit {
            guard let name = cleanName(raw), out[name] == nil, value is [String: Any] else { continue }
            out[name] = value
        }
        return out
    }

    /// The built-in names in their order, then the user's own that are not a built-in's name.
    public static func themeNames(custom: [String: Any]) -> [String] {
        builtInThemes + custom.keys.filter { !builtInThemes.contains($0) }.sorted()
    }
}
