import Foundation
import Testing
@testable import HUDCore

private let seoul: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Seoul")!
    return c
}()

private func at(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int, year: Int = 2026) -> Date {
    var c = DateComponents()
    c.year = year
    c.month = month
    c.day = day
    c.hour = hour
    c.minute = minute
    return seoul.date(from: c)!
}

private func scratch() -> URL {
    URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("bridge-hud-tests-\(UUID().uuidString)", isDirectory: true)
}

@Suite struct RecordsTests {
    @Test func aJournalIsReadBackLineByLine() {
        let text = """
        # Example / 백엔드 기록

        - 2026-12-06 22:40 [문제] 첫 응답까지 4초 넘게 걸림
        - 2026-12-06 23:05 [결정] 응답을 스트리밍으로 바꾸기로
        손으로 적은 메모
        - 2026-12-07 11:20 [해결]   첫 글자까지 0.8초로 줄어듦
        - 2026-12-07 12:02 [메모] 메모는 기록이 아님
        - 2026-02-31 10:00 [문제] 없는 날짜
        - 2026-12-07 25:00 [문제] 없는 시각
        - 2026-12-07 12:03 [문제]
        - 2026-12-07 12:04 [문제] 대괄호 [결정] 이 들어간 글
        """
        let records = Journal.records(in: text, calendar: seoul)
        #expect(records == [
            Record(kind: .problem, text: "첫 응답까지 4초 넘게 걸림", at: at(12, 6, 22, 40)),
            Record(kind: .decision, text: "응답을 스트리밍으로 바꾸기로", at: at(12, 6, 23, 5)),
            Record(kind: .fix, text: "첫 글자까지 0.8초로 줄어듦", at: at(12, 7, 11, 20)),
            Record(kind: .problem, text: "대괄호 [결정] 이 들어간 글", at: at(12, 7, 12, 4)),
        ])
    }

    @Test func whatTheInputWindowWritesIsWhatIsRead() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("journal/P.md")
        #expect(Journal.read(file, calendar: seoul).isEmpty)
        try Journal.append(Journal.line(kind: .problem, text: "하나", at: at(12, 7, 9, 0), calendar: seoul), to: file, project: "P")
        try Journal.append(Journal.line(kind: .fix, text: "둘", at: at(12, 7, 9, 30), calendar: seoul), to: file, project: "P")
        #expect(Journal.read(file, calendar: seoul) == [Record(kind: .problem, text: "하나", at: at(12, 7, 9, 0)),
                                                         Record(kind: .fix, text: "둘", at: at(12, 7, 9, 30))])
        try Data(count: Journal.maxBytes + 1).write(to: file)
        #expect(Journal.read(file, calendar: seoul).isEmpty)
    }

    @Test func timesAreWrittenByHowLongAgo() {
        let now = at(12, 7, 12, 10)
        #expect(RecordTime.label(at(12, 7, 0, 5), now: now, calendar: seoul) == "00:05")
        #expect(RecordTime.label(at(12, 7, 0, 5), now: now, calendar: seoul, todayPrefix: "오늘 ") == "오늘 00:05")
        #expect(RecordTime.label(at(12, 6, 23, 5), now: now, calendar: seoul) == "어제 23:05")
        #expect(RecordTime.label(at(12, 5, 23, 5), now: now, calendar: seoul) == "12월 5일")
        #expect(RecordTime.label(at(12, 31, 23, 5, year: 2025), now: now, calendar: seoul) == "2025년 12월 31일")
        #expect(RecordTime.label(at(12, 8, 1, 0), now: now, calendar: seoul) == "12월 8일")
    }

    @Test func theLogShowsTheFourNewestRecords() throws {
        let now = at(12, 7, 12, 10)
        let records = [
            Record(kind: .problem, text: "가장 오래된 것", at: at(12, 5, 10, 0)),
            Record(kind: .problem, text: "첫 응답까지 4초 넘게 걸림", at: at(12, 6, 22, 40)),
            Record(kind: .decision, text: "응답을 스트리밍으로 바꾸기로", at: at(12, 6, 23, 5)),
            Record(kind: .fix, text: "같은 분의 앞줄", at: at(12, 7, 12, 2)),
            Record(kind: .problem, text: "같은 분의 뒷줄", at: at(12, 7, 12, 2)),
        ]
        let payload = LogView.payload(project: "Example / 백엔드", records: records, hotkey: "⌃⌥L", now: now, calendar: seoul)
        #expect(payload["project"] as? String == "Example / 백엔드")
        #expect(payload["count"] as? String == "기록 5건")
        #expect(payload["empty"] as? String == "")
        #expect(payload["canWrite"] as? Bool == true)
        #expect(payload["canOpen"] as? Bool == true)
        #expect(payload["hotkey"] as? String == "⌃⌥L")
        let items = try #require(payload["items"] as? [[String: Any]])
        #expect(items.map { $0["text"] as? String } == ["같은 분의 뒷줄", "같은 분의 앞줄", "응답을 스트리밍으로 바꾸기로", "첫 응답까지 4초 넘게 걸림"])
        #expect(items.map { $0["kind"] as? String } == ["problem", "fix", "decision", "problem"])
        #expect(items.map { $0["label"] as? String } == ["문제", "해결", "결정", "문제"])
        #expect(items.map { $0["when"] as? String } == ["12:02", "12:02", "어제 23:05", "어제 22:40"])
        #expect(items.map { $0["old"] as? Bool } == [false, false, true, true])
        #expect(JSONSerialization.isValidJSONObject(payload))
    }

    @Test func anEmptyLogSaysSoAndNoProjectCannotWrite() {
        let now = at(12, 7, 12, 10)
        let empty = LogView.payload(project: "P", records: [], hotkey: "⌃⌥L", now: now, calendar: seoul)
        #expect(empty["empty"] as? String == "아직 기록이 없습니다")
        #expect(empty["count"] as? String == "기록 0건")
        #expect(empty["canWrite"] as? Bool == true)
        #expect(empty["canOpen"] as? Bool == false)
        let none = LogView.payload(project: nil, records: [], hotkey: "", now: now, calendar: seoul)
        #expect(none["project"] as? String == "")
        #expect(none["canWrite"] as? Bool == false)
    }

    @Test func theShortcutIsWrittenWithItsSymbols() {
        #expect(HotKeySpec.from(setting: nil).label == "⌃⌥L")
        #expect(HotKeySpec.parse("cmd+shift+space")?.label == "⇧⌘Space")
        #expect(HotKeySpec.parse("ctrl+alt+cmd+shift+9")?.label == "⌃⌥⇧⌘9")
    }
}

