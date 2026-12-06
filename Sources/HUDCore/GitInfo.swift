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

public enum RepoState: Equatable, Sendable { case ok(GitSnapshot), notARepo, denied, timedOut }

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

    /// Output of `git config -z --show-scope --name-only --list` (records: scope, key, scope, key ...).
    /// Names of the filter drivers that the system and global configuration are not the only ones to define.
    public static func filterDriversToNeutralise(_ output: String) -> [String] {
        let fields = output.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
        var names = Set<String>()
        var i = 0
        while i + 1 < fields.count {
            let scope = fields[i], key = fields[i + 1]
            i += 2
            guard scope != "system", scope != "global", key.hasPrefix("filter."),
                  let lastDot = key.lastIndex(of: "."), lastDot > key.index(key.startIndex, offsetBy: "filter.".count - 1)
            else { continue }
            let name = String(key[key.index(key.startIndex, offsetBy: "filter.".count)..<lastDot])
            if !name.isEmpty { names.insert(name) }
        }
        return names.sorted()
    }

    /// Environment entries (GIT_CONFIG_COUNT and its keys and values) that switch the given filter drivers off.
    static func filterOverrides(_ drivers: [String]) -> [String: String] {
        var pairs: [(String, String)] = []
        for d in drivers {
            pairs += [("filter.\(d).clean", ""), ("filter.\(d).smudge", ""), ("filter.\(d).process", ""), ("filter.\(d).required", "false")]
        }
        guard !pairs.isEmpty else { return [:] }
        var env = ["GIT_CONFIG_COUNT": String(pairs.count)]
        for (n, pair) in pairs.enumerated() { env["GIT_CONFIG_KEY_\(n)"] = pair.0; env["GIT_CONFIG_VALUE_\(n)"] = pair.1 }
        return env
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
    func append(_ data: Data) { lock.lock(); buffer.append(data); lock.unlock() }
    var data: Data { lock.lock(); defer { lock.unlock() }; return buffer }
}

public enum GitReader {
    public static let gitPath = "/usr/bin/git"
    public static let timeout: TimeInterval = 2

    enum ToolResult: Equatable {
        case output(String)
        case failed      // could not start, or ended with a non-zero status
        case timedOut    // still running at the time limit, and stopped by us
    }

    /// Standard output when the tool ends with status 0 within `timeout`; nil otherwise (a tool still running is killed).
    public static func runTool(_ path: String, _ args: [String], timeout: TimeInterval) -> String? {
        if case .output(let s) = runToolDetailed(path, args, timeout: timeout) { return s }
        return nil
    }

    /// Same as `runTool`, but tells a time-out apart from other failures. Every file handle it opens is closed on every path.
    static func runToolDetailed(_ path: String, _ args: [String], timeout: TimeInterval, extraEnvironment: [String: String] = [:]) -> ToolResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        for key in env.keys where key.hasPrefix("GIT_") { env[key] = nil }
        env["GIT_OPTIONAL_LOCKS"] = "0"
        env["GIT_NO_LAZY_FETCH"] = "1"      // no fetching of missing objects over the network
        env["GIT_TERMINAL_PROMPT"] = "0"    // never ask anything
        env["LC_ALL"] = "C"
        for (k, v) in extraEnvironment { env[k] = v }
        process.environment = env
        let pipe = Pipe()
        let reader = pipe.fileHandleForReading
        let writer = pipe.fileHandleForWriting
        // Keep other tools started at the same moment (from other threads) from inheriting our pipe ends,
        // which would delay the end-of-output we wait for.
        _ = fcntl(reader.fileDescriptor, F_SETFD, FD_CLOEXEC)
        _ = fcntl(writer.fileDescriptor, F_SETFD, FD_CLOEXEC)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch {
            try? writer.close(); try? reader.close()
            return .failed
        }
        try? writer.close()   // our copy; the child keeps its own

        // Read continuously so a tool with a lot of output cannot stall on a full pipe.
        let collector = PipeCollector()
        let readDone = DispatchSemaphore(value: 0)
        // A thread of its own: a blocked read on the shared dispatch pool could starve other callers.
        let readerThread = Thread {
            while let chunk = try? reader.read(upToCount: 65536), !chunk.isEmpty { collector.append(chunk) }
            readDone.signal()
        }
        readerThread.start()

        var timedOut = false
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
        }
        _ = readDone.wait(timeout: .now() + 1)
        try? reader.close()
        if timedOut { return .timedOut }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else { return .failed }
        return .output(String(decoding: collector.data, as: UTF8.self))
    }

    /// Blocks: normally a few milliseconds, but a stuck git can take up to about 30 seconds
    /// (at most 6 commands, each up to the 2 s limit plus up to 3 s to stop it). Never call it on the main thread.
    public static func read(repoPath: String) -> RepoState {
        read(repoPath: repoPath, timeout: timeout)
    }

    static func read(repoPath: String, timeout: TimeInterval) -> RepoState {
        do { _ = try FileManager.default.contentsOfDirectory(atPath: repoPath) }
        catch let error as CocoaError where error.code == .fileReadNoPermission { return .denied }
        catch { return .notARepo }

        func gitWith(_ extra: [String: String], _ args: [String]) -> ToolResult {
            runToolDetailed(gitPath, ["-C", repoPath, "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"] + args,
                            timeout: timeout, extraEnvironment: extra)
        }
        func git(_ args: String...) -> ToolResult { gitWith([:], args) }
        func text(_ r: ToolResult) -> String? { if case .output(let s) = r { return s }; return nil }

        // Filter programs named by the repository's own configuration must not run during `status`.
        let listing = git("config", "-z", "--show-scope", "--name-only", "--list")
        if listing == .timedOut { return .timedOut }
        guard let listed = text(listing) else { return .notARepo }
        let overrides = GitInfo.filterOverrides(GitInfo.filterDriversToNeutralise(listed))
        let statusResult = gitWith(overrides, ["status", "--porcelain=v2", "--branch", "-z", "--ignore-submodules=dirty"])
        if statusResult == .timedOut { return .timedOut }
        guard let status = text(statusResult), let parsed = GitInfo.parseStatus(status) else { return .notARepo }

        let originHead = text(git("symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"))
        let fromOrigin = originHead.flatMap { GitInfo.defaultBranch(originHead: $0, hasMain: false, hasMaster: false) }
        var hasMain = false, hasMaster = false
        if fromOrigin == nil {
            hasMain = text(git("show-ref", "--verify", "--quiet", "refs/heads/main")) != nil
            hasMaster = text(git("show-ref", "--verify", "--quiet", "refs/heads/master")) != nil
        }
        guard let base = GitInfo.defaultBranch(originHead: originHead, hasMain: hasMain, hasMaster: hasMaster) else {
            return .ok(GitSnapshot(branch: parsed.branch, base: parsed.branch, ahead: 0, changed: parsed.changed))
        }
        var ahead = 0
        if base != parsed.branch {
            let ref = fromOrigin != nil ? "refs/remotes/origin/\(base)" : "refs/heads/\(base)"
            ahead = GitInfo.parseCount(text(git("rev-list", "--count", "\(ref)..HEAD")))
        }
        return .ok(GitSnapshot(branch: parsed.branch, base: base, ahead: ahead, changed: parsed.changed))
    }
}
