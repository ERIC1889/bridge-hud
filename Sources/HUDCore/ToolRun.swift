import Foundation

/// Runs a command-line tool and waits for it, with a time limit.
public enum ToolRun {
    public struct Result: Equatable, Sendable {
        /// The exit status; nil when the tool could not be started, was stopped at the time limit, or was killed.
        public var status: Int32?
        public var timedOut: Bool
    }

    /// Blocks until `path` ends, at most `timeout` seconds; a tool still running then is stopped. What it prints is
    /// thrown away: callers read the files the tool writes. `input` is given to it as its standard input.
    /// Never call it on the main thread.
    public static func run(_ path: String, _ arguments: [String], input: URL? = nil, directory: URL? = nil,
                           environment: [String: String], timeout: TimeInterval) -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = environment
        if let directory { process.currentDirectoryURL = directory }
        let stdin = input.flatMap { try? FileHandle(forReadingFrom: $0) }
        defer { try? stdin?.close() }
        process.standardInput = stdin ?? FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch { return Result(status: nil, timedOut: false) }
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 2)
            }
            return Result(status: nil, timedOut: true)
        }
        return Result(status: process.terminationReason == .exit ? process.terminationStatus : nil, timedOut: false)
    }
}
