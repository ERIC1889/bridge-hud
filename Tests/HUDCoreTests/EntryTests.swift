import Testing
import Foundation
@testable import HUDCore

private let seoul: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return c
}()
private func at(_ d: Int, _ h: Int, _ mi: Int) -> Date {
    seoul.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: mi))!
}
private func scratch() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("bridgehud-entry-\(UUID().uuidString)", isDirectory: true)
}

@Suite struct EntryTests {
    @Test func kindsGoRound() {
        let all = EntryKind.allCases
        #expect(all.map(\.label) == ["메모", "문제", "결정", "해결"])
        #expect(EntryKind.memo.moved(by: 1, in: all) == .problem)
        #expect(EntryKind.fix.moved(by: 1, in: all) == .memo)
        #expect(EntryKind.memo.moved(by: -1, in: all) == .fix)
        #expect(EntryKind.problem.moved(by: 1, in: [.memo]) == .memo)
        #expect(EntryKind.memo.moved(by: 1, in: [.memo]) == .memo)
    }
    @Test func textIsOneTrimmedLine() {
        #expect(EntryText.clean("  줄\n바꿈\t탭  ") == "줄 바꿈 탭")
        #expect(EntryText.clean(" \n ") == "")
        #expect(EntryText.clean(String(repeating: "가", count: 600)).count == 500)
    }
    @Test func journalLineAndFileName() {
        #expect(Journal.line(kind: .problem, text: " 스트림이\n끊김 ", at: at(7, 14, 32), calendar: seoul) == "- 2026-12-07 14:32 [문제] 스트림이 끊김")
        #expect(Journal.line(kind: .fix, text: "고침", at: at(7, 9, 5), calendar: seoul) == "- 2026-12-07 09:05 [해결] 고침")
        #expect(Journal.fileName(for: "Example / 백엔드") == "Example - 백엔드.md")
        #expect(Journal.fileName(for: "../../etc/passwd") == "-..-etc-passwd.md")
        #expect(Journal.fileName(for: " . ") == "project.md")
        #expect(Journal.fileName(for: "a:b\\c\u{0}d") == "a-b-c-d.md")
        #expect(Journal.file(home: "/Users/u", project: "A").path == "/Users/u/.config/bridge-hud/journal/A.md")
    }
    @Test func appendCreatesTheFileThenAddsLines() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("journal/A.md")
        try Journal.append("- 2026-12-07 14:32 [문제] 하나", to: file, project: "A")
        try Journal.append("- 2026-12-07 14:40 [결정] 둘", to: file, project: "A")
        #expect(try String(contentsOf: file, encoding: .utf8) == "# A 기록\n\n- 2026-12-07 14:32 [문제] 하나\n- 2026-12-07 14:40 [결정] 둘\n")
        try Data("# A 기록\n\n- 손으로 고친 줄".utf8).write(to: file) // no line break at the end
        try Journal.append("- 2026-12-07 15:00 [해결] 셋", to: file, project: "A")
        #expect(try String(contentsOf: file, encoding: .utf8) == "# A 기록\n\n- 손으로 고친 줄\n- 2026-12-07 15:00 [해결] 셋\n")
        try Data().write(to: file)
        try Journal.append("- 넷", to: file, project: "A")
        #expect(try String(contentsOf: file, encoding: .utf8) == "- 넷\n")
    }
    @Test func memoQueueKeepsUnsentMemosInOrder() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("unsent-memos.json")
        #expect(MemoQueue.load(from: file).queue.items.isEmpty)
        #expect(MemoQueue.load(from: file).readable)
        var queue = MemoQueue()
        let first = queue.add(" 우유 사기\n", at: at(7, 10, 0))
        let blank = queue.add("   ", at: at(7, 10, 1))
        let second = queue.add("둘째", at: at(7, 10, 2))
        #expect(first && !blank && second)
        try queue.save(to: file)
        let loaded = MemoQueue.load(from: file)
        #expect(loaded.readable)
        #expect(loaded.queue == queue)
        #expect(loaded.queue.items.map(\.text) == ["우유 사기", "둘째"])
        try Data("not json".utf8).write(to: file)
        #expect(!MemoQueue.load(from: file).readable)
        var full = MemoQueue(items: Array(repeating: MemoQueue.Item(text: "x", at: at(7, 10, 0)), count: 500))
        let overflow = full.add("넘침", at: at(7, 10, 0))
        #expect(!overflow)
        #expect(MemoQueue.file(home: "/Users/u").path == "/Users/u/.config/bridge-hud/unsent-memos.json")
    }

    @Test func anEntryThatCannotBeReadDoesNotHideTheOthers() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("unsent-memos.json")
        let text = #"{"items":[{"text":"첫째","at":"2026-12-07T01:00:00Z"},{"text":7,"at":"2026-12-07T01:00:01Z"},"#
            + #"{"text":"셋째","at":"어제"},{"text":"넷째","at":"2026-12-07T01:00:03Z"}]}"#
        try Data(text.utf8).write(to: file)
        let loaded = MemoQueue.load(from: file)
        #expect(loaded.queue.items.map(\.text) == ["첫째", "넷째"])
        #expect(!loaded.readable) // the file is kept aside before it is written again
        try Data(#"{"items":"none"}"#.utf8).write(to: file)
        #expect(!MemoQueue.load(from: file).readable)
    }

    @Test func theLastMemosAreKeptForTheHUD() {
        let items = (1...60).map { MemoQueue.Item(text: "메모 \($0)", at: at(7, 10, 0).addingTimeInterval(Double($0) * 60)) }
        let kept = items.reduce(into: [MemoQueue.Item]()) { $0 = RecentMemos.adding($1, to: $0) }
        #expect(kept.count == 50 && kept.first?.text == "메모 11" && kept.last?.text == "메모 60")
        let calendar = seoul
        let now = at(7, 10, 0).addingTimeInterval(61 * 60)
        let rows = RecentMemos.rows(kept, queue: MemoQueue(items: [items[57], items[59]]), now: now, calendar: calendar)
        #expect(rows.map { $0["text"] as? String } == ["메모 60", "메모 59", "메모 58"])
        #expect(rows.map { $0["waiting"] as? Bool } == [true, false, true])
        #expect(rows.allSatisfy { ($0["when"] as? String)?.count == 5 && $0["old"] as? Bool == false })
        let later = RecentMemos.rows(kept, queue: MemoQueue(), now: now.addingTimeInterval(3 * 86400), calendar: calendar)
        #expect(later.allSatisfy { $0["old"] as? Bool == true && $0["waiting"] as? Bool == false })
        #expect(RecentMemos.rows([], queue: MemoQueue(), now: now, calendar: calendar).isEmpty)
        #expect(RecentMemos.file(home: "/Users/u").path == "/Users/u/.config/bridge-hud/recent-memos.json")
    }

    @Test func typedTextIsReadableByTheUserOnly() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let memos = dir.appendingPathComponent("unsent-memos.json")
        let journal = dir.appendingPathComponent("journal/P.md")
        var queue = MemoQueue()
        let kept = queue.add("메모", at: at(7, 10, 0))
        #expect(kept)
        try queue.save(to: memos)
        try queue.save(to: memos)
        try Journal.append("- 첫 줄", to: journal, project: "P")
        try Journal.append("- 둘째 줄", to: journal, project: "P")
        for url in [memos, journal] {
            let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
            #expect(mode?.intValue == 0o600)
        }
    }
}

