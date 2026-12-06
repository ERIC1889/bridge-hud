import Foundation
import HUDCore

struct HookListenerError: Error { let message: String }

/// Receives hook signals on a Unix datagram socket owned by the app.
final class HookListener {
    private let socketPath: String
    private let onSignal: @MainActor (HookSignal) -> Void
    private var source: DispatchSourceRead?
    private let queue = DispatchQueue(label: "local.bridgehud.hook")

    init(socketPath: String, onSignal: @escaping @MainActor (HookSignal) -> Void) {
        self.socketPath = socketPath
        self.onSignal = onSignal
    }

    func start() throws {
        let dir = (socketPath as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        unlink(socketPath)

        let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
        guard fd >= 0 else { throw HookListenerError(message: "socket failed") }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(socketPath.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else {
            close(fd); throw HookListenerError(message: "socket path too long")
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in bytes.enumerated() { raw[i] = b }
            raw[bytes.count] = 0
        }
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bound = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0 else { close(fd); throw HookListenerError(message: "bind failed") }
        chmod(socketPath, 0o600)
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [onSignal] in
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = recv(fd, &buffer, buffer.count, 0)
                if n <= 0 { break }
                guard let signal = try? JSONDecoder().decode(HookSignal.self, from: Data(buffer[0..<n])),
                      signal.v == 1 else { continue }
                Task { @MainActor in onSignal(signal) }
            }
        }
        source.setCancelHandler { close(fd) }
        self.source = source
        source.resume()
    }
}
