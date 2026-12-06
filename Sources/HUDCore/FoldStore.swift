import Foundation

/// Remembers which widgets are folded: `{"folded": ["today", "captures"]}`.
/// The names are not checked here; the web page keeps only the ones it knows.
public enum FoldStore {
    static let limit = 32

    public static func load(from url: URL) -> [String] {
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = object["folded"] as? [Any] else { return [] }
        var seen = Set<String>()
        var ids: [String] = []
        for case let id as String in list.prefix(limit) where seen.insert(id).inserted {
            ids.append(id)
        }
        return ids
    }

    /// `ids` after `id` was folded (moved to the end) or unfolded. Like `load`, at most `limit` distinct ids:
    /// a new one beyond that is not remembered.
    public static func updating(_ ids: [String], id: String, folded: Bool) -> [String] {
        var next = ids.filter { $0 != id }
        if folded, next.count < limit { next.append(id) }
        return next
    }

    public static func save(_ ids: [String], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: ["folded": ids], options: [.sortedKeys])
        try data.write(to: url, options: .atomic)
    }
}
