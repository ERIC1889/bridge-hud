import Foundation
import HUDCore

enum Log {
    private static let queue = DispatchQueue(label: "local.bridgehud.log")

    static func write(_ line: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        let data = Data("\(stamp) \(line)\n".utf8)
        let url = Paths.logFile(home: NSHomeDirectory())
        queue.sync {
            let fm = FileManager.default
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
            guard let h = try? FileHandle(forWritingTo: url) else { return }
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: data)
        }
    }

    /// At launch: a log larger than 2 MB keeps only its last 1 MB of whole lines.
    static func trimAtLaunch() {
        let url = Paths.logFile(home: NSHomeDirectory())
        let trimmed: Bool = queue.sync {
            guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber,
                  size.intValue > LogLimits.maxBytes,
                  let data = try? Data(contentsOf: url),
                  let kept = LogLimits.trimmed(data) else { return false }
            return (try? kept.write(to: url, options: .atomic)) != nil
        }
        if trimmed { write("log trimmed") }
    }
}
