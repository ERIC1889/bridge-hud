import Foundation

public struct GitSnapshot: Equatable, Sendable {
    public var branch: String      // branch name; the first 7 characters of the commit id when no branch is checked out
    public var base: String        // default branch name; equal to `branch` when it cannot be found
    public var ahead: Int          // commits HEAD has that the default branch does not
    public var changed: Int        // changed and untracked entries
    public var onBase: Bool { branch == base }
    public init(branch: String, base: String, ahead: Int, changed: Int) {
        self.branch = branch; self.base = base; self.ahead = ahead; self.changed = changed
    }
}

public enum RepoState: Equatable, Sendable { case ok(GitSnapshot), notARepo, denied }

public enum GitInfo {
    /// Output of `git status --porcelain=v2 --branch -z`.
    public static func parseStatus(_ output: String) -> (branch: String, changed: Int)? {
        var head: String?
        var oid: String?
        var changed = 0
        var skipNext = false
        for record in output.split(separator: "\0", omittingEmptySubsequences: true) {
            if skipNext { skipNext = false; continue }   // old path of a rename or copy
            if record.hasPrefix("# branch.head ") {
                head = String(record.dropFirst("# branch.head ".count))
            } else if record.hasPrefix("# branch.oid ") {
                oid = String(record.dropFirst("# branch.oid ".count))
            } else if record.hasPrefix("2 ") {
                changed += 1; skipNext = true
            } else if record.hasPrefix("1 ") || record.hasPrefix("u ") || record.hasPrefix("? ") {
                changed += 1
            }
        }
        guard let head, !head.isEmpty else { return nil }
        if head == "(detached)" { return (String((oid ?? "").prefix(7)), changed) }
        return (head, changed)
    }

    /// "origin/main\n" -> "main"; without it `main` if it exists, then `master`, else nil.
    public static func defaultBranch(originHead: String?, hasMain: Bool, hasMaster: Bool) -> String? {
        if let originHead {
            var name = originHead.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.hasPrefix("origin/") { name = String(name.dropFirst("origin/".count)) }
            if !name.isEmpty { return name }
        }
        if hasMain { return "main" }
        if hasMaster { return "master" }
        return nil
    }

    /// "3\n" -> 3; nil or anything else -> 0.
    public static func parseCount(_ output: String?) -> Int {
        guard let output, let n = Int(output.trimmingCharacters(in: .whitespacesAndNewlines)), n >= 0 else { return 0 }
        return n
    }
}

/// Collects what a background reader thread gets from a pipe.
private final class PipeCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    func set(_ data: Data) { lock.lock(); buffer = data; lock.unlock() }
    var data: Data { lock.lock(); defer { lock.unlock() }; return buffer }
}

public enum GitReader {
    public static let gitPath = "/usr/bin/git"
    public static let timeout: TimeInterval = 2

    /// Standard output when the tool ends with status 0 within `timeout`; nil otherwise (a tool still running is killed).
    public static func runTool(_ path: String, _ args: [String], timeout: TimeInterval) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["GIT_OPTIONAL_LOCKS"] = "0"
        env["LC_ALL"] = "C"
        process.environment = env
        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch { return nil }
        try? pipe.fileHandleForWriting.close()   // our copy; the child keeps its own

        // Read continuously so a tool with a lot of output cannot stall on a full pipe.
        let collector = PipeCollector()
        let readDone = DispatchSemaphore(value: 0)
        let reader = pipe.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            collector.set((try? reader.readToEnd()) ?? Data())
            readDone.signal()
        }

        if exited.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
            _ = readDone.wait(timeout: .now() + 1)
            try? reader.close()
            return nil
        }
        let finished = readDone.wait(timeout: .now() + 1) == .success
        if !finished { try? reader.close() }
        guard finished, process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
        return String(decoding: collector.data, as: UTF8.self)
    }

    /// Blocks for up to a few seconds: never call it on the main thread.
    public static func read(repoPath: String) -> RepoState {
        do { _ = try FileManager.default.contentsOfDirectory(atPath: repoPath) }
        catch let error as CocoaError where error.code == .fileReadNoPermission { return .denied }
        catch { return .notARepo }

        func git(_ args: String...) -> String? {
            runTool(gitPath, ["-C", repoPath] + args, timeout: timeout)
        }
        guard let status = git("status", "--porcelain=v2", "--branch", "-z"),
              let parsed = GitInfo.parseStatus(status) else { return .notARepo }

        let originHead = git("symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD")
        let fromOrigin = originHead.flatMap { GitInfo.defaultBranch(originHead: $0, hasMain: false, hasMaster: false) }
        var hasMain = false, hasMaster = false
        if fromOrigin == nil {
            hasMain = git("show-ref", "--verify", "--quiet", "refs/heads/main") != nil
            hasMaster = git("show-ref", "--verify", "--quiet", "refs/heads/master") != nil
        }
        guard let base = GitInfo.defaultBranch(originHead: originHead, hasMain: hasMain, hasMaster: hasMaster) else {
            return .ok(GitSnapshot(branch: parsed.branch, base: parsed.branch, ahead: 0, changed: parsed.changed))
        }
        var ahead = 0
        if base != parsed.branch {
            let ref = fromOrigin != nil ? "refs/remotes/origin/\(base)" : "refs/heads/\(base)"
            ahead = GitInfo.parseCount(git("rev-list", "--count", "\(ref)..HEAD"))
        }
        return .ok(GitSnapshot(branch: parsed.branch, base: base, ahead: ahead, changed: parsed.changed))
    }
}
