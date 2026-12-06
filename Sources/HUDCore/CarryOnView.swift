import Foundation

/// The `carryon` value the page draws: always all twelve keys of the plan's contract.
public enum CarryOnView {
    public static let openLabel = "Cursor에서 열기"
    public static let openFailedLabel = "Cursor를 찾을 수 없습니다"

    public static func changedLabel(_ n: Int) -> String {
        n == 1 ? "1 file" : "\(n) files"
    }

    /// The whole `carryon` value for the page. `repo` nil: git has not answered yet.
    /// A timed-out read claims nothing either: it looks the same as no answer.
    public static func payload(project: Project?, projectCount: Int, memo: Memo?, repo: RepoState?,
                               editing: Bool, openFailed: Bool, now: Date, calendar: Calendar) -> [String: Any] {
        var value: [String: Any] = [
            "state": "empty", "project": "", "canSwitch": false, "title": "", "editing": editing,
            "branch": "", "base": "", "ahead": 0, "onBase": true, "changed": "", "last": "",
            "openLabel": openFailed ? openFailedLabel : openLabel,
        ]
        guard let project else { return value }
        value["project"] = project.name
        value["canSwitch"] = projectCount >= 2
        value["title"] = memo?.text ?? ""
        value["last"] = CarryOnStore.lastLabel(memo?.editedAt, now: now, calendar: calendar)
        switch repo {
        case nil, .timedOut?:
            value["state"] = "ok"
        case .notARepo?:
            value["state"] = "norepo"
        case .denied?:
            value["state"] = "denied"
        case .ok(let git)?:
            value["state"] = "ok"
            value["branch"] = git.branch
            value["base"] = git.base
            value["ahead"] = git.ahead
            value["onBase"] = git.onBase
            value["changed"] = changedLabel(git.changed)
        }
        return value
    }
}
