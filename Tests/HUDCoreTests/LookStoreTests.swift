import Testing
import Foundation
@testable import HUDCore

@Suite struct LookStoreTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("lookstore-" + UUID().uuidString, isDirectory: true)
    }
    private func write(_ text: String, in dir: URL, as name: String) throws -> URL {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func missingFileGivesTheFirstHUD() {
        #expect(LookStore.load(from: tempDir().appendingPathComponent("state.json")) == Look())
        #expect(Look().theme == "Bridge Original")
    }
    @Test func saveThenLoadRoundTripsAndKeepsTheOtherKeys() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        try FoldStore.save(["today"], to: url)
        let look = Look(theme: "Glass", hidden: ["captures", "fixture"], sized: ["today": 1.25])
        try LookStore.save(look, to: url)
        #expect(LookStore.load(from: url) == look)
        #expect(FoldStore.load(from: url) == ["today"])
    }
    @Test func loadKeepsOnlyWidgetsAndNumbers() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try write(#"{"theme": "  Glass  ", "hidden": ["log", "nope", 3, "briefing", "log"], "sized": {"today": 9, "core": "big", "nope": 1.2, "log": 0.7}}"#,
                            in: dir, as: "state.json")
        let look = LookStore.load(from: url)
        #expect(look.theme == "Glass")
        #expect(look.hidden == ["briefing", "log"]) // in the page's order, once each
        #expect(look.sized == ["today": 1.5, "log": 0.7])
    }
    @Test func anEmptyOrLongThemeNameIsCleaned() {
        #expect(LookStore.choosing("   ", in: Look()).theme == "Bridge Original")
        #expect(LookStore.choosing(String(repeating: "가", count: 60), in: Look()).theme.count == 40)
    }
    @Test func showingTurnsOneWidgetOffAndOn() {
        let off = LookStore.showing("today", false, in: Look(hidden: ["log"]))
        #expect(off.hidden == ["today", "log"])
        #expect(LookStore.showing("log", true, in: off).hidden == ["today"])
        #expect(LookStore.showing("nope", false, in: off) == off)
    }
    @Test func sizingKeepsSizesInRangeAndForgetsOnNil() {
        let big = LookStore.sizing("core", to: 3, in: Look())
        #expect(big.sized == ["core": 1.5])
        #expect(LookStore.sizing("core", to: 0.733, in: big).sized == ["core": 0.73])
        #expect(LookStore.sizing("core", to: .nan, in: big) == big)
        #expect(LookStore.sizing("core", to: nil, in: big).sized.isEmpty)
        #expect(LookStore.sizing("nope", to: 1.2, in: big) == big)
    }
    @Test func aSizeMessageIsANumberOrNullForTheWidgetsOwnSize() {
        #expect(LookStore.requestedSize(NSNumber(value: 1.2)) == .some(1.2))
        #expect(LookStore.requestedSize(NSNull()) == .some(nil))
        #expect(LookStore.requestedSize("big") == nil)
        #expect(LookStore.requestedSize(nil) == nil)
    }
    @Test func customThemesReadsBothExportShapes() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let all = try write(#"{"내 테마": {"look": "glass"}, "": {"look": "minimal"}, "숫자": 3}"#, in: dir, as: "all.json")
        #expect(Array(LookStore.customThemes(at: all).keys) == ["내 테마"])
        let one = try write(##"{"name": "하나", "look": "flip", "accent": "#ff8800"}"##, in: dir, as: "one.json")
        #expect((LookStore.customThemes(at: one)["하나"] as? [String: Any])?["accent"] as? String == "#ff8800")
        let broken = try write("not json", in: dir, as: "broken.json")
        #expect(LookStore.customThemes(at: broken).isEmpty)
        #expect(LookStore.customThemes(at: dir.appendingPathComponent("missing.json")).isEmpty)
    }
    @Test func aTooLargeThemesFileIsNotRead() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pad = String(repeating: " ", count: LookStore.themesFileLimit)
        let url = try write(#"{"내 테마": {"look": "glass"}}"# + pad, in: dir, as: "themes.json")
        #expect(LookStore.customThemes(at: url).isEmpty)
    }
    @Test func atMostFortyOwnThemes() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let body = (0..<50).map { "\"t\($0)\": {\"look\": \"glass\"}" }.joined(separator: ",")
        let url = try write("{" + body + "}", in: dir, as: "themes.json")
        #expect(LookStore.customThemes(at: url).count == 40)
    }
    @Test func namesListBuiltInsFirstAndOwnOnesOnce() {
        let names = LookStore.themeNames(custom: ["Glass": [:], "내 테마": [:]])
        #expect(names.prefix(14) == ArraySlice(LookStore.builtInThemes))
        #expect(names.last == "내 테마")
        #expect(names.count == 15)
    }
    /// The menus name the page's themes and widgets: the lists here must be the page's.
    @Test func listsMatchThePage() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let themes = try String(contentsOf: root.appendingPathComponent("web/js/themes.js"), encoding: .utf8)
        let names = themes.split(separator: "\n").compactMap { line -> String? in
            guard line.hasPrefix("  '"), line.contains("': { look:") else { return nil }
            return String(line.dropFirst(3).prefix { $0 != "'" })
        }
        #expect(names == LookStore.builtInThemes)
        #expect(themes.contains("DEFAULT_THEME = '\(LookStore.defaultTheme)'"))
        let fold = try String(contentsOf: root.appendingPathComponent("web/js/fold.js"), encoding: .utf8)
        let ids = LookStore.widgets.map { "'\($0.id)'" }.joined(separator: ", ")
        #expect(fold.contains("FOLD_IDS = [\(ids)]"))
        for w in LookStore.widgets { #expect(themes.contains("\(w.id): '\(w.label)'")) }
    }
}
