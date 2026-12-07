import Foundation
import HUDCore

/// Fetches the fixtures feed, keeps the last copy on disk and sends the next fixture as the `fixture` value.
/// This is the HUD's one request to the network so far: a plain GET of a public calendar address, with no
/// cookies and nothing about the user in it. The log gets fixed words and numbers only.
@MainActor
final class FixtureController {
    private enum Failure: Error {
        case http(Int), timeout, offline, tooBig, empty, other

        var word: String {
            switch self {
            case .http(let code): return "http\(code)"
            case .timeout: return "timeout"
            case .offline: return "offline"
            case .tooBig: return "toobig"
            case .empty: return "empty"
            case .other: return "other"
            }
        }
    }

    private let deliver: ([String: Any]) -> Void
    private let cacheFile: URL
    /// Holds the address the copy on disk came from: a copy of another address is not used.
    private let sourceFile: URL
    private var url: URL
    private var fixtures: [Fixture] = []
    private var lastSuccess: Date?
    private var lastAttempt: Date?
    private var failed = false
    private var fetching = false
    /// The widget is on (the user may turn it off): only then is the feed fetched.
    private var enabled = true
    private var hourly: Timer?
    private var kickoffTimer: Timer?
    private let session: URLSession

    init(home: String, setting: String?, send: @escaping ([String: Any]) -> Void) {
        deliver = send
        let dir = URL(fileURLWithPath: home).appendingPathComponent("Library/Caches/BridgeHUD", isDirectory: true)
        cacheFile = dir.appendingPathComponent("fixtures.ics")
        sourceFile = dir.appendingPathComponent("fixtures.source")
        url = FixtureFeed.url(from: setting)
        if FixtureFeed.isIgnored(setting) { Log.write("fixture address ignored") }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        config.waitsForConnectivity = true // at login or after waking the network may not be up yet
        session = URLSession(configuration: config)
    }

    /// Shows the copy on disk, fetches if it is time, and looks again every hour.
    func start() {
        loadCopy()
        push()
        check()
        let t = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.shown() } }
        t.tolerance = 300
        RunLoop.main.add(t, forMode: .common)
        hourly = t
    }

    func pageReady() { push() }

    /// The HUD came into view. Timers stand still while the Mac sleeps, so a kickoff that passed meanwhile and a
    /// fetch that fell due are caught up here.
    func shown() {
        push()
        check()
    }

    /// The address in the settings changed: what was received from the old one is dropped.
    func setAddress(_ setting: String?) {
        let next = FixtureFeed.url(from: setting)
        if FixtureFeed.isIgnored(setting) { Log.write("fixture address ignored") }
        guard next != url else { return }
        url = next
        fixtures = []
        lastSuccess = nil
        lastAttempt = nil
        failed = false
        try? FileManager.default.removeItem(at: cacheFile)
        try? FileManager.default.removeItem(at: sourceFile)
        push()
        check()
    }

    private func loadCopy() {
        guard let source = try? String(contentsOf: sourceFile, encoding: .utf8), source == url.absoluteString,
              let data = try? Data(contentsOf: cacheFile), data.count <= FixtureFeed.maxBytes else { return }
        fixtures = FixtureFeed.fixtures(from: ICS.events(from: String(decoding: data, as: UTF8.self)))
        lastSuccess = (try? FileManager.default.attributesOfItem(atPath: cacheFile.path))?[.modificationDate] as? Date
    }

    /// The widget was turned on or off. Off, nothing is fetched; on again, a fetch that fell due meanwhile happens.
    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on { check() }
    }

    private func check() {
        guard enabled, !fetching, FixtureFeed.isDue(now: Date(), lastSuccess: lastSuccess, lastAttempt: lastAttempt, failed: failed) else { return }
        fetching = true
        lastAttempt = Date()
        let asked = url
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("BridgeHUD", forHTTPHeaderField: "User-Agent")
        request.setValue("text/calendar", forHTTPHeaderField: "Accept")
        request.setValue("en", forHTTPHeaderField: "Accept-Language") // else the system sends the user's languages
        let session = self.session
        Task { [weak self] in
            let result = await Self.download(request, session: session)
            self?.fetched(result, from: asked)
        }
    }

    /// The body of a 200 answer, given up once it is larger than a feed can be.
    nonisolated private static func download(_ request: URLRequest, session: URLSession) async -> Result<Data, Failure> {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { return .failure(.other) }
            guard http.statusCode == 200 else { return .failure(.http(http.statusCode)) }
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > FixtureFeed.maxBytes { return .failure(.tooBig) }
            }
            return .success(data)
        } catch let error as URLError {
            switch error.code {
            case .timedOut: return .failure(.timeout)
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed: return .failure(.offline)
            default: return .failure(.other)
            }
        } catch {
            return .failure(.other)
        }
    }

    private func fetched(_ result: Result<Data, Failure>, from asked: URL) {
        fetching = false
        guard asked == url else { // the address changed meanwhile: this answer belongs to the old one
            check()
            return
        }
        var outcome = result
        if case .success(let data) = result {
            let events = ICS.events(from: String(decoding: data, as: UTF8.self))
            if events.isEmpty {
                outcome = .failure(.empty) // an answer that is not a calendar does not replace the copy
            } else {
                fixtures = FixtureFeed.fixtures(from: events)
                lastSuccess = Date()
                failed = false
                try? FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: cacheFile, options: .atomic)
                try? Data(url.absoluteString.utf8).write(to: sourceFile, options: .atomic)
                Log.write("fixture fetch ok fixtures=\(fixtures.count)")
            }
        }
        if case .failure(let failure) = outcome {
            failed = true
            Log.write("fixture fetch failed reason=\(failure.word)")
        }
        push()
    }

    /// Sends the next fixture and comes back when it kicks off, to show the one after it.
    private func push() {
        let next = FixtureFeed.next(fixtures, now: Date())
        deliver(FixtureView.payload(next: next, stale: failed))
        kickoffTimer?.invalidate()
        kickoffTimer = nil
        guard let next else { return }
        let t = Timer(fire: next.kickoff.addingTimeInterval(1), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.push() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        kickoffTimer = t
    }
}
