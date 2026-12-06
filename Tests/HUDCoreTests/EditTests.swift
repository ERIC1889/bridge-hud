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
    FileManager.default.temporaryDirectory.appendingPathComponent("bridgehud-edit-\(UUID().uuidString)", isDirectory: true)
}
private let blockA = "0123456789abcdef0123456789abcdef"
private let blockB = "fedcba9876543210fedcba9876543210"

@Suite struct JournalEditTests {
    private let text = "# P 기록\n\n- 2026-12-07 12:02 [문제] 끊기면 복구가 안 됨\n손으로 적은 줄\n- 2026-12-07 12:30 [결정] 스트리밍으로\n- 2026-12-07 12:30 [결정] 스트리밍으로\n- 2026-12-07 13:00 [해결] 재시도 추가\n"
    private var problem: Record { Record(kind: .problem, text: "끊기면 복구가 안 됨", at: at(7, 12, 2)) }
    private var decision: Record { Record(kind: .decision, text: "스트리밍으로", at: at(7, 12, 30)) }

    @Test func aRecordHasANameMadeOfItsTimeKindAndText() {
        #expect(problem.key == Record(kind: .problem, text: "끊기면 복구가 안 됨", at: at(7, 12, 2)).key)
        #expect(problem.key != Record(kind: .fix, text: "끊기면 복구가 안 됨", at: at(7, 12, 2)).key)
        #expect(problem.key != Record(kind: .problem, text: "끊기면 복구가 안 됨.", at: at(7, 12, 2)).key)
        #expect(problem.key != Record(kind: .problem, text: "끊기면 복구가 안 됨", at: at(7, 12, 3)).key)
        #expect(problem.key.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
    }
    @Test func aLineIsRewrittenInPlaceAndKeepsItsTime() {
        let out = Journal.changing(problem, to: (.fix, " 다시 연결하게 고침\n"), in: text, calendar: seoul)
        #expect(out == text.replacingOccurrences(of: "- 2026-12-07 12:02 [문제] 끊기면 복구가 안 됨", with: "- 2026-12-07 12:02 [해결] 다시 연결하게 고침"))
    }
    @Test func aLineIsTakenOutAndTheRestStays() {
        let out = Journal.changing(problem, to: nil, in: text, calendar: seoul)
        #expect(out == "# P 기록\n\n손으로 적은 줄\n- 2026-12-07 12:30 [결정] 스트리밍으로\n- 2026-12-07 12:30 [결정] 스트리밍으로\n- 2026-12-07 13:00 [해결] 재시도 추가\n")
    }
    @Test func ofTwoLinesAlikeTheLowerOneIsMeant() {
        let out = Journal.changing(decision, to: (.decision, "폴링으로"), in: text, calendar: seoul)
        #expect(out == "# P 기록\n\n- 2026-12-07 12:02 [문제] 끊기면 복구가 안 됨\n손으로 적은 줄\n- 2026-12-07 12:30 [결정] 스트리밍으로\n- 2026-12-07 12:30 [결정] 폴링으로\n- 2026-12-07 13:00 [해결] 재시도 추가\n")
    }
    @Test func whatIsNotThereOrCannotBeWrittenChangesNothing() {
        #expect(Journal.changing(Record(kind: .problem, text: "없는 줄", at: at(7, 12, 2)), to: nil, in: text, calendar: seoul) == nil)
        #expect(Journal.changing(problem, to: (.fix, "   "), in: text, calendar: seoul) == nil)
        #expect(Journal.changing(problem, to: (.memo, "메모로"), in: text, calendar: seoul) == nil)
    }
    @Test func lineEndingsAndALastLineWithoutOneAreKept() {
        let dos = "# P 기록\r\n\r\n- 2026-12-07 12:02 [문제] 끊기면 복구가 안 됨\r\n- 2026-12-07 13:00 [해결] 재시도 추가"
        #expect(Journal.changing(problem, to: (.problem, "고친 글"), in: dos, calendar: seoul)
                == "# P 기록\r\n\r\n- 2026-12-07 12:02 [문제] 고친 글\r\n- 2026-12-07 13:00 [해결] 재시도 추가")
        let last = Record(kind: .fix, text: "재시도 추가", at: at(7, 13, 0))
        #expect(Journal.changing(last, to: nil, in: dos, calendar: seoul) == "# P 기록\r\n\r\n- 2026-12-07 12:02 [문제] 끊기면 복구가 안 됨\r\n")
        #expect(Journal.changing(last, to: (.fix, "끝 줄"), in: dos, calendar: seoul)?.hasSuffix("- 2026-12-07 13:00 [해결] 끝 줄") == true)
    }
    @Test func theFileIsRewrittenAndStaysTheUsersOnly() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("journal/P.md")
        try Journal.append(Journal.line(kind: .problem, text: "끊기면 복구가 안 됨", at: at(7, 12, 2), calendar: seoul), to: file, project: "P")
        try Journal.append(Journal.line(kind: .fix, text: "재시도 추가", at: at(7, 13, 0), calendar: seoul), to: file, project: "P")
        #expect(try Journal.change(problem, to: (.decision, "고친 글"), in: file, calendar: seoul))
        #expect(Journal.read(file, calendar: seoul) == [Record(kind: .decision, text: "고친 글", at: at(7, 12, 2)), Record(kind: .fix, text: "재시도 추가", at: at(7, 13, 0))])
        #expect(try !Journal.change(problem, to: nil, in: file, calendar: seoul)) // it is no longer there as it was
        #expect(try Journal.change(Record(kind: .fix, text: "재시도 추가", at: at(7, 13, 0)), to: nil, in: file, calendar: seoul))
        #expect(Journal.read(file, calendar: seoul).map(\.text) == ["고친 글"])
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o600)
        #expect(try !Journal.change(problem, to: nil, in: dir.appendingPathComponent("journal/none.md"), calendar: seoul))
    }
    @Test func aLineThatWouldNotComeBackWholeFromTheWindowCannotBePressed() {
        // written by hand: longer than the window takes, or with a tab in it
        let long = Record(kind: .problem, text: String(repeating: "가", count: EntryText.maxLength + 1), at: at(7, 12, 2))
        let tabbed = Record(kind: .fix, text: "탭\t있는 줄", at: at(7, 12, 3))
        let value = LogView.payload(project: "P", records: [problem, long, tabbed], hotkey: "", now: at(7, 14, 0), calendar: seoul)
        let items = value["items"] as? [[String: Any]]
        #expect(items?.map { $0["id"] as? String } == [nil, nil, problem.key])
        #expect(items?.count == 3)
    }
    @Test func aLineShapedByHandKeepsItsShape() {
        let shaped = "# P 기록\n\n  - 2026-12-7 12:02 [문제] 끊기면 복구가 안 됨\n"
        // nothing changed: not a letter of the file changes
        #expect(Journal.changing(problem, to: (.problem, " 끊기면 복구가 안 됨 "), in: shaped, calendar: seoul) == shaped)
        // rewritten: the indent stays
        #expect(Journal.changing(problem, to: (.fix, "고친 글"), in: shaped, calendar: seoul) == "# P 기록\n\n  - 2026-12-07 12:02 [해결] 고친 글\n")
    }
    @Test func aFileThatIsNotTextIsLeftAsItIs() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("P.md")
        let bytes = Data([0x2D, 0x20, 0xFF, 0x0A]) + Data("- 2026-12-07 12:02 [문제] 끊기면 복구가 안 됨\n".utf8)
        try bytes.write(to: file)
        #expect(try !Journal.change(problem, to: nil, in: file, calendar: seoul))
        #expect(try Data(contentsOf: file) == bytes)
    }
    @Test func theLogsRowsCarryTheRecordsName() {
        let records = [problem, decision]
        let value = LogView.payload(project: "P", records: records, hotkey: "", now: at(7, 14, 0), calendar: seoul)
        let items = value["items"] as? [[String: Any]]
        #expect(items?.map { $0["id"] as? String } == [decision.key, problem.key])
    }
}

