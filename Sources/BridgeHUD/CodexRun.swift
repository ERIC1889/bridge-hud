import Foundation
import HUDCore

/// One request to the Codex CLI installed on this Mac, and its answer. Codex runs without a screen, read-only and
/// with its tools switched off, in an empty folder that is removed afterwards together with the request file.
/// What Codex is given is the request and nothing else; a run in which it used a tool anyway is thrown away.
enum CodexRun {
    enum Outcome: Sendable {
        case text(String, events: Int)
        case noCodex(String)
        case failed(String)
    }

    /// A run cut short by the app quitting leaves its folder behind, with the request in it.
    static func clearLeftovers() {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory
        for name in (try? fm.contentsOfDirectory(atPath: temp.path)) ?? [] where name.hasPrefix(Debrief.tempPrefix) {
            try? fm.removeItem(at: temp.appendingPathComponent(name))
        }
    }

    nonisolated static func offMain<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { continuation.resume(returning: work()) }
        }
    }

    /// Blocks for up to `timeout`. `clean` makes the text to keep out of what Codex answered; nil is "empty".
    nonisolated static func ask(_ request: String, home: String, timeout: TimeInterval, clean: (String) -> String?) -> Outcome {
        let fm = FileManager.default
        guard let tool = Debrief.toolPath(home: home, exists: { fm.isExecutableFile(atPath: $0) }) else { return .noCodex("missing") }
        let environment = Debrief.environment(base: ProcessInfo.processInfo.environment, tool: tool)
        let login = ToolRun.run(tool, ["login", "status"], environment: environment, timeout: 15)
        guard login.status == 0 else { return .noCodex(login.timedOut ? "logincheck" : login.status == nil ? "start" : "login") }

        let root = fm.temporaryDirectory.appendingPathComponent(Debrief.tempPrefix + UUID().uuidString, isDirectory: true)
        let work = root.appendingPathComponent("work", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let requestFile = root.appendingPathComponent("request.txt")
            guard fm.createFile(atPath: requestFile.path, contents: Data(request.utf8), attributes: [.posixPermissions: 0o600]) else {
                return .failed("temp")
            }
            let answer = root.appendingPathComponent("answer.md")
            let events = root.appendingPathComponent("events.jsonl")
            let run = ToolRun.run(tool, Debrief.codexArguments(work: work, answer: answer), input: requestFile, output: events,
                                  directory: work, environment: environment, timeout: timeout)
            if run.timedOut { return .failed("timeout") }
            guard let status = run.status else { return .failed("nostatus") }
            guard status == 0 else { return .failed("exit status=\(status)") }
            // What Codex did besides writing. A run in which it ran a command, searched the web or used any other
            // tool is thrown away: more than the request may have left this Mac, and the text may rest on it.
            guard let listed = (try? events.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, listed <= 16_000_000 else {
                return .failed("events")
            }
            let used = Debrief.toolUse(events: (try? Data(contentsOf: events)).map { String(decoding: $0, as: UTF8.self) } ?? "")
            guard used.tools == 0 else { return .failed("tool tools=\(used.tools)") }
            guard used.wroteOnly else { return .failed("noevents") }
            guard let size = (try? answer.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= Debrief.maxAnswerBytes * 4,
                  let data = try? Data(contentsOf: answer),
                  let text = clean(String(decoding: data, as: UTF8.self)) else { return .failed("empty") }
            return .text(text, events: used.items)
        } catch {
            return .failed("temp")
        }
    }
}
