import Testing
import Foundation
@testable import HUDCore

@Suite struct FoldStoreTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("foldstore-" + UUID().uuidString, isDirectory: true)
    }

    @Test func missingFileGivesNothingFolded() {
        #expect(FoldStore.load(from: tempDir().appendingPathComponent("state.json")) == [])
    }
    @Test func saveThenLoadRoundTripsAndWritesTheFoldedKey() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        try FoldStore.save(["today", "captures"], to: url)
        #expect(FoldStore.load(from: url) == ["today", "captures"])
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        #expect(json?["folded"] as? [String] == ["today", "captures"])
    }
    @Test func brokenFileGivesNothingFolded() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("state.json")
        try Data("not json".utf8).write(to: url)
        #expect(FoldStore.load(from: url) == [])
    }
    @Test func nonStringsAndRepeatsAreDropped() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("state.json")
        try Data(#"{"folded": ["today", 3, "today", "core"]}"#.utf8).write(to: url)
        #expect(FoldStore.load(from: url) == ["today", "core"])
    }
    @Test func atMostThirtyTwoEntriesAreRead() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        try FoldStore.save((0..<40).map { "w\($0)" }, to: url)
        #expect(FoldStore.load(from: url).count == 32)
    }
    @Test func saveCreatesMissingFolders() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("a/b/state.json")
        try FoldStore.save(["core"], to: url)
        #expect(FoldStore.load(from: url) == ["core"])
    }
    @Test func foldingAndUnfoldingUpdateTheList() {
        #expect(FoldStore.updating([], id: "today", folded: true) == ["today"])
        #expect(FoldStore.updating(["today"], id: "today", folded: true) == ["today"])
        #expect(FoldStore.updating(["today", "core"], id: "today", folded: false) == ["core"])
        #expect(FoldStore.updating(["core"], id: "today", folded: false) == ["core"])
    }
    @Test func atMostThirtyTwoIdsAreKeptInMemoryToo() {
        let full = (0..<32).map { "w\($0)" }
        #expect(FoldStore.updating(full, id: "new", folded: true) == full)
        #expect(FoldStore.updating(full, id: "w0", folded: true).count == 32)
        #expect(FoldStore.updating(full, id: "w0", folded: false) == Array(full.dropFirst()))
    }
    @Test func stateFileLivesNextToTheConfig() {
        #expect(Paths.stateFile(home: "/Users/x").path == "/Users/x/.config/bridge-hud/state.json")
    }
}
