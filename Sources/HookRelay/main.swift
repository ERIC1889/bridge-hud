import Foundation
import HUDCore

// bridge-hud-hook [--at <epoch seconds>] [--socket <path>]
// Reads a hook's stdin, sends one small datagram to the app, prints nothing and always exits 0.

private let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish"]

/// Parent pid and process name of `pid`, read with sysctl(KERN_PROC_PID).
private func processInfo(_ pid: Int32) -> (parent: Int32, name: String)? {
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let name = withUnsafePointer(to: &info.kp_proc.p_comm) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) { String(cString: $0) }
    }
    return (info.kp_eproc.e_ppid, name)
}

/// First non-shell ancestor, at most 6 steps up.
private func findClaudePID() -> Int32? {
    var pid = getppid()
    for _ in 0..<6 {
        guard pid > 1, let info = processInfo(pid) else { return nil }
        if !shells.contains(info.name) { return pid }
        pid = info.parent
    }
    return nil
}

private func send(_ data: Data, to path: String) {
    let fd = socket(AF_UNIX, SOCK_DGRAM, 0)
    guard fd >= 0 else { return }
    defer { close(fd) }
    _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
    var one: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let capacity = MemoryLayout.size(ofValue: addr.sun_path)
    let bytes = Array(path.utf8)
    guard bytes.count < capacity else { return }
    withUnsafeMutableBytes(of: &addr.sun_path) { raw in
        for (i, b) in bytes.enumerated() { raw[i] = b }
        raw[bytes.count] = 0
    }
    addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    data.withUnsafeBytes { buf in
        withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = sendto(fd, buf.baseAddress, buf.count, 0, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
    }
}

var now = Date()
var socketPath = Paths.socket(home: NSHomeDirectory()).path
var args = CommandLine.arguments.dropFirst()
while let flag = args.popFirst() {
    switch flag {
    case "--at": if let v = args.popFirst(), let t = Double(v) { now = Date(timeIntervalSince1970: t) }
    case "--socket": if let v = args.popFirst() { socketPath = v }
    default: break
    }
}

let input = FileHandle.standardInput.readDataToEndOfFile()
if let signal = HookPayload.extract(stdin: input, env: ProcessInfo.processInfo.environment,
                                    claudePID: findClaudePID(), now: now),
   let data = try? JSONEncoder().encode(signal) {
    send(data, to: socketPath)
}
exit(0)
