import Testing
import Foundation
@testable import HUDCore

private let now = Date(timeIntervalSince1970: 1_796_600_000)
private func ago(_ seconds: Double) -> Date { now.addingTimeInterval(-seconds) }
private let day = 86400.0
private func cap(_ name: String, _ age: Double, kept: Bool = false, project: String? = nil) -> Capture {
    Capture(url: URL(fileURLWithPath: "/c/" + (kept ? "Keep/" : "") + (project.map { $0 + "/" } ?? "") + name), taken: ago(age), kept: kept, project: project)
}

@Suite struct CaptureRulesTests {
    @Test func whatCountsAsACapture() {
        for name in ["a.png", "스크린샷 2026-12-07 오후 2.32.05.png", "b.JPG", "c.heic", "d.tiff"] { #expect(CaptureRules.isCaptureName(name)) }
        for name in [".a.png", "notes.txt", "a.pdf", "png", "a.png.download", ".DS_Store"] { #expect(!CaptureRules.isCaptureName(name)) }
    }
    @Test func cleanUpTakesOnlyOldCapturesThatAreNotKept() {
        let all = [cap("new.png", 60), cap("six.png", 6.9 * day), cap("old.png", 7.1 * day), cap("kept.png", 30 * day, kept: true),
                   cap("kept2.png", 30 * day, kept: true, project: "A")]
        #expect(CaptureRules.expired(all, now: now, days: 7).map(\.url.lastPathComponent) == ["old.png"])
        #expect(CaptureRules.expired(all, now: now, days: 1).map(\.url.lastPathComponent) == ["six.png", "old.png"])
        // A setting that makes no sense is the default, never "clean everything".
        #expect(CaptureRules.expired(all, now: now, days: 0).map(\.url.lastPathComponent) == ["old.png"])
        #expect(CaptureRules.expired(all, now: now, days: -3).map(\.url.lastPathComponent) == ["old.png"])
        #expect(CaptureRules.keepDays(nil) == 7 && CaptureRules.keepDays(14) == 14 && CaptureRules.keepDays(9999) == 7)
    }
    @Test func newestFirstAndTheSummary() {
        let all = [cap("b.png", 100), cap("a.png", 100), cap("c.png", 10), cap("k.png", 3 * day, kept: true), cap("old.png", 9 * day)]
        #expect(CaptureRules.recent(all, limit: 4).map(\.url.lastPathComponent) == ["c.png", "a.png", "b.png", "k.png"])
        #expect(CaptureRules.recent(all, limit: 0).isEmpty)
        #expect(CaptureRules.summary(all, now: now, days: 7) == "최근 7일 4장")
        #expect(CaptureRules.summary([], now: now, days: 7) == "최근 7일 0장")
    }
    @Test func labels() {
        #expect(CaptureRules.age(ago(5), now: now) == "방금")
        #expect(CaptureRules.age(ago(125), now: now) == "2분 전")
        #expect(CaptureRules.age(ago(3700), now: now) == "1시간 전")
        #expect(CaptureRules.age(ago(3.5 * day), now: now) == "3일 전")
        #expect(CaptureRules.age(now.addingTimeInterval(50), now: now) == "방금") // a clock that went back
        #expect(CaptureRules.label(cap("로그인 오류.png", 3 * day, kept: true), now: now) == "로그인 오류")
        #expect(CaptureRules.label(cap("캡처 2026-12-07 14.32.05.png", 3 * day, kept: true), now: now) == "3일 전")
        #expect(CaptureRules.label(cap("스크린샷 2026-12-07 오후 2.32.05.png", 2 * 3600, kept: true), now: now) == "2시간 전")
        #expect(CaptureRules.label(cap("로그인 오류.png", 125), now: now) == "2분 전") // not kept: always the age
    }
    @Test func theButtonsFileName() {
        var seoul = Calendar(identifier: .gregorian)
        seoul.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let date = seoul.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 14, minute: 32, second: 5))!
        let name = CaptureRules.fileName(at: date, calendar: seoul)
        #expect(name == "캡처 2026-12-07 14.32.05.png")
        #expect(CaptureRules.isCaptureName(name))
    }
    @Test func namesBecomeOnePathComponent() {
        #expect(CaptureRules.cleanName("  로그인 오류  ") == "로그인 오류")
        #expect(CaptureRules.cleanName("../../etc/passwd") == "-..-etc-passwd")
        #expect(CaptureRules.cleanName("a/b:c\\d\ne") == "a-b-c-d-e")
        #expect(CaptureRules.cleanName(" . ") == "")
        #expect(CaptureRules.cleanName(String(repeating: "가", count: 100)).count == 60)
    }
    @Test func whereAKeptCaptureGoes() {
        let root = URL(fileURLWithPath: "/c")
        let file = URL(fileURLWithPath: "/c/캡처 2026-12-07 14.32.05.png")
        let none: (URL) -> Bool = { _ in false }
        #expect(CaptureRules.keepURL(root: root, file: file, name: nil, project: nil, exists: none).path == "/c/Keep/캡처 2026-12-07 14.32.05.png")
        #expect(CaptureRules.keepURL(root: root, file: file, name: " 로그인 오류 ", project: "Example / 백엔드", exists: none).path
            == "/c/Keep/Example - 백엔드/로그인 오류.png")
        // Whatever is typed stays one folder and one file under Keep/.
        #expect(CaptureRules.keepURL(root: root, file: file, name: "../x", project: "../..", exists: none).path == "/c/Keep/-/-x.png")
        #expect(CaptureRules.keepURL(root: root, file: file, name: "..", project: ".", exists: none).path == "/c/Keep/캡처 2026-12-07 14.32.05.png")
        // A name that is taken gets a number; the file already there is never replaced.
        let taken: Set<String> = ["/c/Keep/로그인 오류.png", "/c/Keep/로그인 오류 2.png"]
        #expect(CaptureRules.keepURL(root: root, file: file, name: "로그인 오류", project: nil) { taken.contains($0.path) }.path == "/c/Keep/로그인 오류 3.png")
        let kept = URL(fileURLWithPath: "/c/Keep/A/로그인 오류.png")
        #expect(CaptureRules.releaseURL(root: root, file: kept, exists: none).path == "/c/로그인 오류.png")
        #expect(CaptureRules.releaseURL(root: root, file: kept) { $0.path == "/c/로그인 오류.png" }.path == "/c/로그인 오류 2.png")
    }
    @Test func aCapturePutBackOrMovedInGetsItsDaysAgain() {
        let old = URL(fileURLWithPath: "/c/old.png")
        let back = Capture(url: old, taken: ago(30 * day), arrived: ago(3600))
        let stale = Capture(url: old, taken: ago(30 * day), arrived: ago(8 * day))
        let unknown = Capture(url: old, taken: ago(30 * day))
        #expect(CaptureRules.expired([back], now: now, days: 7).isEmpty)
        #expect(CaptureRules.expired([stale, unknown], now: now, days: 7).count == 2)
        // A kept one is never taken, whenever it arrived.
        #expect(CaptureRules.expired([Capture(url: old, taken: ago(30 * day), kept: true, arrived: ago(30 * day))], now: now, days: 7).isEmpty)
    }
    @Test func aMoveIntoTheFolderIsWhenItArrived() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("bridgehud-arr-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let captures = root.appendingPathComponent("Captures", isDirectory: true)
        try fm.createDirectory(at: captures, withIntermediateDirectories: true)
        let outside = root.appendingPathComponent("a.png")
        try Data([1, 2, 3]).write(to: outside)
        let created = Date().addingTimeInterval(-30 * day)
        try fm.setAttributes([.creationDate: created], ofItemAtPath: outside.path)
        try fm.moveItem(at: outside, to: captures.appendingPathComponent("a.png"))
        let found = try #require(CaptureRules.scan(root: captures).first)
        #expect(abs(found.taken.timeIntervalSince(created)) < 2)
        #expect(CaptureRules.expired([found], now: Date(), days: 7).isEmpty)
    }
    @Test func aLinkedKeepFolderIsNotInside() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("bridgehud-link-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: base) }
        let root = base.appendingPathComponent("Captures", isDirectory: true)
        let elsewhere = base.appendingPathComponent("Elsewhere", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: root.appendingPathComponent("Keep"), withDestinationURL: elsewhere)
        // Neither file exists yet: a move there would go through the link and out of the folder.
        #expect(!CaptureRules.isInside(root.appendingPathComponent("Keep/a.png"), root: root))
        #expect(!CaptureRules.isInside(root.appendingPathComponent("Keep/P/a.png"), root: root))
        #expect(CaptureRules.isInside(root.appendingPathComponent("Real/P/a.png"), root: root))
        #expect(CaptureRules.isInside(root.appendingPathComponent("a.png"), root: root))
    }
    @Test func insideTheFolderOnly() {
        let root = URL(fileURLWithPath: "/c/Captures")
        #expect(CaptureRules.isInside(URL(fileURLWithPath: "/c/Captures/a.png"), root: root))
        #expect(CaptureRules.isInside(URL(fileURLWithPath: "/c/Captures/Keep/A/a.png"), root: root))
        #expect(!CaptureRules.isInside(URL(fileURLWithPath: "/c/Captures/../other/a.png"), root: root))
        #expect(!CaptureRules.isInside(URL(fileURLWithPath: "/c/Captures2/a.png"), root: root))
        #expect(!CaptureRules.isInside(root, root: root))
        #expect(CaptureRules.root(home: "/Users/u").path == "/Users/u/Pictures/Captures")
    }
    @Test func scanningTheFolder() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("bridgehud-cap-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let keep = root.appendingPathComponent("Keep/A", isDirectory: true)
        try fm.createDirectory(at: keep, withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Sub", isDirectory: true), withIntermediateDirectories: true)
        let png = Data([0x89, 0x50, 0x4E, 0x47])
        for path in ["a.png", "notes.txt", ".hidden.png", "Sub/deep.png", "Keep/k.png", "Keep/A/p.jpg", "Keep/A/readme.md"] {
            try png.write(to: root.appendingPathComponent(path))
        }
        try Data().write(to: root.appendingPathComponent("empty.png")) // still being written
        try fm.createDirectory(at: root.appendingPathComponent("folder.png", isDirectory: true), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: root.appendingPathComponent("link.png"), withDestinationURL: root.appendingPathComponent("notes.txt"))
        let found = CaptureRules.scan(root: root).sorted { $0.url.path < $1.url.path }
        #expect(found.map { $0.url.resolvingSymlinksInPath().path.replacingOccurrences(of: root.path + "/", with: "") } == ["Keep/A/p.jpg", "Keep/k.png", "a.png"])
        #expect(found.map(\.kept) == [true, true, false])
        #expect(found.map(\.project) == ["A", nil, nil])
        #expect(CaptureRules.scan(root: root.appendingPathComponent("missing")).isEmpty)
    }
}
