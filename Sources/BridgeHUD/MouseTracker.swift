import AppKit
import HUDCore

/// Makes the panel click-through except over the regions the web page reports as clickable.
@MainActor
final class MouseTracker {
    private let panel: NSPanel
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var inside = false

    /// Where the pointer is on the page while it is over a clickable region; nil once when it leaves. The page
    /// cannot see this itself: its window is never key, and WebKit then ignores pointer moves.
    var onPointer: ((CGPoint?) -> Void)?

    var hitMap = HitMap(rects: []) {
        didSet { if hitMap != oldValue { update(at: NSEvent.mouseLocation) } }
    }

    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            isEnabled ? attach() : detach()
        }
    }

    init(panel: NSPanel) {
        self.panel = panel
        panel.ignoresMouseEvents = true
        attach()
    }

    deinit {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    private func attach() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(at: NSEvent.mouseLocation) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.update(at: NSEvent.mouseLocation) }
            return event
        }
    }

    private func detach() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        if inside { onPointer?(nil) }
        inside = false
        panel.ignoresMouseEvents = true
    }

    private func update(at screenPoint: CGPoint) {
        guard isEnabled else { return }
        let web = HitMap.webPoint(fromScreen: screenPoint, panelFrame: panel.frame)
        let now = hitMap.contains(webPoint: web)
        panel.ignoresMouseEvents = !now
        if now != inside {
            inside = now
            Log.write(now ? "hit enter" : "hit leave")
            if !now { onPointer?(nil) }
        }
        if now { onPointer?(web) }
    }
}
