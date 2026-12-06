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

private let p = Project(name: "Example / 백엔드", path: "/p")
private let memo = Memo(text: "첫 응답까지 걸리는 시간 확인", editedAt: at(2026, 12, 5, 23, 10))
private let now = at(2026, 12, 6, 20, 0)
private func view(project: Project? = p, count: Int = 1, memo: Memo? = memo, repo: RepoState?, editing: Bool = false, openFailed: Bool = false) -> NSDictionary {
    CarryOnView.payload(project: project, projectCount: count, memo: memo, repo: repo, editing: editing, openFailed: openFailed, now: now, calendar: seoul) as NSDictionary
}

@Suite struct CarryOnViewTests {
    @Test func aRepositoryWithABranchAhead() {
        let got = view(repo: .ok(GitSnapshot(branch: "feature/streaming", base: "main", ahead: 3, changed: 3)))
        let want: NSDictionary = ["state": "ok", "project": "Example / 백엔드", "canSwitch": false, "title": "첫 응답까지 걸리는 시간 확인",
            "editing": false, "branch": "feature/streaming", "base": "main", "ahead": 3, "onBase": false, "changed": "3 files",
            "last": "어제 23:10", "openLabel": "Cursor에서 열기"]
        #expect(got == want)
    }
    @Test func beforeGitAnswersNothingIsClaimed() {
        let got = view(repo: nil)
        #expect(got["state"] as? String == "ok")
        #expect(got["branch"] as? String == "")
        #expect(got["changed"] as? String == "")
        #expect(got["onBase"] as? Bool == true)
        #expect(got["ahead"] as? Int == 0)
        #expect(view(repo: .timedOut) == got)
    }
    @Test func deniedRepoStillShowsMemo() {
        let got = view(repo: .denied)
        #expect(got["state"] as? String == "denied")
        #expect(got["title"] as? String == "첫 응답까지 걸리는 시간 확인")
        #expect(got["branch"] as? String == "")
        #expect(view(repo: .notARepo)["state"] as? String == "norepo")
    }
    @Test func noProjectIsTheEmptyState() {
        let got = view(project: nil, count: 0, memo: nil, repo: nil)
        let want: NSDictionary = ["state": "empty", "project": "", "canSwitch": false, "title": "", "editing": false, "branch": "", "base": "",
            "ahead": 0, "onBase": true, "changed": "", "last": "", "openLabel": "Cursor에서 열기"]
        #expect(got == want)
    }
    @Test func switchingEditingAndAFailedOpenShow() {
        let got = view(count: 2, memo: nil, repo: .ok(GitSnapshot(branch: "main", base: "main", ahead: 0, changed: 1)), editing: true, openFailed: true)
        #expect(got["canSwitch"] as? Bool == true)
        #expect(got["editing"] as? Bool == true)
        #expect(got["title"] as? String == "")
        #expect(got["last"] as? String == "")
        #expect(got["onBase"] as? Bool == true)
        #expect(got["changed"] as? String == "1 file")
        #expect(got["openLabel"] as? String == "Cursor를 찾을 수 없습니다")
    }
    @Test func theValueIsValidJSON() {
        #expect(JSONSerialization.isValidJSONObject(view(repo: .ok(GitSnapshot(branch: "b", base: "main", ahead: 1, changed: 0)))))
        #expect(CarryOnView.changedLabel(0) == "0 files")
    }
}
