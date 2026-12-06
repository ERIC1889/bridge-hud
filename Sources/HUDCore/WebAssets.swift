import Foundation

public enum WebAssets {
    /// Maps a `hud://` URL path to a file under `root`. Returns nil when the
    /// decoded, standardized path would leave `root`.
    public static func resolve(urlPath: String, root: URL) -> URL? {
        guard let decoded = urlPath.removingPercentEncoding, !decoded.contains("\0") else { return nil }
        let relative = (decoded == "/" || decoded.isEmpty) ? "/index.html" : decoded
        let rootPath = root.standardizedFileURL.path
        let candidate = URL(fileURLWithPath: rootPath + (relative.hasPrefix("/") ? relative : "/" + relative))
            .standardizedFileURL
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard candidate.path.hasPrefix(prefix) else { return nil }
        return candidate
    }

    public static func mimeType(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html"
        case "js", "mjs": return "text/javascript"
        case "css": return "text/css"
        case "json": return "application/json"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "txt": return "text/plain"
        default: return "application/octet-stream"
        }
    }
}
