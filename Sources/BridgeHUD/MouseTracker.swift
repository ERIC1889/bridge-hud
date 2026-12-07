import AppKit
import HUDCore

/// Makes the panel click-through except over the regions the web page reports as clickable, and tells the page
/// where the pointer is while it is over one of its widgets.
@MainActor
final class MouseTracker {
    private let panel: NSPanel
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var inside = false
    /// The pointer is being told to the page: it is over a clickable or a painted region.
    private var watching = false
    /// A press that began on the page is still down: until it is released the panel keeps the mouse, so a widget
    /// dragged by its title is followed when the pointer runs ahead of it.
    private var held = false

    /// Where the pointer is on the page while it is over a clickable or a painted region; nil once when it leaves.
    /// The page cannot see this itself: its window is never key, and WebKit then ignores pointer moves.
    var onPointer: ((CGPoint?) -> Void)?

    var hitMap = HitMap(rects: []) {
        didSet { if hitMap != oldValue { update(at: NSEvent.mouseLocation) } }
    }

    /// The regions the page paints (its widgets): over them the page hears where the pointer is (a widget shows the
    /// corner it is sized by), but clicks still go to the desktop unless a clickable region is there too.
    var hoverMap = HitMap(rects: []) {
        didSet { if hoverMap != oldValue { update(at: NSEvent.mouseLocation) } }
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

    func pressBegan() { held = true }

    func pressEnded() {
        guard held else { return }
        held = false
        update(at: NSEvent.mouseLocation)
    }

    private func detach() {
        held = false
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        if watching { onPointer?(nil) }
        inside = false
        watching = false
        panel.ignoresMouseEvents = true
    }

    private func update(at screenPoint: CGPoint) {
        guard isEnabled else { return }
        // A release that never came here (taken by a drag session, or by another app) must not leave the panel
        // in the way of the desktop.
        if held, NSEvent.pressedMouseButtons & 1 == 0 { held = false }
        let web = HitMap.webPoint(fromScreen: screenPoint, panelFrame: panel.frame)
        let now = held || hitMap.contains(webPoint: web)
        panel.ignoresMouseEvents = !now
        if now != inside {
            inside = now
            Log.write(now ? "hit enter" : "hit leave")
        }
        let seen = now || hoverMap.contains(webPoint: web)
        if seen != watching {
            watching = seen
            if !seen { onPointer?(nil) }
        }
        if seen { onPointer?(web) }
    }
}
