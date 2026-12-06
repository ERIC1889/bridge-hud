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
            // Other suites run in parallel and may open a few handles; a leak adds one or two per call (20 calls: 20 or more).
            let before = openCount()
            for _ in 0..<20 { _ = GitReader.runTool(path, args, timeout: limit) }
            let growth = openCount() - before
            #expect(growth < 10, "\(path) grew the open handles by \(growth)")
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
    @Test func statusThatRunsOutOfTimeIsTimedOut() throws {
        let dir = try repo(); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(GitReader.read(repoPath: dir.path, timeout: 0.001) == .timedOut)
        #expect(GitReader.read(repoPath: dir.path) != .timedOut)
    }

    @Test func filterDriversComeFromRepositoryScopesOnly() {
        let out = "global\0filter.lfs.clean\0global\0filter.both.clean\0local\0core.bare\0"
            + "local\0filter.both.smudge\0local\0filter.my.f=x.clean\0local\0filter.a.b.required\0"
            + "system\0filter.sys.clean\0local\0filter.broken\0worktree\0filter.wt.process\0"
        #expect(GitInfo.filterDriversToNeutralise(out) == ["a.b", "both", "my.f=x", "wt"])
        #expect(GitInfo.filterDriversToNeutralise("") == [])
    }
    @Test func childEnvironmentIsFixedAndDropsInheritedGitVariables() {
        setenv("GIT_BRIDGE_HUD_TEST", "1", 1); defer { unsetenv("GIT_BRIDGE_HUD_TEST") }
        let lines = Set((GitReader.runTool("/usr/bin/env", [], timeout: 2) ?? "").split(separator: "\n").map(String.init))
        #expect(lines.contains("GIT_OPTIONAL_LOCKS=0"))
        #expect(lines.contains("GIT_NO_LAZY_FETCH=1"))
        #expect(lines.contains("GIT_TERMINAL_PROMPT=0"))
        #expect(lines.contains("LC_ALL=C"))
        #expect(!lines.contains { $0.hasPrefix("GIT_BRIDGE_HUD_TEST") })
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
}
