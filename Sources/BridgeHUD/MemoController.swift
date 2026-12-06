import Foundation
import HUDCore

/// Quick memos on their way to Notion. A memo is written to the queue file first and leaves it only when Notion
/// has taken it, so nothing typed is lost while the network, the key or the page is missing.
/// A memo rewritten or removed in the HUD is changed in Notion too when Notion named its line as it took it
/// (the user chose this on 2026-12-07): the change waits in the same file until Notion has made it.
/// The log gets fixed words and numbers only: never a memo's text, the key, the page or a line's name.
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

    /// Memos not sent yet and changes Notion has not made yet.
    var unsentCount: Int { queue.waitingCount }

    /// The quick memos kept on this Mac, oldest first.
    var recentItems: [MemoQueue.Item] { recent }

    /// The memo a row of the HUD names.
    func item(for key: String) -> MemoQueue.Item? {
        MemoEdit.index(of: key, in: recent).map { recent[$0] }
    }

    /// Whether a change to the memo reaches Notion: it is still to be sent, or Notion named its line as it took it.
    func reachesNotion(_ item: MemoQueue.Item) -> Bool {
        item.block != nil || queue.items.contains { $0.at == item.at }
    }

    /// The memo gets new words, here and in Notion. False when it is not there any more or could not be kept.
    func rewrite(key: String, text: String) -> Bool {
        guard let next = MemoEdit.rewrite(MemoEdit.State(recent: recent, queue: queue), key: key, text: text) else { return false }
        return keep(next, word: "rewritten")
    }

    /// The memo goes from the HUD's list, and from Notion (to its trash) when Notion has it.
    func remove(key: String) -> Bool {
        guard let next = MemoEdit.remove(MemoEdit.State(recent: recent, queue: queue), key: key) else { return false }
        return keep(next, word: "removed")
    }

    /// The queue file first: what Notion is to be told must not be lost. Then this Mac's list. When only the list
    /// changes (a memo Notion's line cannot be reached for), the list file is all there is: it must be written.
    private func keep(_ next: MemoEdit.State, word: String) -> Bool {
        guard next != MemoEdit.State(recent: recent, queue: queue) else { return true }
        if next.queue == queue {
            let before = recent
            recent = next.recent
            guard saveRecent() else {
                recent = before
                return false
            }
        } else {
            guard save(next.queue) else { return false }
            queue = next.queue
            recent = next.recent
            saveRecent()
        }
        Log.write("memo \(word) waiting=\(queue.waitingCount)")
        onChange?()
        retryNow()
        return true
    }

    @discardableResult
    private func saveRecent() -> Bool {
        do {
            try MemoQueue(items: recent).save(to: recentFile)
            return true
        } catch {
            Log.write("memo list save failed")
            return false
        }
    }

    /// The newest memos for the HUD, newest first.
    var recentRows: [[String: Any]] { RecentMemos.rows(recent, queue: queue, now: Date(), calendar: .current) }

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
            saveRecent()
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

    /// Sends the oldest memo, and when none can go makes the oldest change (`MemoEdit.step`); each success goes on
    /// to the next. One request at a time.
    private func flush() {
        guard !sending else { return }
        let session = self.session
        let page = Notion.pageID(from: pageSetting)
        if page == nil, !queue.items.isEmpty { wait(for: "nopage") }
        switch MemoEdit.step(queue, hasPage: page != nil) {
        case .send(let first):
            guard let page else { return }
            sending = true
            Task { [weak self] in
                let delivery = await Self.deliver(first.text, page: page, session: session)
                self?.delivered(first, delivery)
            }
        case .change(let change):
            sending = true
            Task { [weak self] in
                let delivery = await Self.apply(change, session: session)
                self?.changed(change, delivery)
            }
        case .needsPage, .nothing:
            break
        }
    }

    /// Off the main thread, like `deliver`: the line named in `change` gets its new words or goes to Notion's trash.
    nonisolated private static func apply(_ change: MemoQueue.Change, session: URLSession) async -> Delivery {
        guard let token = readKey() else { return .noKey }
        // A change in the queue is well formed (`MemoQueue.load`, `MemoEdit`), so no request means the key cannot
        // be put into one.
        let request: URLRequest?
        if let text = change.text {
            request = Notion.updateRequest(block: change.block, token: token, text: text)
        } else {
            request = Notion.deleteRequest(block: change.block, token: token)
        }
        guard let request else { return .badKey }
        do {
            let (_, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            return .answer(status: http?.statusCode, body: nil, retryAfter: http?.value(forHTTPHeaderField: "Retry-After").flatMap { Int($0) })
        } catch {
            return .answer(status: nil, body: nil, retryAfter: nil)
        }
    }

    private func changed(_ change: MemoQueue.Change, _ delivery: Delivery) {
        sending = false
        switch delivery {
        case .noKey:
            wait(for: "nokey")
            retry(after: Self.refusedRetry)
        case .badKey:
            // The key in the keychain cannot be put into a request. The change waits for a better one, as a memo does.
            wait(for: "badkey")
            retry(after: Self.refusedRetry)
        case .answer(let status, _, let retryAfter):
            switch Notion.changeOutcome(status: status) {
            case .done:
                dropChange(change, word: "done")
            case .gone(let code):
                dropChange(change, word: "dropped status=\(code)")
            case .refused(let code):
                wait(for: "change-refused\(code)")
                retry(after: Self.refusedRetry)
            case .later:
                attempt += 1
                Log.write("memo change later attempt=\(attempt)")
                retry(after: Notion.retryDelay(attempt: attempt, retryAfter: retryAfter))
            }
        }
    }

    /// The change is finished with, made or not. A newer change put in its place while the request was on its way
    /// stays.
    private func dropChange(_ change: MemoQueue.Change, word: String) {
        if queue.changes.first == change { queue.changes.removeFirst() }
        _ = save(queue)
        attempt = 0
        waitingFor = nil
        Log.write("memo change \(word) waiting=\(queue.waitingCount)")
        onChange?()
        flush()
    }

    /// Off the main thread: reading the key may wait for the user to answer the keychain's question.
    nonisolated private static func deliver(_ text: String, page: String, session: URLSession) async -> Delivery {
        guard let token = readKey() else { return .noKey }
        guard let request = Notion.request(pageID: page, token: token, text: text) else { return .badKey }
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            // The body names the line the memo became (200), or says a 503 saved it after all.
            let keep = http?.statusCode == 200 || http?.statusCode == 503
            return .answer(status: http?.statusCode, body: keep ? data : nil,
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
                // The line's name is remembered with the memo, so it can be rewritten or removed in Notion later;
                // a memo rewritten or removed while this request was on its way gets its change now.
                let block = Notion.blockID(status: status, body: body)
                // Rewritten while on its way and Notion named no line: Notion keeps the old words. Only the log knows.
                let stale = block == nil && queue.items.contains { $0.at == item.at && $0.text != item.text }
                let next = MemoEdit.delivered(MemoEdit.State(recent: recent, queue: queue), sent: item, block: block)
                queue = next.queue
                recent = next.recent
                _ = save(queue)
                saveRecent()
                attempt = 0
                waitingFor = nil
                Log.write("memo sent unsent=\(queue.items.count) named=\(block == nil ? 0 : 1)\(stale ? " stale=1" : "")")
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