@Suite struct MemoEditTests {
    private typealias Item = MemoQueue.Item
    private typealias Change = MemoQueue.Change
    private var sent: Item { Item(text: "우유 사기", at: at(7, 9, 0), block: blockA) }
    private var legacy: Item { Item(text: "예전 메모", at: at(6, 9, 0)) }
    private var unsent: Item { Item(text: "PR 리뷰", at: at(7, 10, 0)) }
    private var state: MemoEdit.State {
        MemoEdit.State(recent: [legacy, sent, unsent], queue: MemoQueue(items: [unsent]))
    }

    @Test func anUnsentMemoIsSentAsRewritten() throws {
        let next = try #require(MemoEdit.rewrite(state, key: MemoEdit.key(unsent), text: " PR 리뷰 답하기\n"))
        #expect(next.recent.map(\.text) == ["예전 메모", "우유 사기", "PR 리뷰 답하기"])
        #expect(next.queue.items == [Item(text: "PR 리뷰 답하기", at: at(7, 10, 0))])
        #expect(next.queue.changes.isEmpty)
    }
    @Test func aSentMemoIsRewrittenHereAndNotionIsToldOnce() throws {
        var next = try #require(MemoEdit.rewrite(state, key: MemoEdit.key(sent), text: "우유 두 개"))
        #expect(next.recent[1] == Item(text: "우유 두 개", at: at(7, 9, 0), block: blockA))
        #expect(next.queue.changes == [Change(block: blockA, text: "우유 두 개")])
        // rewritten again before Notion heard: only the last wording goes
        next = try #require(MemoEdit.rewrite(next, key: MemoEdit.key(next.recent[1]), text: "우유 세 개"))
        #expect(next.queue.changes == [Change(block: blockA, text: "우유 세 개")])
        #expect(next.queue.items == [unsent])
    }
    @Test func aMemoFromBeforeLinesWereRememberedChangesHereOnly() throws {
        let next = try #require(MemoEdit.rewrite(state, key: MemoEdit.key(legacy), text: "고친 예전 메모"))
        #expect(next.recent[0].text == "고친 예전 메모")
        #expect(next.queue == state.queue)
        let gone = try #require(MemoEdit.remove(state, key: MemoEdit.key(legacy)))
        #expect(gone.recent == [sent, unsent] && gone.queue == state.queue)
    }
    @Test func removingAnUnsentMemoMeansItIsNeverSent() throws {
        let next = try #require(MemoEdit.remove(state, key: MemoEdit.key(unsent)))
        #expect(next.recent == [legacy, sent])
        #expect(next.queue.items.isEmpty && next.queue.changes.isEmpty)
    }
    @Test func removingASentMemoTakesItsLineOutOfNotion() throws {
        let rewritten = try #require(MemoEdit.rewrite(state, key: MemoEdit.key(sent), text: "우유 두 개"))
        let next = try #require(MemoEdit.remove(rewritten, key: MemoEdit.key(rewritten.recent[1])))
        #expect(next.recent == [legacy, unsent])
        #expect(next.queue.changes == [Change(block: blockA, text: nil)]) // the rewrite that had not gone is dropped
    }
    @Test func whatCannotBeDoneChangesNothing() {
        #expect(MemoEdit.rewrite(state, key: "nope", text: "x") == nil)
        #expect(MemoEdit.remove(state, key: "nope") == nil)
        #expect(MemoEdit.rewrite(state, key: MemoEdit.key(sent), text: "  \n") == nil)
        // the same words: nothing to tell Notion
        #expect(MemoEdit.rewrite(state, key: MemoEdit.key(sent), text: "우유 사기") == state)
        var full = state
        full.queue.changes = Array(repeating: Change(block: blockB, text: "x"), count: MemoQueue.maxItems)
        #expect(MemoEdit.rewrite(full, key: MemoEdit.key(sent), text: "우유 두 개") == nil)
        #expect(MemoEdit.remove(full, key: MemoEdit.key(sent)) == nil)
    }
    @Test func whenNotionTookAMemoItsLineIsRemembered() {
        let next = MemoEdit.delivered(state, sent: unsent, block: blockB)
        #expect(next.queue.items.isEmpty && next.queue.changes.isEmpty)
        #expect(next.recent[2] == Item(text: "PR 리뷰", at: at(7, 10, 0), block: blockB))
        // Notion did not say which line: the memo is out of the queue all the same
        let unnamed = MemoEdit.delivered(state, sent: unsent, block: nil)
        #expect(unnamed.queue.items.isEmpty && unnamed.recent[2].block == nil)
    }
    @Test func aMemoRewrittenOrRemovedWhileOnItsWayIsPutRightAfterwards() throws {
        let rewritten = try #require(MemoEdit.rewrite(state, key: MemoEdit.key(unsent), text: "PR 리뷰 답하기"))
        let after = MemoEdit.delivered(rewritten, sent: unsent, block: blockB) // Notion got the old words
        #expect(after.queue.items.isEmpty)
        #expect(after.queue.changes == [Change(block: blockB, text: "PR 리뷰 답하기")])
        #expect(after.recent[2] == Item(text: "PR 리뷰 답하기", at: at(7, 10, 0), block: blockB))
        let removed = try #require(MemoEdit.remove(state, key: MemoEdit.key(unsent)))
        let gone = MemoEdit.delivered(removed, sent: unsent, block: blockB)
        #expect(gone.recent == [legacy, sent])
        #expect(gone.queue.items.isEmpty && gone.queue.changes == [Change(block: blockB, text: nil)])
    }
    @Test func whatNotionDidNotNameOrTheListNoLongerHoldsGetsNoChange() {
        // rewritten on its way, and Notion's answer names no line: nothing to address a change to
        let rewritten = MemoEdit.rewrite(state, key: MemoEdit.key(unsent), text: "PR 리뷰 답하기")!
        let unnamed = MemoEdit.delivered(rewritten, sent: unsent, block: nil)
        #expect(unnamed.queue.items.isEmpty && unnamed.queue.changes.isEmpty)
        #expect(unnamed.recent[2] == Item(text: "PR 리뷰 답하기", at: at(7, 10, 0)))
        // still waiting to be sent, but fallen out of the list: sent as it is, never taken as removed
        let fallen = MemoEdit.State(recent: [legacy], queue: MemoQueue(items: [unsent]))
        let next = MemoEdit.delivered(fallen, sent: unsent, block: blockB)
        #expect(next.queue.items.isEmpty && next.queue.changes.isEmpty && next.recent == [legacy])
    }
    @Test func memosGoFirstAndAChangeDoesNotWaitForAPage() {
        let change = Change(block: blockA, text: "우유 두 개")
        #expect(MemoEdit.step(MemoQueue(items: [unsent], changes: [change]), hasPage: true) == .send(unsent))
        #expect(MemoEdit.step(MemoQueue(items: [], changes: [change]), hasPage: true) == .change(change))
        // no page to send memos to: a change needs none, only the line's name
        #expect(MemoEdit.step(MemoQueue(items: [unsent], changes: [change]), hasPage: false) == .change(change))
        #expect(MemoEdit.step(MemoQueue(items: [unsent]), hasPage: false) == .needsPage)
        #expect(MemoEdit.step(MemoQueue(), hasPage: false) == .nothing)
    }
    @Test func aRemovalIsWrittenOutAndNeverReadIntoAnEntry() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("unsent-memos.json")
        try MemoQueue(changes: [Change(block: blockA, text: nil)]).save(to: file)
        #expect(String(decoding: try Data(contentsOf: file), as: UTF8.self).contains("\"remove\""))
        #expect(MemoQueue.load(from: file).queue.changes == [Change(block: blockA, text: nil)])
        // an entry that lost its words, or whose words are not text, is not a removal
        let odd = #"{"items":[],"changes":[{"block":"\#(blockA)"},{"block":"\#(blockA)","text":7},{"block":"\#(blockA)","remove":"yes"},"#
            + #"{"block":"\#(blockB)","remove":true},{"block":"\#(blockA)","text":"글","remove":true}]}"#
        try Data(odd.utf8).write(to: file)
        #expect(MemoQueue.load(from: file).queue.changes == [Change(block: blockB, text: nil), Change(block: blockA, text: "글")])
    }
    @Test func theRowsSayWhichMemoAndWhetherNotionHasItAll() {
        var s = state
        s.queue.changes = [Change(block: blockA, text: "우유 두 개")]
        let rows = RecentMemos.rows(s.recent, queue: s.queue, now: at(7, 11, 0), calendar: seoul)
        #expect(rows.map { $0["text"] as? String } == ["PR 리뷰", "우유 사기", "예전 메모"])
        #expect(rows.map { $0["id"] as? String } == [MemoEdit.key(unsent), MemoEdit.key(sent), MemoEdit.key(legacy)])
        #expect(rows.map { $0["waiting"] as? Bool } == [true, true, false])
        #expect(MemoQueue(items: [unsent], changes: [Change(block: blockA, text: nil)]).waitingCount == 2)
    }
    @Test func theQueueFileKeepsLinesAndChanges() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("unsent-memos.json")
        let queue = MemoQueue(items: [unsent, sent], changes: [Change(block: blockA, text: "우유 두 개"), Change(block: blockB, text: nil)])
        try queue.save(to: file)
        let loaded = MemoQueue.load(from: file)
        #expect(loaded.readable && loaded.queue == queue)
        // a file from before, and one with a change that cannot be used
        try Data(#"{"items":[{"text":"첫째","at":"2026-12-07T01:00:00Z","block":"../../users"}],"changes":[{"block":"x","text":"y"},{"block":"0123456789ABCDEF-0123456789abcdef","text":" 고친 글 "}]}"#.utf8).write(to: file)
        let odd = MemoQueue.load(from: file)
        #expect(odd.queue.items.map(\.block) == [nil])
        #expect(odd.queue.changes == [Change(block: blockA, text: "고친 글")])
        try Data(#"{"items":[]}"#.utf8).write(to: file)
        #expect(MemoQueue.load(from: file).queue.changes.isEmpty && MemoQueue.load(from: file).readable)
    }
}

