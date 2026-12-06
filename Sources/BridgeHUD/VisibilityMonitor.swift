import AppKit
import HUDCore

/// Decides whether anybody can see the HUD: not covered by windows, display awake, screen unlocked.
/// SIGUSR1 forces "hidden" and SIGUSR2 forces "visible" (coverage ignored) for CPU measurements.
@MainActor
final class VisibilityMonitor {
    private static let pollInterval: TimeInterval = 2

    var displayID: UInt32
    /// Regions the page paints, in web coordinates (top-left of the display).
    var paintRects: [CGRect] = [] {
        didSet { if paintRects != oldValue { pollCoverage() } }
    }
    private(set) var isVisible = true
    private(set) var isLocked = false
    /// True once the window list was compared with what the page paints. Until then `isVisible` is assumed.
    private(set) var measured = false
    /// Somebody can see the HUD, and that is known, not assumed: what leaves this Mac by itself waits for this.
    var isSeen: Bool { isVisible && measured }
    var onChange: ((Bool) -> Void)?
    /// The first comparison was made and the HUD is visible as assumed (covered: `onChange` says so instead).
    var onMeasured: (() -> Void)?
    var onWake: (() -> Void)?

    private var covered = false
    private var asleep = false
    private var forcedHidden = false
    private var forcedVisible = false
    private var justMeasured = false
    private var timer: Timer?
    private var signalSources: [DispatchSourceSignal] = []

    init(displayID: UInt32) { self.displayID = displayID }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(screensDidSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(screensDidWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(screenLocked), name: .init("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(screenUnlocked), name: .init("com.apple.screenIsUnlocked"), object: nil)
        signalSources = [(SIGUSR1, true), (SIGUSR2, false)].map { sig, hidden in
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.toggleForced(hidden: hidden) } }
            source.resume()
            return source
        }
        let t = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollCoverage() }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Removes every observer, the timer and the signal sources; the monitor can be dropped afterwards.
    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        timer?.invalidate()
        timer = nil
        signalSources.forEach { $0.cancel() }
        signalSources = []
        onChange = nil
        onMeasured = nil
        onWake = nil
    }

    // MARK: events

    @objc private func screensDidSleep() { asleep = true; reevaluate(reason: "sleep") }
    @objc private func screensDidWake() { asleep = false; reevaluate(reason: "wake"); onWake?() }
    @objc private func screenLocked() { isLocked = true; reevaluate(reason: "lock") }
    @objc private func screenUnlocked() { isLocked = false; reevaluate(reason: "unlock"); onWake?() }

    private func toggleForced(hidden: Bool) {
        if hidden { forcedHidden.toggle(); forcedVisible = false } else { forcedVisible.toggle(); forcedHidden = false }
        reevaluate(reason: "forced")
    }

    // MARK: evaluation

    private func pollCoverage() {
        guard refreshCovered() else { return }
        reevaluate(reason: covered ? "covered" : "uncovered", refresh: false)
    }

    /// Reads the window list unless asleep, locked or forced, where it cannot change the answer.
    @discardableResult
    private func refreshCovered() -> Bool {
        guard !asleep, !isLocked, !forcedHidden, !forcedVisible else { return false }
        let rects = hudRectsInGlobalSpace()
        covered = isHUDCovered(hudRects: rects, windowRects: otherWindowRects())
        if !measured, isHUDMeasured(hudRects: rects) {
            measured = true
            justMeasured = true
        }
        return true
    }

    private func reevaluate(reason: String, refresh: Bool = true) {
        if refresh { refreshCovered() }
        let now: Bool
        if asleep || isLocked || forcedHidden { now = false }
        else if forcedVisible { now = true }
        else { now = !covered }
        let first = justMeasured
        justMeasured = false
        guard now != isVisible else {
            if first, now { onMeasured?() }
            return
        }
        isVisible = now
        Log.write("visible=\(now) reason=\(reason)")
        onChange?(now)
    }

    private func hudRectsInGlobalSpace() -> [CGRect] {
        let origin = CGDisplayBounds(displayID).origin
        return paintRects.map { $0.offsetBy(dx: origin.x, dy: origin.y) }
    }

    /// Bounds of ordinary (layer 0, not fully transparent) windows owned by other processes.
    private func otherWindowRects() -> [CGRect] {
        let me = ProcessInfo.processInfo.processIdentifier
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  ((info[kCGWindowAlpha as String] as? Double) ?? 0) > 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != me,
                  let dict = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) else { return nil }
            return rect
        }
    }
}
