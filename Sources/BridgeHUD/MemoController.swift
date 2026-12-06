import Foundation
import HUDCore

/// Quick memos on their way to Notion. A memo is written to the queue file first and leaves it only when Notion
/// has taken it, so nothing typed is lost while the network, the key or the page is missing.
/// The log gets fixed words and numbers only: never a memo's text, the key or the page.
@MainActor
final class MemoController {
    private enum Delivery: Sendable {
        case noKey, badKey
        /// The answer's status, its body when it may say the write was saved after all, and its `Retry-After` seconds.
        case answer(status: Int?, body: Data?, retryAfter: Int?)
    }

    private static let refusedRetry: TimeInterval = 600

    private let file: URL
    private var queue: MemoQueue
    /// The last few memos written, sent or not, for the lines under the HUD's buttons.
    private let recentFile: URL
    private var recent: [MemoQueue.Item]
    /// The queue file was there but could not be read: it is kept aside before the first save overwrites it.
    private var keepBroken: Bool
    private var pageSetting: String?
    private var sending = false
    private var attempt = 0
    private var retryTimer: Timer?
    private var waitingFor: String?
    private let session: URLSession
    /// Called when the number of unsent memos changed.
    var onChange: (() -> Void)?

    init(home: String, pageSetting: String?) {
        file = MemoQueue.file(home: home)
        recentFile = RecentMemos.file(home: home)
        recent = MemoQueue.load(from: recentFile).queue.items
        let loaded = MemoQueue.load(from: file)
        queue = loaded.queue
        keepBroken = !loaded.readable
        if !loaded.readable { Log.write("memo queue unreadable") }
        self.pageSetting = pageSetting
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        session = URLSession(configuration: config)
    }

    var unsentCount: Int { queue.items.count }

    /// The newest memos for the HUD, newest first.
    /// The quick memos kept on this Mac, oldest first.
    var recentItems: [MemoQueue.Item] { recent }

    var recentRows: [[String: Any]] { RecentMemos.rows(recent, waiting: queue.items, now: Date(), calendar: .current) }

    /// Sends what was left from before.
    func start() { flush() }

    /// The page in the settings changed: try again now.
    func setPage(_ setting: String?) {
        guard setting != pageSetting else { return }
        pageSetting = setting
        retryNow()
    }

    /// Keeps the memo, then tries to send. False when it could not be kept (empty, queue full, file not writable).
    func add(_ text: String) -> Bool {
        var next = queue
        guard next.add(text, at: Date()) else { return false }
        guard save(next) else { return false }
        queue = next
        if let item = next.items.last {
            recent = RecentMemos.adding(item, to: recent)
            do { try MemoQueue(items: recent).save(to: recentFile) } catch { Log.write("memo list save failed") }
        }
        Log.write("memo kept unsent=\(queue.items.count)")
        onChange?()
        retryNow()
        return true
    }

    private func retryNow() {
        retryTimer?.invalidate()
        retryTimer = nil
        flush()
    }

    private func save(_ next: MemoQueue) -> Bool {
        do {
            if keepBroken {
                if FileManager.default.fileExists(atPath: file.path) {
                    let aside = file.appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970))")
                    try FileManager.default.moveItem(at: file, to: aside)
                }
                keepBroken = false
            }
            try next.save(to: file)
            return true
        } catch {
            Log.write("memo queue save failed")
            return false
        }
    }

    /// Sends the oldest memo; each success sends the next. One request at a time.
    private func flush() {
        guard !sending, let first = queue.items.first else { return }
        guard let page = Notion.pageID(from: pageSetting) else {
            wait(for: "nopage")
            return
        }
        sending = true
        let session = self.session
        Task { [weak self] in
            let delivery = await Self.deliver(first.text, page: page, session: session)
            self?.delivered(first, delivery)
        }
    }

    /// Off the main thread: reading the key may wait for the user to answer the keychain's question.
    nonisolated private static func deliver(_ text: String, page: String, session: URLSession) async -> Delivery {
        guard let token = readKey() else { return .noKey }
        guard let request = Notion.request(pageID: page, token: token, text: text) else { return .badKey }
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            return .answer(status: http?.statusCode, body: http?.statusCode == 503 ? data : nil,
                           retryAfter: http?.value(forHTTPHeaderField: "Retry-After").flatMap { Int($0) })
        } catch {
            return .answer(status: nil, body: nil, retryAfter: nil)
        }
    }

    /// The key is read with the system's `security` tool, the same tool the user stored it with. An item made by that
    /// tool trusts it, so no keychain question appears, also after the app is rebuilt (an ad-hoc signed app would be
    /// asked again after every build). The key comes back on a pipe: it is never in an argument or in the log.
    nonisolated private static func readKey() -> String? {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        tool.arguments = ["find-generic-password", "-s", Notion.keychainService, "-a", Notion.keychainAccount, "-w"]
        let out = Pipe()
        tool.standardOutput = out
        tool.standardError = FileHandle.nullDevice
        tool.standardInput = FileHandle.nullDevice
        do { try tool.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0, data.count <= 4096,
              let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    private func delivered(_ item: MemoQueue.Item, _ delivery: Delivery) {
        sending = false
        switch delivery {
        // The key may be put in the keychain at any time: look again every ten minutes while memos wait.
        case .noKey:
            wait(for: "nokey")
            retry(after: Self.refusedRetry)
        case .badKey:
            wait(for: "badkey")
            retry(after: Self.refusedRetry)
        case .answer(let status, let body, let retryAfter):
            switch Notion.outcome(status: status, body: body) {
            case .sent:
                // Out of the queue even when the file cannot be rewritten: the page has the line, and sending it
                // again would add it again. (The file may then still hold it at the next start: one repeat at most.)
                if queue.items.first == item { queue.items.removeFirst() }
                _ = save(queue)
                attempt = 0
                waitingFor = nil
                Log.write("memo sent unsent=\(queue.items.count)")
                onChange?()
                flush()
            case .refused(let code):
                wait(for: "refused\(code)")
                retry(after: Self.refusedRetry)
            case .later:
                attempt += 1
                Log.write("memo send later attempt=\(attempt)")
                retry(after: Notion.retryDelay(attempt: attempt, retryAfter: retryAfter))
            }
        }
    }

    /// Logged once per reason, not on every try.
    private func wait(for reason: String) {
        guard waitingFor != reason else { return }
        waitingFor = reason
        Log.write("memo waiting reason=\(reason)")
    }

    private func retry(after seconds: TimeInterval) {
        retryTimer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.flush() } }
        t.tolerance = seconds / 10
        RunLoop.main.add(t, forMode: .common)
        retryTimer = t
    }
}