@Suite struct DebriefTests {
    private let records = [
        Record(kind: .decision, text: "응답을 스트리밍으로 바꾸기로", at: at(12, 6, 23, 5)),
        Record(kind: .problem, text: "첫 응답까지 4초 넘게 걸림", at: at(12, 6, 22, 40)),
        Record(kind: .fix, text: "첫 글자까지 0.8초로 줄어듦", at: at(12, 7, 11, 20)),
    ]

    @Test func whereADebriefIsSaved() {
        #expect(Debrief.dir(home: "/Users/u", project: "Example / 백엔드").path == "/Users/u/.config/bridge-hud/debrief/Example - 백엔드")
        #expect(Debrief.fileName(kind: .portfolio, at: at(12, 7, 14, 32), calendar: seoul) == "2026-12-07 14.32 포트폴리오용.md")
        #expect(Debrief.fileName(kind: .retro, at: at(1, 2, 3, 4), calendar: seoul) == "2026-01-02 03.04 회고용.md")
        let dir = URL(fileURLWithPath: "/d")
        let taken: Set<String> = ["/d/a.md", "/d/a 2.md"]
        #expect(Debrief.freeURL(dir: dir, name: "b.md") { taken.contains($0.path) }.path == "/d/b.md")
        #expect(Debrief.freeURL(dir: dir, name: "a.md") { taken.contains($0.path) }.path == "/d/a 3.md")
    }

    @Test func theHeaderCarriesWhatItWasMadeFrom() {
        let saved = Debrief.header(kind: .portfolio, records: 14, commits: 31) + "첫 줄\n\n둘째 줄\n"
        let parsed = Debrief.parse(saved)
        #expect(parsed.records == 14 && parsed.commits == 31)
        #expect(parsed.body == "첫 줄\n\n둘째 줄")
        let plain = Debrief.parse("  손으로 쓴 글\n")
        #expect(plain.records == nil && plain.commits == nil && plain.body == "손으로 쓴 글")
    }