@Suite struct NotionChangeTests {
    @Test func aLinesNameIsReadFromNotionsAnswer() {
        let ok = Data(#"{"object":"list","results":[{"object":"block","id":"01234567-89ab-cdef-0123-456789abcdef","type":"to_do"}]}"#.utf8)
        #expect(Notion.blockID(status: 200, body: ok) == blockA)
        let saved = Data(#"{"additional_data":{"committed_child_ids":["FEDCBA98-7654-3210-FEDC-BA9876543210"]}}"#.utf8)
        #expect(Notion.blockID(status: 503, body: saved) == blockB)
        #expect(Notion.blockID(status: 200, body: Data(#"{"results":[]}"#.utf8)) == nil)
        #expect(Notion.blockID(status: 200, body: Data(#"{"results":[{"id":"../v1/users"}]}"#.utf8)) == nil)
        #expect(Notion.blockID(status: 200, body: nil) == nil)
        #expect(Notion.blockID(status: 404, body: ok) == nil)
        // only the one line that was added is taken for the memo's: anything else, and the memo changes here only
        let two = Data(#"{"results":[{"id":"01234567-89ab-cdef-0123-456789abcdef","type":"to_do"},{"id":"fedcba98-7654-3210-fedc-ba9876543210","type":"to_do"}]}"#.utf8)
        #expect(Notion.blockID(status: 200, body: two) == nil)
        let other = Data(#"{"results":[{"id":"01234567-89ab-cdef-0123-456789abcdef","type":"paragraph"}]}"#.utf8)
        #expect(Notion.blockID(status: 200, body: other) == nil)
        let savedTwo = Data(#"{"additional_data":{"committed_child_ids":["01234567-89ab-cdef-0123-456789abcdef","fedcba98-7654-3210-fedc-ba9876543210"]}}"#.utf8)
        #expect(Notion.blockID(status: 503, body: savedTwo) == nil)
    }
    @Test func rewritingChangesTheWordsOfThatLineOnly() throws {
        let request = try #require(Notion.updateRequest(block: blockA, token: " secret_abc\n", text: " 우유 \"두 개\"\n"))
        #expect(request.url?.absoluteString == "https://api.notion.com/v1/blocks/\(blockA)")
        #expect(request.httpMethod == "PATCH")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret_abc")
        #expect(request.value(forHTTPHeaderField: "Notion-Version") == Notion.version)
        let body = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
        let todo = body?["to_do"] as? [String: Any]
        #expect(body?.count == 1 && todo?.count == 1) // not `checked`: a line ticked off in Notion stays ticked
        let rich = todo?["rich_text"] as? [[String: Any]]
        #expect((rich?.first?["text"] as? [String: Any])?["content"] as? String == "우유 \"두 개\"")
        #expect(Notion.updateRequest(block: "../../v1/users", token: "secret", text: "x") == nil)
        #expect(Notion.updateRequest(block: blockA, token: "  ", text: "x") == nil)
        #expect(Notion.updateRequest(block: blockA, token: "secret", text: "  ") == nil)
    }
    @Test func removingSendsTheLineToNotionsTrash() throws {
        let request = try #require(Notion.deleteRequest(block: blockA, token: "secret_abc"))
        #expect(request.url?.absoluteString == "https://api.notion.com/v1/blocks/\(blockA)")
        #expect(request.httpMethod == "DELETE")
        #expect(request.httpBody == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret_abc")
        #expect(Notion.deleteRequest(block: "0123", token: "secret") == nil)
        #expect(Notion.deleteRequest(block: blockA, token: "sec\r\nX: 1") == nil)
    }
    @Test func howAChangeEnded() {
        #expect(Notion.changeOutcome(status: 200) == .done)
        #expect(Notion.changeOutcome(status: 404) == .gone(404)) // the line is no longer in Notion
        #expect(Notion.changeOutcome(status: 400) == .gone(400)) // it is no longer a to-do line
        #expect(Notion.changeOutcome(status: 401) == .refused(401))
        #expect(Notion.changeOutcome(status: 403) == .refused(403)) // the integration may not change content
        #expect(Notion.changeOutcome(status: 409) == .later)
        #expect(Notion.changeOutcome(status: 429) == .later)
        #expect(Notion.changeOutcome(status: 503) == .later)
        #expect(Notion.changeOutcome(status: nil) == .later)
    }
}

@Suite struct EditKeysTests {
    @Test func theRemoveKeyOnlyAsksAndEnterAnswers() {
        var step = EditKeys.press(.removeLine, armed: false)
        #expect(step.armed && step.action == .none)
        // held down, the key repeats: it still removes nothing
        for _ in 0..<20 { step = EditKeys.press(.removeLine, armed: step.armed) }
        #expect(step.armed && step.action == .none)
        step = EditKeys.press(.enter, armed: true)
        #expect(!step.armed && step.action == .remove)
    }
    @Test func enterRewritesUnlessAskedToRemoveAndTypingOnTakesTheQuestionBack() {
        #expect(EditKeys.press(.enter, armed: false).action == .rewrite)
        for key in [EditKeys.Key.typed, .tab] {
            let step = EditKeys.press(key, armed: true)
            #expect(!step.armed && step.action == .none)
            #expect(EditKeys.press(.enter, armed: step.armed).action == .rewrite)
        }
    }
}
