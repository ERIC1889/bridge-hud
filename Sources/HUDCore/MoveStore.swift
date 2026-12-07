import Foundation

/// The state file the stores write to (folds, moved widgets, the look): each changes its own key and leaves the rest of the file as it is.
enum StateFile {
    static func object(at url: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    static func set(_ key: String, to value: Any, in url: URL) throws {
        try set([key: value], in: url)
    }

    /// Sets several keys in one write.
    static func set(_ values: [String: Any], in url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var object = object(at: url)
        object.merge(values) { _, new in new }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        try data.write(to: url, options: .atomic)
    }
}

/// Remembers where the user dragged a widget group to: `{"moved": {"today": {"x": 3.2, "y": -1.5}}}`, an offset
/// from the group's own place in em of the HUD's type size, so it keeps its proportion when the HUD's size changes.
/// A group back at its own place is not in the list. The names are not checked against the page's groups here.
public enum MoveStore {
    public struct Offset: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    static let limit = 32
    /// No offset is larger than this: a screen is 100 em wide.
    public static let reach = 200.0

    /// Two finite numbers, rounded to a hundredth and kept within `reach`; nil when that is no move at all.
    static func offset(_ x: Double, _ y: Double) -> Offset? {
        guard x.isFinite, y.isFinite else { return nil }
        func clean(_ v: Double) -> Double { (min(max(v, -reach), reach) * 100).rounded() / 100 }
        let o = Offset(x: clean(x), y: clean(y))
        return o.x == 0 && o.y == 0 ? nil : o
    }

    public static func load(from url: URL) -> [String: Offset] {
        guard let list = StateFile.object(at: url)["moved"] as? [String: Any] else { return [:] }
        var all: [String: Offset] = [:]
        for (id, value) in list.sorted(by: { $0.key < $1.key }) where all.count < limit && FoldStore.isName(id) {
            guard let pair = value as? [String: Any],
                  let x = (pair["x"] as? NSNumber)?.doubleValue, let y = (pair["y"] as? NSNumber)?.doubleValue,
                  let o = offset(x, y) else { continue }
            all[id] = o
        }
        return all
    }

    /// `all` after `id` was dropped at (x, y). Numbers that are not numbers and a name that is not one change
    /// nothing; at most `limit` groups are remembered.
    public static func updating(_ all: [String: Offset], id: String, x: Double, y: Double) -> [String: Offset] {
        guard FoldStore.isName(id), x.isFinite, y.isFinite else { return all }
        var next = all
        if let o = offset(x, y) {
            if next[id] != nil || next.count < limit { next[id] = o }
        } else {
            next[id] = nil
        }
        return next
    }

    public static func payload(_ all: [String: Offset]) -> [String: Any] {
        all.mapValues { ["x": $0.x, "y": $0.y] }
    }

    public static func save(_ all: [String: Offset], to url: URL) throws {
        try StateFile.set("moved", to: payload(all), in: url)
    }
}