    @Test func theNewestSavedDebriefIsFound() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(Debrief.latest(in: dir, calendar: seoul) == nil)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func save(_ name: String, _ text: String) throws { try Data(text.utf8).write(to: dir.appendingPathComponent(name)) }
        try save("2026-12-06 09.00 회고용.md", Debrief.header(kind: .retro, records: 3, commits: 0) + "오래된 글")
        try save("2026-12-07 14.32 포트폴리오용.md", Debrief.header(kind: .portfolio, records: 14, commits: 31) + "새 글")
        try save("2026-12-07 14.32 포트폴리오용 2.md", "같은 분에 한 번 더")
        try save("notes.md", "다른 파일")
        try save("2026-13-40 99.99 회고용.md", "없는 날짜")
        let latest = try #require(Debrief.latest(in: dir, calendar: seoul))
        #expect(latest.url.lastPathComponent == "2026-12-07 14.32 포트폴리오용 2.md")
        #expect(latest.kind == .portfolio && latest.at == at(12, 7, 14, 32))
        #expect(latest.records == nil && latest.body == "같은 분에 한 번 더")
        // Two kinds written in the same minute: the one written later is the newer, whatever its name.
        try save("2026-12-08 10.00 회고용.md", "회고")
        try save("2026-12-08 10.00 포트폴리오용.md", "포트폴리오")
        func touch(_ name: String, _ offset: TimeInterval) throws {
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_800_000_000 + offset)],
                                                  ofItemAtPath: dir.appendingPathComponent(name).path)
        }
        try touch("2026-12-08 10.00 회고용.md", 0)
        try touch("2026-12-08 10.00 포트폴리오용.md", 40)
        #expect(Debrief.latest(in: dir, calendar: seoul)?.body == "포트폴리오")
        try touch("2026-12-08 10.00 회고용.md", 80)
        #expect(Debrief.latest(in: dir, calendar: seoul)?.body == "회고")
    }

    @Test func commitsCountFromTheDayOfTheFirstRecord() {
        #expect(Debrief.since(records, calendar: seoul) == at(12, 6, 0, 0))
        #expect(Debrief.since([], calendar: seoul) == nil)
        let args = Debrief.logArguments(since: at(12, 6, 0, 0))
        // The day is the day the commit landed here, and only commits that touched this folder count: a project
        // folder inside a larger repository does not send that repository's subjects.
        #expect(args == ["log", "-n", "300", "--no-show-signature", "--date=short", "--pretty=tformat:%cd%x09%s", "--since=2026-12-05T15:00:00Z", "--", "."])
        #expect(Debrief.logArguments(since: nil) == ["log", "-n", "300", "--no-show-signature", "--date=short", "--pretty=tformat:%cd%x09%s", "--", "."])
        let commits = Debrief.commits(from: "2026-12-07\tfix: 둘째\n2026-12-06\tfeat: 첫째\twith a tab\nnot a commit line\n\n2026-12-06\t\n")
        #expect(commits == [Commit(day: "2026-12-06", subject: "feat: 첫째 with a tab"), Commit(day: "2026-12-07", subject: "fix: 둘째")])
    }

    @Test func theRequestHoldsOnlyTheRecordsAndTheCommitSubjects() {
        let commits = [Commit(day: "2026-12-06", subject: "feat: streaming"), Commit(day: "2026-12-07", subject: "fix: first byte")]
        let portfolio = Debrief.prompt(kind: .portfolio, project: "Example / 백엔드", records: records, commits: commits, calendar: seoul)
        #expect(portfolio.contains("없는 사실이나 숫자를 만들지 않습니다"))
        #expect(portfolio.contains("근거가 모자란 부분은 글 끝에"))
        #expect(portfolio.contains("문제, 결정, 결과 순서로 이어지는 서술형 글"))
        #expect(portfolio.contains("프로젝트: Example / 백엔드"))
        // Oldest first, whatever the order in the file.
        #expect(portfolio.contains("[기록] 3건, 오래된 것부터\n2026-12-06 22:40 [문제] 첫 응답까지 4초 넘게 걸림\n2026-12-06 23:05 [결정] 응답을 스트리밍으로 바꾸기로\n2026-12-07 11:20 [해결] 첫 글자까지 0.8초로 줄어듦\n"))
        #expect(portfolio.hasSuffix("[커밋] 2개, 오래된 것부터\n2026-12-06 feat: streaming\n2026-12-07 fix: first byte\n"))
        let retro = Debrief.prompt(kind: .retro, project: "P", records: records, commits: [], calendar: seoul)
        #expect(retro.contains("\"잘된 것\", \"아쉬운 것\", \"다음에는 할 것\""))
        #expect(!retro.contains("서술형"))
        #expect(retro.hasSuffix("[커밋] 0개, 오래된 것부터\n"))
    }

    @Test func theAnswerIsCleanedBeforeItIsSaved() {
        #expect(Debrief.clean("\n  글입니다.\n\n") == "글입니다.")
        #expect(Debrief.clean("```markdown\n# 제목\n\n글\n```") == "# 제목\n\n글")
        #expect(Debrief.clean("앞\n```\ncode\n```") == "앞\n```\ncode\n```")
        #expect(Debrief.clean("  \n") == nil)
        #expect(Debrief.clean(String(repeating: "가", count: 100_000))?.utf8.count ?? 0 <= Debrief.maxAnswerBytes)
    }

    @Test func theToolIsFoundAndRunWithItsToolsSwitchedOff() {
        #expect(Debrief.toolPath(home: "/Users/u") { $0 == "/usr/local/bin/codex" } == "/usr/local/bin/codex")
        #expect(Debrief.toolPath(home: "/Users/u") { $0 == "/Users/u/.local/bin/codex" } == "/Users/u/.local/bin/codex")
        #expect(Debrief.toolPath(home: "/Users/u") { _ in false } == nil)
        let env = Debrief.environment(base: ["HOME": "/Users/u", "PATH": "/usr/bin"], tool: "/opt/x/bin/codex")
        #expect(env["PATH"] == "/opt/x/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin")
        #expect(env["HOME"] == "/Users/u")
        let args = Debrief.codexArguments(work: URL(fileURLWithPath: "/t/work"), answer: URL(fileURLWithPath: "/t/answer.md"))
        #expect(Array(args.prefix(9)) == ["exec", "--sandbox", "read-only", "--skip-git-repo-check", "--ephemeral", "--ignore-user-config",
                                          "--color", "never", "--json"])
        #expect(Array(args.suffix(5)) == ["-C", "/t/work", "-o", "/t/answer.md", "-"])
        // Every switch is a "-c key=value" pair: a name a later Codex no longer knows is passed over, not an error.
        let switches = Array(args.dropFirst(9).dropLast(5))
        let pairs = stride(from: 0, to: switches.count, by: 2).map { Array(switches[$0..<min($0 + 2, switches.count)]) }
        #expect(pairs.allSatisfy { $0.count == 2 && $0[0] == "-c" })
        let values = pairs.map { $0.last ?? "" }
        #expect(values == Debrief.codexOff.map { "features.\($0)=false" } + [#"web_search="disabled""#])
        for name in ["shell_tool", "unified_exec", "view_image", "apps", "plugins", "multi_agent"] { #expect(Debrief.codexOff.contains(name)) }
    }

    @Test func whatCodexDidBesidesWritingIsReadFromItsEvents() {
        let quiet = [
            #"{"type":"thread.started","thread_id":"t"}"#,
            #"{"type":"turn.started"}"#,
            #"{"type":"item.started","item":{"id":"item_0","type":"reasoning","text":"생각"}}"#,
            #"{"type":"item.completed","item":{"id":"item_0","type":"reasoning","text":"생각"}}"#,
            #"{"type":"item.completed","item":{"id":"item_1","type":"agent_message","text":"글"}}"#,
            #"{"type":"item.completed","item":{"id":"item_2","type":"todo_list","items":[]}}"#,
            #"{"type":"turn.completed","usage":{"input_tokens":1}}"#,
        ].joined(separator: "\n")
        #expect(Debrief.toolUse(events: quiet) == Debrief.ToolUse(items: 3, tools: 0))
        let busy = quiet + "\n" + [
            #"{"type":"item.started","item":{"id":"item_3","type":"command_execution","command":"ls"}}"#,
            #"{"type":"item.completed","item":{"id":"item_3","type":"command_execution","command":"ls","exit_code":0}}"#,
            #"{"type":"item.completed","item":{"id":"item_4","item_type":"web_search","query":"x"}}"#,
            #"{"type":"item.started","item":{"id":"item_5","type":"something_new"}}"#,
            "not json",
            #"{"type":"item.completed","item":"not an object"}"#,
            "",
        ].joined(separator: "\n")
        // A kind this build does not know counts as a tool: only writing and thinking are let through.
        #expect(Debrief.toolUse(events: busy) == Debrief.ToolUse(items: 6, tools: 3))
        #expect(Debrief.toolUse(events: "") == Debrief.ToolUse(items: 0, tools: 0))
        #expect(Debrief.ToolUse(items: 3, tools: 0).wroteOnly)
        #expect(!Debrief.ToolUse(items: 6, tools: 3).wroteOnly)
        #expect(!Debrief.ToolUse(items: 0, tools: 0).wroteOnly) // nothing listed: what Codex did cannot be told
    }

    @Test func aTableIsReadRowByRow() {
        let blocks = DebriefView.blocks("| 항목 | 값 |\n|---|:--:|\n| 첫 응답 | **0.8초** |\n\n끝")
        #expect(blocks == [["kind": "p", "text": "항목 / 값"], ["kind": "p", "text": "첫 응답 / 0.8초"], ["kind": "p", "text": "끝"]])
    }

    @Test func theTextIsReadAsHeadingsParagraphsAndItems() {
        let body = """
        # 첫 응답 시간을 **0.8초**로 줄인 과정

        첫 응답까지 4초가 걸렸습니다.
        원인은 `전체 응답`을 기다리는 구조였습니다.

        - 측정으로 [원인](https://example.com/x)을 좁혔습니다.
        * 스트리밍으로 바꿨습니다.
        1. 순서가 있는 줄
        > 인용한 줄

        ---
        ## 확인이 필요한 부분
        ```
        let a = 1
        ```
        """
        let expected: [[String: String]] = [
            ["kind": "h", "text": "첫 응답 시간을 0.8초로 줄인 과정"],
            ["kind": "p", "text": "첫 응답까지 4초가 걸렸습니다. 원인은 전체 응답을 기다리는 구조였습니다."],
            ["kind": "li", "text": "측정으로 원인을 좁혔습니다."],
            ["kind": "li", "text": "스트리밍으로 바꿨습니다."],
            ["kind": "p", "text": "1. 순서가 있는 줄"],
            ["kind": "p", "text": "인용한 줄"],
            ["kind": "h", "text": "확인이 필요한 부분"],
            ["kind": "p", "text": "let a = 1"],
        ]
        #expect(DebriefView.blocks(body) == expected)
        #expect(DebriefView.blocks("").isEmpty && DebriefView.blocks("\n \n").isEmpty)
        // A very long text is cut, and says where the rest is.
        let long = DebriefView.blocks(String(repeating: "가나다라마바사 ", count: 4000), maxChars: 100)
        #expect(long.count == 2 && long[0]["text"]?.count == 100 && long[1] == ["kind": "p", "text": DebriefView.moreLabel])
        #expect(JSONSerialization.isValidJSONObject(DebriefView.blocks(body)))
    }

    @Test func theWidgetShowsTheLastDebriefOrWhatIsHappening() {
        let now = at(12, 7, 12, 10)
        let file = DebriefFile(url: URL(fileURLWithPath: "/d/x.md"), kind: .portfolio, at: at(12, 7, 12, 5), records: 14, commits: 31,
                               body: "# 제목\n\n- 첫 응답까지 4초 넘게 걸리던 문제를 좁혔습니다.\n> 둘째 줄")
        let shown = DebriefView.payload(latest: file, running: nil, note: .none, recordCount: 14, now: now, calendar: seoul)
        #expect(shown["meta"] as? String == "포트폴리오용　오늘 12:05")
        let shownBlocks: [[String: String]] = [["kind": "h", "text": "제목"], ["kind": "li", "text": "첫 응답까지 4초 넘게 걸리던 문제를 좁혔습니다."],
                                               ["kind": "p", "text": "둘째 줄"]]
        #expect(shown["blocks"] as? [[String: String]] == shownBlocks)
        #expect(shown["source"] as? String == "기록 14건과 커밋 31개로 정리")
        #expect(shown["note"] as? String == "" && shown["fresh"] as? Bool == false)
        #expect(shown["canOpen"] as? Bool == true && shown["canRun"] as? Bool == true)
        #expect(shown["busy"] as? String == "" && shown["empty"] as? String == "")

        let copied = DebriefView.payload(latest: file, running: nil, note: .copied, recordCount: 14, now: now, calendar: seoul)
        #expect(copied["note"] as? String == "클립보드에 복사했습니다" && copied["fresh"] as? Bool == true)
        let failed = DebriefView.payload(latest: file, running: nil, note: .failed, recordCount: 14, now: now, calendar: seoul)
        #expect(failed["note"] as? String == "정리하지 못했습니다" && failed["fresh"] as? Bool == false)
        #expect(DebriefView.Note.noCodex.label == "Codex를 쓸 수 없습니다" && DebriefView.Note.failed.label == "정리하지 못했습니다")

        let running = DebriefView.payload(latest: file, running: .init(kind: .retro, records: 14, commits: 31), note: .none,
                                          recordCount: 14, now: now, calendar: seoul)
        #expect(running["meta"] as? String == "회고용　정리 중")
        #expect(running["busy"] as? String == "Codex가 기록 14건과 커밋 31개를 읽고 있습니다")
        #expect((running["blocks"] as? [[String: String]])?.isEmpty == true && running["note"] as? String == "" && running["source"] as? String == "")
        #expect(running["fresh"] as? Bool == false)
        #expect(running["canRun"] as? Bool == false && running["canOpen"] as? Bool == false)
        #expect(DebriefView.busyLabel(.init(kind: .retro, records: 3, commits: nil)) == "Codex가 기록 3건을 읽고 있습니다")
        #expect(DebriefView.sourceLabel(records: 3, commits: 0) == "기록 3건으로 정리")
        #expect(DebriefView.sourceLabel(records: nil, commits: nil) == "")

        let nothing = DebriefView.payload(latest: nil, running: nil, note: .none, recordCount: 0, now: now, calendar: seoul)
        #expect(nothing["empty"] as? String == "아직 정리한 글이 없습니다")
        #expect(nothing["canRun"] as? Bool == false && nothing["canOpen"] as? Bool == false && nothing["note"] as? String == "")
        #expect(JSONSerialization.isValidJSONObject(shown))
    }
}

