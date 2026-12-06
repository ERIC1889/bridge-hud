import Testing
import Foundation
@testable import HUDCore

private let seoul: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return c
}()
private func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
    seoul.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}
private let projects = [Project(name: "A", path: "/a"), Project(name: "B", path: "/b"), Project(name: "C", path: "/c")]

@Suite struct CarryOnTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("carryon-" + UUID().uuidString, isDirectory: true)
    }

    @Test func memoIsOneLineTrimmedAndCapped() {
        #expect(CarryOnStore.cleanMemo("  첫 줄\n둘째\t줄  \r\n ") == "첫 줄 둘째 줄")
        #expect(CarryOnStore.cleanMemo(String(repeating: "가", count: 300)).count == 200)
        #expect(CarryOnStore.cleanMemo(" \n\t ") == "")
    }
    @Test func missingFileIsEmptyAndReadable() {
        let r = CarryOnStore.load(from: tempDir().appendingPathComponent("carryon.json"))
        #expect(r.data == CarryOnData())
        #expect(r.readable)
    }
    @Test func saveThenLoadRoundTripsWithPrivateMode() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("carryon.json")
        let data = CarryOnData(current: "B", memos: ["B": Memo(text: "첫 응답까지 걸리는 시간 확인", editedAt: Date(timeIntervalSince1970: 1_796_540_000))])
        try CarryOnStore.save(data, to: url, keepBroken: false)
        #expect(CarryOnStore.load(from: url).data == data)
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        #expect(mode?.int16Value == 0o600)
    }
    @Test func brokenFileIsKeptAsideOnSave() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("carryon.json")
        try Data("{ 손으로 고치다 만 파일".utf8).write(to: url)
        let r = CarryOnStore.load(from: url)
        #expect(r.data == CarryOnData())
        #expect(!r.readable)
        try CarryOnStore.save(CarryOnData(current: "A"), to: url, keepBroken: true)
        let kept = try String(contentsOf: dir.appendingPathComponent("carryon.json.broken"), encoding: .utf8)
        #expect(kept == "{ 손으로 고치다 만 파일")
        #expect(CarryOnStore.load(from: url).data.current == "A")
    }
    @Test func aBadMemoIsSkippedAndTheFileCountsAsUnreadable() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("carryon.json")
        try Data(#"{"current":7,"memos":{"A":{"text":"좋은 것","editedAt":100},"B":{"text":3},"C":"x"}}"#.utf8).write(to: url)
        let r = CarryOnStore.load(from: url)
        #expect(!r.readable)
        #expect(r.data == CarryOnData(current: nil, memos: ["A": Memo(text: "좋은 것", editedAt: Date(timeIntervalSince1970: 100))]))
    }
    @Test func aMemoWithATextDateKeepsTheOldFileOnTheFirstSave() throws {
        let dir = tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("carryon.json")
        let old = #"{"current":"A","memos":{"A":{"text":"좋은 것","editedAt":100},"B":{"text":"손으로 적은 것","editedAt":"어제"}}}"#
        try Data(old.utf8).write(to: url)
        let r = CarryOnStore.load(from: url)
        #expect(!r.readable)
        #expect(r.data == CarryOnData(current: "A", memos: ["A": Memo(text: "좋은 것", editedAt: Date(timeIntervalSince1970: 100))]))
        try CarryOnStore.save(r.data, to: url, keepBroken: !r.readable)
        #expect(try String(contentsOf: dir.appendingPathComponent("carryon.json.broken"), encoding: .utf8) == old)
    }
    @Test func currentIsTheStoredOneThenTheLatestEditedThenTheFirst() {
        let memos = ["A": Memo(text: "a", editedAt: at(2026, 12, 1, 9, 0)), "C": Memo(text: "c", editedAt: at(2026, 12, 5, 9, 0)),
                     "Gone": Memo(text: "g", editedAt: at(2026, 12, 6, 9, 0))]
        #expect(CarryOnStore.currentProject(CarryOnData(current: "B", memos: memos), projects: projects)?.name == "B")
        #expect(CarryOnStore.currentProject(CarryOnData(current: "Gone", memos: memos), projects: projects)?.name == "C")
        #expect(CarryOnStore.currentProject(CarryOnData(), projects: projects)?.name == "A")
        #expect(CarryOnStore.currentProject(CarryOnData(current: "A"), projects: []) == nil)
    }
    @Test func nextCyclesThroughTheList() {
        #expect(CarryOnStore.nextProject(after: "A", projects: projects)?.name == "B")
        #expect(CarryOnStore.nextProject(after: "C", projects: projects)?.name == "A")
        #expect(CarryOnStore.nextProject(after: "nope", projects: projects)?.name == "A")
        #expect(CarryOnStore.nextProject(after: nil, projects: projects)?.name == "A")
        #expect(CarryOnStore.nextProject(after: "A", projects: []) == nil)
    }
    @Test func settingAMemoCleansItAndMakesTheProjectCurrent() {
        let t1 = at(2026, 12, 6, 14, 2), t2 = at(2026, 12, 6, 15, 0)
        let one = CarryOnStore.settingMemo(CarryOnData(current: "A"), project: "B", text: " 새\n할 일 ", at: t1)
        #expect(one == CarryOnData(current: "B", memos: ["B": Memo(text: "새 할 일", editedAt: t1)]))
        #expect(CarryOnStore.settingMemo(one, project: "B", text: "새 할 일  ", at: t2) == one)
        #expect(CarryOnStore.settingMemo(one, project: "B", text: "", at: t2).memos["B"] == Memo(text: "", editedAt: t2))
    }
    @Test func anEmptyTextForAProjectWithoutAMemoChangesNothing() {
        let before = CarryOnData(current: "A")
        #expect(CarryOnStore.settingMemo(before, project: "B", text: "  \n ", at: at(2026, 12, 6, 14, 2)) == before)
    }
    @Test func lastLabelSaysTodayYesterdayOrTheDate() {
        let now = at(2026, 12, 6, 20, 0)
        #expect(CarryOnStore.lastLabel(nil, now: now, calendar: seoul) == "")
        #expect(CarryOnStore.lastLabel(at(2026, 12, 6, 14, 2), now: now, calendar: seoul) == "오늘 14:02")
        #expect(CarryOnStore.lastLabel(at(2026, 12, 5, 23, 10), now: now, calendar: seoul) == "어제 23:10")
        #expect(CarryOnStore.lastLabel(at(2026, 12, 3, 9, 5), now: now, calendar: seoul) == "12월 3일")
        #expect(CarryOnStore.lastLabel(at(2025, 12, 3, 9, 5), now: now, calendar: seoul) == "2025년 12월 3일")
    }
}
