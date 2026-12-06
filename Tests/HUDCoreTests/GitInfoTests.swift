import Testing
import Foundation
@testable import HUDCore

private func tempDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("gitinfo-" + UUID().uuidString, isDirectory: true)
}
/// Runs git for test setup with the user's and the system's git config switched off.
@discardableResult private func git(_ dir: URL, _ args: String...) throws -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    p.arguments = ["-C", dir.path, "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false"] + args
    var env = ProcessInfo.processInfo.environment
    env["GIT_CONFIG_GLOBAL"] = "/dev/null"; env["GIT_CONFIG_NOSYSTEM"] = "1"
    p.environment = env
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    try p.run(); p.waitUntilExit()
    return p.terminationStatus
}
private func repo(branch: String = "main", commits: Int = 1) throws -> URL {
    let dir = tempDir()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try git(dir, "init", "-q", "-b", branch)
    for i in 0..<commits { try git(dir, "commit", "-q", "--allow-empty", "-m", "c\(i)") }
    return dir
}

@Suite struct GitInfoTests {
    @Test func statusOutputGivesBranchAndChangeCount() {
        let out = "# branch.oid 1234567890abcdef\0# branch.head feature/streaming\0"
            + "1 .M N... 100644 100644 100644 aaa bbb src/a.swift\0"
            + "2 R. N... 100644 100644 100644 aaa bbb R100 new name.txt\01 old name.txt\0"
            + "u UU N... 100644 100644 100644 100644 aaa bbb ccc conflict.txt\0"
            + "? notes.md\0"
        let r = GitInfo.parseStatus(out)
        #expect(r?.branch == "feature/streaming")
        #expect(r?.changed == 4)
    }
    @Test func detachedStatusUsesTheShortCommitId() {
        #expect(GitInfo.parseStatus("# branch.oid 1234567890abcdef\0# branch.head (detached)\0")?.branch == "1234567")
    }
    @Test func statusWithoutABranchLineIsNothing() {
        #expect(GitInfo.parseStatus("fatal: not a git repository") == nil)
        #expect(GitInfo.parseStatus("") == nil)
    }
    @Test func defaultBranchComesFromOriginThenMainThenMaster() {
        #expect(GitInfo.defaultBranch(originHead: "origin/develop\n", hasMain: true, hasMaster: true) == "develop")
        #expect(GitInfo.defaultBranch(originHead: nil, hasMain: true, hasMaster: true) == "main")
        #expect(GitInfo.defaultBranch(originHead: nil, hasMain: false, hasMaster: true) == "master")
        #expect(GitInfo.defaultBranch(originHead: "", hasMain: false, hasMaster: false) == nil)
    }
    @Test func countsAreNumbersOrZero() {
        #expect(GitInfo.parseCount("3\n") == 3)
        #expect(GitInfo.parseCount(nil) == 0)
        #expect(GitInfo.parseCount("x") == 0)
    }
    @Test func branchAheadOfMainWithAnUntrackedFile() throws {
        let dir = try repo(); defer { try? FileManager.default.removeItem(at: dir) }
        try git(dir, "checkout", "-q", "-b", "feature/x")
        try git(dir, "commit", "-q", "--allow-empty", "-m", "one")
        try git(dir, "commit", "-q", "--allow-empty", "-m", "two")
        try Data("x".utf8).write(to: dir.appendingPathComponent("새 파일.txt"))
        #expect(GitReader.read(repoPath: dir.path) == .ok(GitSnapshot(branch: "feature/x", base: "main", ahead: 2, changed: 1)))
    }
    @Test func onTheDefaultBranchNothingIsAhead() throws {
        let dir = try repo(commits: 2); defer { try? FileManager.default.removeItem(at: dir) }
        let state = GitReader.read(repoPath: dir.path)
        #expect(state == .ok(GitSnapshot(branch: "main", base: "main", ahead: 0, changed: 0)))
        if case .ok(let s) = state { #expect(s.onBase) }
    }
    @Test func freshRepoWithoutCommits() throws {
        let dir = try repo(branch: "trunk", commits: 0); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .ok(GitSnapshot(branch: "trunk", base: "trunk", ahead: 0, changed: 0)))
    }
    @Test func detachedHeadShowsShortHash() throws {
        let dir = try repo(commits: 2); defer { try? FileManager.default.removeItem(at: dir) }
        try git(dir, "checkout", "-q", "--detach")
        guard case .ok(let s) = GitReader.read(repoPath: dir.path) else { Issue.record("not ok"); return }
        #expect(s.branch.count == 7)
        #expect(s.base == "main")
        #expect(s.ahead == 0)
    }
    @Test func plainAndMissingFoldersAreNotRepos() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        #expect(GitReader.read(repoPath: dir.path) == .notARepo)
        #expect(GitReader.read(repoPath: dir.appendingPathComponent("없는 폴더").path) == .notARepo)
    }
    @Test func folderWithoutPermissionIsDenied() throws {
        let dir = tempDir(); defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            try? FileManager.default.removeItem(at: dir)
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: dir.path)
        #expect(GitReader.read(repoPath: dir.path) == .denied)
    }
    @Test func slowToolTimesOut() {
        let start = Date()
        #expect(GitReader.runTool("/bin/sleep", ["5"], timeout: 0.2) == nil)
        #expect(Date().timeIntervalSince(start) < 2)
    }
    @Test func toolOutputIsReturned() {
        #expect(GitReader.runTool("/bin/echo", ["hello"], timeout: 2) == "hello\n")
        #expect(GitReader.runTool("/usr/bin/false", [], timeout: 2) == nil)
        #expect(GitReader.runTool("/no/such/tool", [], timeout: 2) == nil)
    }

    @Test func largeOutputIsReturnedWhole() {
        let start = Date()
        let out = GitReader.runTool("/usr/bin/seq", ["1", "100000"], timeout: 5)
        #expect(out?.hasSuffix("100000\n") == true)
        #expect(Date().timeIntervalSince(start) < 3)
    }
    @Test func childIgnoringTermIsKilled() throws {
        let pidFile = FileManager.default.temporaryDirectory.appendingPathComponent("gitinfo-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: pidFile) }
        let start = Date()
        #expect(GitReader.runTool("/bin/sh", ["-c", "echo $$ > '\(pidFile.path)'; trap '' TERM; exec sleep 5"], timeout: 0.3) == nil)
        #expect(Date().timeIntervalSince(start) < 3)
        let pid = Int32(try String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        #expect(pid > 0)
        #expect(kill(pid, 0) != 0)   // the process is gone
    }
    @Test func runToolLeavesNoFileHandlesOpen() throws {
        func openCount() -> Int { (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count) ?? 0 }
        let cases: [(String, [String], TimeInterval)] = [
            ("/bin/echo", ["hello"], 2), ("/usr/bin/false", [], 2),
            ("/no/such/tool", [], 2), ("/bin/sleep", ["5"], 0.05),
        ]
        for (path, args, limit) in cases {
            _ = GitReader.runTool(path, args, timeout: limit)   // warm up
            // A leak adds one or two handles per call (20 calls: 20 or more) in every round. Other suites run in parallel
            // and hold a few handles of their own now and then, so the smallest growth of three rounds is the one judged.
            var growths: [Int] = []
            for _ in 0..<3 {
                let before = openCount()
                for _ in 0..<20 { _ = GitReader.runTool(path, args, timeout: limit) }
                growths.append(openCount() - before)
            }
            let growth = growths.min() ?? 0
            #expect(growth < 10, "\(path) grew the open handles by \(growths)")
        }
    }
    @Test func repositoryConfiguredProgramsAreNotRun() throws {
        let dir = try repo(); defer { try? FileManager.default.removeItem(at: dir) }
        let marker = dir.appendingPathComponent(".git/hook-ran")
        let script = dir.appendingPathComponent(".git/mon.sh")
        try Data("#!/bin/sh\ntouch '\(marker.path)'\nprintf '\\0'\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try git(dir, "config", "core.fsmonitor", script.path)
        guard case .ok = GitReader.read(repoPath: dir.path) else { Issue.record("not ok"); return }
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    /// Scripted git: every call is recorded; `script` answers by the first argument.
    private func scripted(_ script: [String: GitReader.ToolResult]) -> (run: ([String], [String: String]) -> GitReader.ToolResult, calls: () -> [String]) {
        final class Log: @unchecked Sendable { var calls: [String] = [] }
        let log = Log()
        return ({ args, _ in log.calls.append(args[0]); return script[args[0]] ?? .failed }, { log.calls })
    }
    private let okListing = GitReader.ToolResult.output(Data())
    private let okStatus = GitReader.ToolResult.output(Data("# branch.oid 1234567890\0# branch.head topic\0? a\0".utf8))
    private func readScripted(_ script: [String: GitReader.ToolResult]) throws -> (RepoState, [String]) {
        let dir = tempDir(); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = scripted(script)
        let state = GitReader.read(repoPath: dir.path, run: s.run)
        return (state, s.calls())
    }
    @Test func mappingOfTheTwoFirstCalls() throws {
        var r = try readScripted(["config": .timedOut, "status": okStatus])
        #expect(r.0 == .timedOut); #expect(r.1 == ["config"])
        r = try readScripted(["config": .failed, "status": okStatus])
        #expect(r.0 == .notARepo); #expect(r.1 == ["config"])
        r = try readScripted(["config": .output(listing([rec("local"), rec("filter..clean")])), "status": okStatus])
        #expect(r.0 == .notARepo); #expect(r.1 == ["config"])
        r = try readScripted(["config": okListing, "status": .timedOut])
        #expect(r.0 == .timedOut); #expect(r.1 == ["config", "status"])
        r = try readScripted(["config": okListing, "status": .failed])
        #expect(r.0 == .notARepo); #expect(r.1 == ["config", "status"])
    }
    @Test func laterTimeoutsOnlyDegradeTheResult() throws {
        // origin/HEAD known, count times out: base known, ahead 0
        var r = try readScripted(["config": okListing, "status": okStatus,
                                  "symbolic-ref": .output(Data("origin/main\n".utf8)), "rev-list": .timedOut])
        #expect(r.0 == .ok(GitSnapshot(branch: "topic", base: "main", ahead: 0, changed: 1)))
        // default branch lookups time out: base = branch
        r = try readScripted(["config": okListing, "status": okStatus, "symbolic-ref": .timedOut, "show-ref": .timedOut])
        #expect(r.0 == .ok(GitSnapshot(branch: "topic", base: "topic", ahead: 0, changed: 1)))
    }
    /// With a 1 ms limit the first real call, the configuration listing, is the one that runs out of time.
    @Test func realListingTimeoutIsTimedOut() throws {
        let dir = try repo(); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path, timeout: 0.001) == .timedOut)
        #expect(GitReader.read(repoPath: dir.path) != .timedOut)
    }
    @Test func everyCallAfterTheListingSwitchesTheRepositoryProgramsOff() throws {
        let dir = tempDir(); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let listed = listing([rec("local"), rec("hook.mark.command"), rec("local"), rec("filter.f.clean")])
        var environments: [String: [String: String]] = [:]
        let state = GitReader.read(repoPath: dir.path) { args, env in
            environments[args[0]] = env
            switch args[0] {
            case "config": return .output(listed)
            case "status": return okStatus
            case "show-ref": return .output(Data())   // main exists
            case "rev-list": return .output(Data("2\n".utf8))
            default: return .failed
            }
        }
        #expect(state == .ok(GitSnapshot(branch: "topic", base: "main", ahead: 2, changed: 1)))
        #expect(environments["config"] == [:])
        let switchOff = GitInfo.overrides(filters: ["f"], hooks: ["mark"])
        for call in ["status", "symbolic-ref", "show-ref", "rev-list"] {
            #expect(environments[call] == switchOff, "\(call)")
        }
    }
    @Test func overridesSwitchFiltersAndHooksOffThroughTheEnvironment() {
        let env = GitInfo.overrides(filters: ["f"], hooks: ["mark", "a.b"])
        var pairs: [String: String] = [:]
        let count = Int(env["GIT_CONFIG_COUNT"] ?? "") ?? 0
        for n in 0..<count { pairs[env["GIT_CONFIG_KEY_\(n)"] ?? "?"] = env["GIT_CONFIG_VALUE_\(n)"] }
        #expect(count == 6)
        #expect(env.count == 1 + 2 * count)
        #expect(pairs == ["filter.f.clean": "", "filter.f.smudge": "", "filter.f.process": "", "filter.f.required": "false",
                          "hook.mark.enabled": "false", "hook.a.b.enabled": "false"])
        #expect(GitInfo.overrides(filters: [], hooks: []) == [:])
    }

    private func listing(_ records: [[UInt8]]) -> Data {
        var d = Data()
        for r in records { d.append(contentsOf: r); d.append(0) }
        return d
    }
    private func rec(_ s: String) -> [UInt8] { Array(s.utf8) }
    @Test func programPlanFromListingBytes() {
        let ok = listing([rec("global"), rec("filter.lfs.clean"), rec("global"), rec("filter.both.clean"),
                          rec("local"), rec("core.bare"), rec("local"), rec("filter.both.smudge"),
                          rec("local"), rec("filter.my.f=x.clean"), rec("local"), rec("filter.a.b.required"),
                          rec("system"), rec("filter.sys.clean"), rec("local"), rec("filter.broken"),
                          rec("worktree"), rec("filter.wt.process"),
                          rec("global"), rec("hook.mine.command"), rec("system"), rec("hook.sys.event"),
                          rec("local"), rec("hook.mark.command"), rec("local"), rec("hook.mark.event"),
                          rec("worktree"), rec("hook.My.Hook.enabled"), rec("local"), rec("hook.alone"),
                          rec("local"), rec("hooks.x.command")])
        #expect(GitInfo.programPlan(ok) == .switchOff(filters: ["a.b", "both", "my.f=x", "wt"], hooks: ["My.Hook", "mark"]))
        #expect(GitInfo.programPlan(Data()) == .switchOff(filters: [], hooks: []))
        #expect(GitInfo.programPlan(listing([rec("global"), rec("filter.lfs.clean")])) == .switchOff(filters: [], hooks: []))
    }
    @Test func oddFilterNamesAndMalformedListingsAreRefused() {
        func plan(_ key: [UInt8]) -> GitInfo.ProgramPlan { GitInfo.programPlan(listing([rec("local"), key])) }
        #expect(plan(rec("filter..clean")) == .refuse)                                   // empty name
        #expect(plan(rec("filter.\u{E9}.clean")) == .refuse)                             // precomposed e-acute
        #expect(plan(rec("filter.\u{D544}\u{D130}.clean")) == .refuse)                    // Hangul
        #expect(plan(rec("filter.") + [0xFF, 0xFE] + rec(".clean")) == .refuse)         // invalid UTF-8
        #expect(plan(rec("filter.\u{301}x.clean")) == .refuse)                           // starts with a combining mark
        #expect(plan(rec("filter.x\u{600}.clean")) == .refuse)                           // ends with a Prepend character
        #expect(plan(rec("filter.a\tb.clean")) == .refuse)                               // control byte
        #expect(GitInfo.programPlan(listing([rec("local")])) == .refuse)                 // odd number of fields
        #expect(GitInfo.programPlan(Data([0x6C, 0x6F, 0x63, 0x61, 0x6C])) == .refuse)   // one unterminated field
        // an odd name defined only in the global scope is left alone
        #expect(GitInfo.programPlan(listing([rec("global"), rec("filter..clean")])) == .switchOff(filters: [], hooks: []))
    }
    @Test func oddHookNamesAreRefusedLikeFilterNames() {
        func plan(_ key: [UInt8]) -> GitInfo.ProgramPlan { GitInfo.programPlan(listing([rec("local"), key])) }
        #expect(plan(rec("hook..command")) == .refuse)                                   // empty name
        #expect(plan(rec("hook.\u{D6C5}.event")) == .refuse)                              // Hangul
        #expect(plan(rec("hook.") + [0xFF] + rec(".command")) == .refuse)                // invalid UTF-8
        #expect(plan(rec("hook.a\u{7F}b.command")) == .refuse)                           // control byte
        #expect(GitInfo.programPlan(listing([rec("global"), rec("hook..command")])) == .switchOff(filters: [], hooks: []))
    }
    @Test func childEnvironmentDropsInheritedGitVariablesAndAddsOurs() {
        let base = ["PATH": "/usr/bin:/bin", "HOME": "/Users/t", "LC_ALL": "ko_KR.UTF-8",
                    "GIT_DIR": "/elsewhere", "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "core.pager", "GIT_EXEC_PATH": "/x"]
        let env = GitReader.childEnvironment(base: base, extra: ["GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "hook.m.enabled",
                                                                  "GIT_CONFIG_VALUE_0": "false"])
        #expect(env == ["PATH": "/usr/bin:/bin", "HOME": "/Users/t", "LC_ALL": "C",
                        "GIT_OPTIONAL_LOCKS": "0", "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0",
                        "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "hook.m.enabled", "GIT_CONFIG_VALUE_0": "false"])
    }
    @Test func childGetsTheFixedEnvironment() {
        let lines = Set((GitReader.runTool("/usr/bin/env", [], timeout: 2) ?? "").split(separator: "\n").map(String.init))
        #expect(lines.contains("GIT_OPTIONAL_LOCKS=0"))
        #expect(lines.contains("GIT_NO_LAZY_FETCH=1"))
        #expect(lines.contains("GIT_TERMINAL_PROMPT=0"))
        #expect(lines.contains("LC_ALL=C"))
    }
    private func filterRepo(required: Bool) throws -> (dir: URL, marker: URL) {
        let dir = try repo()
        let marker = dir.appendingPathComponent(".git/filter-ran")
        let script = dir.appendingPathComponent(".git/clean.sh")
        try Data("#!/bin/sh\ntouch '\(marker.path)'\ncat\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try Data("f.txt filter=my.f=x\n".utf8).write(to: dir.appendingPathComponent(".gitattributes"))
        try Data("one\n".utf8).write(to: dir.appendingPathComponent("f.txt"))
        try git(dir, "add", "-A"); try git(dir, "commit", "-q", "-m", "files")
        try git(dir, "config", "filter.my.f=x.clean", script.path)
        if required { try git(dir, "config", "filter.my.f=x.required", "true") }
        try Data("two\n".utf8).write(to: dir.appendingPathComponent("f.txt"))
        return (dir, marker)
    }
    @Test func repositoryConfiguredFilterIsNotRun() throws {
        let (dir, marker) = try filterRepo(required: false); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .ok(GitSnapshot(branch: "main", base: "main", ahead: 0, changed: 1)))
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    @Test func requiredRepositoryFilterIsNotRunEither() throws {
        let (dir, marker) = try filterRepo(required: true); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .ok(GitSnapshot(branch: "main", base: "main", ahead: 0, changed: 1)))
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    @Test func gitInsideASubmoduleIsNotStarted() throws {
        let sub = try repo(); defer { try? FileManager.default.removeItem(at: sub) }
        let outer = try repo(); defer { try? FileManager.default.removeItem(at: outer) }
        let marker = outer.appendingPathComponent(".git/sub-filter-ran")
        let script = outer.appendingPathComponent(".git/clean.sh")
        try Data("#!/bin/sh\ntouch '\(marker.path)'\ncat\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try Data("s.txt filter=sf\n".utf8).write(to: sub.appendingPathComponent(".gitattributes"))
        try Data("one\n".utf8).write(to: sub.appendingPathComponent("s.txt"))
        try git(sub, "add", "-A"); try git(sub, "commit", "-q", "-m", "s")
        try git(outer, "-c", "protocol.file.allow=always", "submodule", "add", "-q", sub.path, "sm")
        try git(outer, "commit", "-q", "-m", "sm")
        try git(outer.appendingPathComponent("sm"), "config", "filter.sf.clean", script.path)
        try Data("two\n".utf8).write(to: outer.appendingPathComponent("sm/s.txt"))
        guard case .ok = GitReader.read(repoPath: outer.path) else { Issue.record("not ok"); return }
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }

    private func oddFilterRepo(driverHeader: String, attrValue: String) throws -> (dir: URL, marker: URL) {
        let dir = try repo()
        let marker = dir.appendingPathComponent(".git/filter-ran")
        let script = dir.appendingPathComponent(".git/clean.sh")
        try Data("#!/bin/sh\ntouch '\(marker.path)'\ncat\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try Data("f.txt filter=\(attrValue)\n".utf8).write(to: dir.appendingPathComponent(".gitattributes"))
        try Data("one\n".utf8).write(to: dir.appendingPathComponent("f.txt"))
        try git(dir, "add", "-A"); try git(dir, "commit", "-q", "-m", "files")
        let config = dir.appendingPathComponent(".git/config")
        let old = try String(contentsOf: config, encoding: .utf8)
        try Data((old + "[filter \"\(driverHeader)\"]\n\tclean = \(script.path)\n").utf8).write(to: config)
        try Data("two\n".utf8).write(to: dir.appendingPathComponent("f.txt"))
        return (dir, marker)
    }
    @Test func filterWithAnEmptyNameStopsTheStatusCall() throws {
        let (dir, marker) = try oddFilterRepo(driverHeader: "", attrValue: ""); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .notARepo)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    @Test func filterWithANonAsciiNameStopsTheStatusCall() throws {
        let (dir, marker) = try oddFilterRepo(driverHeader: "필터", attrValue: "필터"); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .notARepo)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    /// A repository whose own config defines a hook (git 2.54: `hook.<name>.command` and `.event`) for the events a read
    /// could fire, and whose tracked file no longer matches the index's stat data, so a plain `status` would refresh the
    /// index, write it and fire `post-index-change`.
    private func hookRepo(name: String) throws -> (dir: URL, marker: URL) {
        let dir = try repo()
        let marker = dir.appendingPathComponent(".git/hook-ran")
        let script = dir.appendingPathComponent(".git/hook.sh")
        try Data("#!/bin/sh\ntouch '\(marker.path)'\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let file = dir.appendingPathComponent("f.txt")
        try Data("one\n".utf8).write(to: file)
        try git(dir, "add", "f.txt"); try git(dir, "commit", "-q", "-m", "f")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: file.path)
        let config = dir.appendingPathComponent(".git/config")
        let old = try String(contentsOf: config, encoding: .utf8)
        let events = ["post-index-change", "reference-transaction", "pre-auto-gc"].map { "\tevent = \($0)\n" }.joined()
        try Data((old + "[hook \"\(name)\"]\n\tcommand = \(script.path)\n" + events).utf8).write(to: config)
        return (dir, marker)
    }
    @Test func repositoryConfiguredHookIsNotRun() throws {
        let (dir, marker) = try hookRepo(name: "mark"); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .ok(GitSnapshot(branch: "main", base: "main", ahead: 0, changed: 0)))
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    @Test func hookWithANonAsciiNameStopsTheStatusCall() throws {
        let (dir, marker) = try hookRepo(name: "훅"); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path) == .notARepo)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    @Test func unfinishedReadIsAFailure() {
        let start = Date()
        #expect(GitReader.runTool("/bin/sh", ["-c", "(sleep 4) & echo out"], timeout: 2) == nil)
        #expect(Date().timeIntervalSince(start) < 3.5)   // 1 s wait for the end of output, plus start-up
    }
    @Test func missingObjectIsNotFetchedFromTheNetwork() throws {
        let dir = try repo(); defer { try? FileManager.default.removeItem(at: dir) }
        try Data("one\n".utf8).write(to: dir.appendingPathComponent("f"))   // the empty tree is built into git: need a real tree
        try git(dir, "add", "f"); try git(dir, "commit", "-q", "-m", "f")
        let marker = dir.appendingPathComponent(".git/fetch-ran")
        let script = dir.appendingPathComponent(".git/fetch.sh")
        try Data("#!/bin/sh\ntouch '\(marker.path)'\nexit 1\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try git(dir, "config", "core.repositoryformatversion", "1")
        try git(dir, "config", "extensions.partialClone", "origin")
        try git(dir, "config", "remote.origin.promisor", "true")
        try git(dir, "config", "remote.origin.url", "ext::" + script.path)
        try git(dir, "config", "protocol.ext.allow", "always")
        // remove the tree of HEAD, which `status` needs
        let tree = try Self.output(dir, "rev-parse", "HEAD^{tree}")
        try FileManager.default.removeItem(at: dir.appendingPathComponent(".git/objects/\(tree.prefix(2))/\(tree.dropFirst(2))"))
        #expect(GitReader.read(repoPath: dir.path) == .notARepo)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }
    private static func output(_ dir: URL, _ args: String...) throws -> String {
        let p = Process(); let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["-C", dir.path] + args
        var env = ProcessInfo.processInfo.environment
        env["GIT_CONFIG_GLOBAL"] = "/dev/null"; env["GIT_CONFIG_NOSYSTEM"] = "1"; p.environment = env
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