@Suite struct ToolRunTests {
    private let env = ["PATH": "/usr/bin:/bin"]

    @Test func theExitStatusComesBack() {
        #expect(ToolRun.run("/bin/sh", ["-c", "exit 3"], environment: env, timeout: 5) == ToolRun.Result(status: 3, timedOut: false))
        #expect(ToolRun.run("/bin/sh", ["-c", "exit 0"], environment: env, timeout: 5).status == 0)
        #expect(ToolRun.run("/nonexistent/tool", [], environment: env, timeout: 5) == ToolRun.Result(status: nil, timedOut: false))
    }

    @Test func aToolThatTakesTooLongIsStopped() {
        let started = Date()
        let result = ToolRun.run("/bin/sleep", ["30"], environment: env, timeout: 0.3)
        #expect(result == ToolRun.Result(status: nil, timedOut: true))
        #expect(Date().timeIntervalSince(started) < 5)
    }

    @Test func whatTheToolPrintsGoesToTheFileWhenOneIsGiven() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let out = dir.appendingPathComponent("out.txt")
        #expect(ToolRun.run("/bin/sh", ["-c", "echo hello; echo problem >&2"], output: out, environment: env, timeout: 5).status == 0)
        #expect(try String(contentsOf: out, encoding: .utf8) == "hello\n")
    }

    @Test func aToolThatWillNotStopIsKilledWithItsHelpers() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pidFile = dir.appendingPathComponent("helper.pid")
        // Both the tool and its helper ignore the polite stop.
        let script = "trap '' TERM; /bin/sleep 30 & echo $! > '\(pidFile.path)'; wait"
        let result = ToolRun.run("/bin/sh", ["-c", script], environment: env, timeout: 0.5)
        #expect(result == ToolRun.Result(status: nil, timedOut: true))
        let helper = try #require(Int32(try String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        var gone = false
        for _ in 0..<40 where !gone {
            gone = kill(helper, 0) != 0
            if !gone { usleep(50_000) }
        }
        #expect(gone)
        if !gone { kill(helper, SIGKILL) }
    }

    @Test func theInputFileIsItsStandardInputAndItRunsInTheFolder() throws {
        let dir = scratch()
        defer { try? FileManager.default.removeItem(at: dir) }
        let work = dir.appendingPathComponent("work", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let input = dir.appendingPathComponent("request.txt")
        try Data("요청문\n".utf8).write(to: input)
        let result = ToolRun.run("/bin/sh", ["-c", "cat > copy.txt; pwd > where.txt"], input: input, directory: work, environment: env, timeout: 5)
        #expect(result.status == 0)
        #expect(try String(contentsOf: work.appendingPathComponent("copy.txt"), encoding: .utf8) == "요청문\n")
        let whereItRan = try String(contentsOf: work.appendingPathComponent("where.txt"), encoding: .utf8).trimmingCharacters(in: .newlines)
        #expect(URL(fileURLWithPath: whereItRan).resolvingSymlinksInPath().path == work.resolvingSymlinksInPath().path)
    }
}
