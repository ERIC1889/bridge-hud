import Foundation
import HUDCore

/// Reads Claude Code's local session records (read-only) and keeps daily token totals.
/// Nothing from a record is ever logged; only the computed totals are.
final class TranscriptScanner {
    private struct Position { var fileID: UInt64; var offset: UInt64 }

    private let root: URL
    private let onTotals: @MainActor (_ today: Int, _ max7: Int) -> Void
    private let queue = DispatchQueue(label: "local.bridgehud.scanner", qos: .utility)
    private var calendar = Calendar.current
    private var ledger = TokenLedger()
    private var positions: [String: Position] = [:]
    private var lastTotals: (today: Int, max7: Int)?
    private var totalsLine = ThrottledLine(interval: 60)
    private var lastDropDay: Date?
    private let usageMarker = Data(#""usage""#.utf8)

    init(root: URL, onTotals: @escaping @MainActor (_ today: Int, _ max7: Int) -> Void) {
        self.root = root
        self.onTotals = onTotals
    }

    func scanNow() {
        queue.async { [self] in scan() }
    }

    private func scan() {
        let now = Date()
        calendar = Calendar.current
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        let recentCutoff = now.addingTimeInterval(-8 * 86_400)
        if let en = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
            for case let url as URL in en where url.pathExtension == "jsonl" {
                autoreleasepool { // what one file's parsing leaves behind is freed before the next file
                    guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { return }
                    // A file we have never read must have been touched in the last 8 days; known files are always checked.
                    if positions[url.path] == nil, (v.contentModificationDate ?? .distantPast) < recentCutoff { return }
                    readNewBytes(of: url)
                }
            }
        }
        let today = calendar.startOfDay(for: now)
        if lastDropDay != today {
            ledger.dropRecords(olderThanDays: 8, from: now, calendar: calendar)
            lastDropDay = today
        }
        let totals = (ledger.total(onDayContaining: now, calendar: calendar),
                      ledger.maxDailyTotal(days: 7, endingAt: now, calendar: calendar))
        // The log gets the totals at most once a minute (at once on a new day); the page gets every change.
        let line = "tokens today=\(totals.0) max=\(totals.1)"
        if totalsLine.shouldWrite(line, at: now, calendar: calendar) { Log.write(line) }
        if let last = lastTotals, last == totals { return }
        lastTotals = totals
        let handler = onTotals
        DispatchQueue.main.async { MainActor.assumeIsolated { handler(totals.0, totals.1) } }
    }

    /// At most this much of a file is read at once; a line longer than that is carried over to the next read.
    static let chunkBytes = 1 << 20

    /// Reads from the remembered offset up to the last newline, in chunks of at most `chunkBytes`. A file that
    /// shrank or whose identity (inode) changed is read again from the start; the ledger drops duplicate records.
    private func readNewBytes(of url: URL) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attrs[.size] as? NSNumber)?.uint64Value,
              let fileID = (attrs[.systemFileNumber] as? NSNumber)?.uint64Value else { return }
        var start: UInt64 = 0
        if let p = positions[url.path], p.fileID == fileID, p.offset <= size { start = p.offset }
        if start == size { positions[url.path] = Position(fileID: fileID, offset: size); return }
        guard let h = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? h.close() }
        guard (try? h.seek(toOffset: start)) != nil else { return }
        var offset = start   // just past the last complete line
        var carry = Data()   // the beginning of a line that is not finished yet
        var readAnything = false
        while let chunk = try? h.read(upToCount: Self.chunkBytes), !chunk.isEmpty {
            readAnything = true
            // Only the new chunk is searched, and the carried line only grows, so a long line costs no more than its length.
            guard let lastNewline = chunk.lastIndex(of: 0x0A) else { carry.append(chunk); continue }
            carry.append(chunk[chunk.startIndex...lastNewline]) // now whole lines only
            for raw in carry.split(separator: 0x0A, omittingEmptySubsequences: true) {
                let line = Data(raw)
                guard line.range(of: usageMarker) != nil, let r = TokenLine.parse(line) else { continue }
                ledger.add(r)
            }
            offset += UInt64(carry.count)
            carry = Data(chunk[(lastNewline + 1)...])
        }
        guard readAnything else { return }
        positions[url.path] = Position(fileID: fileID, offset: offset) // a partial last line is read again next time
    }
}
