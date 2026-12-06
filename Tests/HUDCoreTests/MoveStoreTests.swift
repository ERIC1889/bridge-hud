import Testing
import Foundation
@testable import HUDCore

@Suite struct MoveStoreTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("movestore-" + UUID().uuidString, isDirectory: true)
    }
    private typealias Offset = MoveStore.Offset

    @Test func nothingIsMovedWithoutAFile() {
        #expect(MoveStore.load(from: tempDir().appendingPathComponent("state.json")) == [:])
    }
    @Test func aMoveIsRoundedKeptInReachAndRemembered() {
        var all = MoveStore.updating([:], id: "today", x: 3.14159, y: -2.5)
        #expect(all == ["today": Offset(x: 3.14, y: -2.5)])
        all = MoveStore.updating(all, id: "core", x: 5000, y: -5000)
        #expect(all["core"] == Offset(x: 200, y: -200))
        // back at its own place: forgotten
        all = MoveStore.updating(all, id: "today", x: 0.001, y: 0)
        #expect(all["today"] == nil)
        // not a number, or not a unit's name: nothing changes
        #expect(MoveStore.updating(all, id: "core", x: .nan, y: 1) == all)
        #expect(MoveStore.updating(all, id: "core", x: 1, y: .infinity) == all)
        #expect(MoveStore.updating(all, id: "co re", x: 1, y: 1) == all)
        #expect(MoveStore.updating(all, id: "", x: 1, y: 1) == all)
        #expect(MoveStore.updating(all, id: String(repeating: "a", count: 33), x: 1, y: 1) == all)
    }
    @Test func atMostThirtyTwoUnitsAreRemembered() {
        var all: [String: Offset] = [:]
        for i in 1...40 { all = MoveStore.updating(all, id: "u\(i)", x: 1, y: 1) }
        #expect(all.count == 32)
        // one that is already there can still be moved
        #expect(MoveStore.updating(all, id: "u1", x: 2, y: 2)["u1"] == Offset(x: 2, y: 2))
    }
    @Test func theFoldsAndTheMovesShareTheFileWithoutLosingEachOther() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        try FoldStore.save(["today"], to: url)
        try MoveStore.save(["core": Offset(x: 1.5, y: -2)], to: url)
        #expect(FoldStore.load(from: url) == ["today"])
        #expect(MoveStore.load(from: url) == ["core": Offset(x: 1.5, y: -2)])
        try FoldStore.save(["log"], to: url)
        #expect(FoldStore.load(from: url) == ["log"])
        #expect(MoveStore.load(from: url) == ["core": Offset(x: 1.5, y: -2)])
        try MoveStore.save([:], to: url)
        #expect(MoveStore.load(from: url) == [:])
        #expect(FoldStore.load(from: url) == ["log"])
    }
    @Test func anOddOrBrokenFileGivesOnlyWhatCanBeRead() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("state.json")
        try Data(#"{"moved":{"today":{"x":"a","y":1},"core":{"x":2},"log":7,"bad name":{"x":1,"y":1},"fixture":{"x":1,"y":900},"debrief":{"x":0,"y":0}}}"#.utf8).write(to: url)
        #expect(MoveStore.load(from: url) == ["fixture": Offset(x: 1, y: 200)])
        try Data(#"{"moved":[1,2]}"#.utf8).write(to: url)
        #expect(MoveStore.load(from: url) == [:])
        try Data("{broken".utf8).write(to: url)
        #expect(MoveStore.load(from: url) == [:])
    }
    @Test func thePageGetsPlainNumbers() {
        let value = MoveStore.payload(["today": Offset(x: 1.5, y: -2)])
        #expect(value["today"] as? [String: Double] == ["x": 1.5, "y": -2])
        #expect(MoveStore.payload([:]).isEmpty)
    }
}