@Suite struct NotionTests {
    private let id = "0123456789abcdef0123456789abcdef"

    @Test func pageIdFromAnIdOrAnAddress() {
        #expect(Notion.pageID(from: id) == id)
        #expect(Notion.pageID(from: "01234567-89AB-cdef-0123-456789abcdef") == id)
        #expect(Notion.pageID(from: "https://www.notion.so/workspace/Quick-memo-0123456789abcdef0123456789abcdef?pvs=4") == id)
        #expect(Notion.pageID(from: "https://www.notion.so/0123456789abcdef0123456789abcdef#block") == id)
        #expect(Notion.pageID(from: "https://app.notion.com/p/0123456789abcdef0123456789abcdef?source=copy_link") == id)
        // A page opened as a peek: the address is the parent's, the page itself is in `p=`.
        #expect(Notion.pageID(from: "https://www.notion.so/w/Parent-ffffffffffffffffffffffffffffffff?p=0123456789abcdef0123456789abcdef&pm=s") == id)
        #expect(Notion.pageID(from: "https://www.notion.so/w/Parent-0123456789abcdef0123456789abcdef?p=nope&pm=s") == id)
        for bad in [nil, "", "  ", "https://www.notion.so/workspace/Quick-memo", "0123456789abcdef0123456789abcde", "zz23456789abcdef0123456789abcdef"] {
            #expect(Notion.pageID(from: bad) == nil)
        }
    }
    @Test func requestAddsOneUncheckedToDoLine() throws {
        let request = try #require(Notion.request(pageID: id, token: " secret_abc\n", text: " 우유 \"사기\"\n"))
        #expect(request.url?.absoluteString == "https://api.notion.com/v1/blocks/\(id)/children")
        #expect(request.httpMethod == "PATCH")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret_abc")
        #expect(request.value(forHTTPHeaderField: "Notion-Version") == "2022-06-28")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let data = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let children = try #require(body["children"] as? [[String: Any]])
        #expect(children.count == 1)
        #expect(children[0]["type"] as? String == "to_do")
        let todo = try #require(children[0]["to_do"] as? [String: Any])
        #expect(todo["checked"] as? Bool == false)
        let rich = try #require(todo["rich_text"] as? [[String: Any]])
        #expect((rich[0]["text"] as? [String: Any])?["content"] as? String == "우유 \"사기\"")
    }
    @Test func aLineOfManyLongCharactersIsCutToWhatNotionTakes() throws {
        let family = "👨‍👩‍👧‍👦" // 11 UTF-16 units in one character
        let request = try #require(Notion.request(pageID: id, token: "secret_abc", text: String(repeating: family, count: 400)))
        let data = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let todo = try #require((body["children"] as? [[String: Any]])?.first?["to_do"] as? [String: Any])
        let content = try #require(((todo["rich_text"] as? [[String: Any]])?.first?["text"] as? [String: Any])?["content"] as? String)
        #expect(content.utf16.count <= 2000)
        #expect(content == String(repeating: family, count: 181))
    }
    @Test func requestRefusesWhatCannotBeSent() {
        #expect(Notion.request(pageID: "../../v1/users", token: "secret", text: "x") == nil)
        #expect(Notion.request(pageID: id, token: "  ", text: "x") == nil)
        #expect(Notion.request(pageID: id, token: "sec\r\nX-Evil: 1", text: "x") == nil)
        #expect(Notion.request(pageID: id, token: "비밀", text: "x") == nil)
    }
    @Test func outcomesAndRetryDelays() {
        #expect(Notion.outcome(status: 200) == .sent)
        #expect(Notion.outcome(status: 401) == .refused(401))
        #expect(Notion.outcome(status: 404) == .refused(404))
        #expect(Notion.outcome(status: 429) == .later)
        #expect(Notion.outcome(status: 503) == .later)
        #expect(Notion.outcome(status: nil) == .later)
        #expect([1, 2, 3, 4, 5, 50].map { Notion.retryDelay(attempt: $0) } == [60, 120, 240, 480, 900, 900])
        #expect(Notion.retryDelay(attempt: 1, retryAfter: 30) == 60)
        #expect(Notion.retryDelay(attempt: 1, retryAfter: 200) == 200)
        #expect(Notion.retryDelay(attempt: 1, retryAfter: 999_999) == 3600)
        #expect(Notion.retryDelay(attempt: 2, retryAfter: -5) == 120)
    }
    @Test func aServerErrorThatSavedTheLineIsNotSentAgain() {
        let saved = Data(#"{"object":"error","status":503,"additional_data":{"committed_child_ids":["abc"]}}"#.utf8)
        #expect(Notion.outcome(status: 503, body: saved) == .sent)
        #expect(Notion.outcome(status: 503, body: Data(#"{"additional_data":{"committed_child_ids":[]}}"#.utf8)) == .later)
        #expect(Notion.outcome(status: 503, body: Data("<html>".utf8)) == .later)
        #expect(Notion.outcome(status: 500, body: saved) == .later)
    }
}

@Suite struct HotKeyTests {
    @Test func theDefaultIsControlOptionL() {
        #expect(HotKeySpec.from(setting: nil) == HotKeySpec(keyCode: 37, modifiers: 0x1800))
        #expect(HotKeySpec.parse("ctrl+alt+l") == HotKeySpec(keyCode: 37, modifiers: 0x1800))
    }
    @Test func otherWaysToWriteIt() {
        #expect(HotKeySpec.parse(" Option + Control + L ") == HotKeySpec(keyCode: 37, modifiers: 0x1800))
        #expect(HotKeySpec.parse("cmd+shift+space") == HotKeySpec(keyCode: 49, modifiers: 0x300))
        #expect(HotKeySpec.parse("opt+1") == HotKeySpec(keyCode: 18, modifiers: 0x800))
    }
    @Test func whatIsNotAShortcutFallsBackToTheDefault() {
        for bad in ["", "l", "shift+l", "ctrl+alt", "ctrl+alt+l+k", "ctrl+alt+f13", "ctrl++l"] {
            #expect(HotKeySpec.parse(bad) == nil)
            #expect(HotKeySpec.from(setting: bad) == HotKeySpec(keyCode: 37, modifiers: 0x1800))
        }
    }
}
