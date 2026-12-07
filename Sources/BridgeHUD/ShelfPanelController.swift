import AppKit
import WebKit
import HUDCore

/// Avoids the retain cycle WKUserContentController has with its message handler.
private final class ShelfMessageProxy: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var target: ShelfPanelController?
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.handle(message.body) }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        MainActor.assumeIsolated { target?.pageEnded() }
    }
}

/// The menu bar list: the capture list and the menu, in a panel that comes down from the HUD's menu bar icon above
/// every window (the desktop HUD is under them). The user calls it with a click on the icon, so it takes the
/// keyboard; it closes on Esc, on a click anywhere else and when it loses the keyboard, except while a picture is
/// being dragged out of it.
@MainActor
final class ShelfPanelController: NSObject, NSWindowDelegate {
    private static let startSize = NSSize(width: 432, height: 260)
    private static let sizeRange: ClosedRange<CGFloat> = 120...900

    /// Capture actions, menu rows (`menu.reload`, `menu.places`, `menu.config`, `menu.quit`) and the look's settings
    /// (`look.theme`, `look.widget`, `look.size`, `look.sizes`) pressed in the list.
    var onMessage: (([String: Any]) -> Void)?
    /// The list came up (true) or went away (false).
    var onOpenChange: ((Bool) -> Void)?
    private(set) var isOpen = false
    let drag = FileDrag()

    private var panel: NSPanel?
    private var webView: WKWebView?
    private var webRoot: URL?
    private let proxy = ShelfMessageProxy()
    private var ready = false
    private var captures: [String: Any]?
    private var log: [String: Any]?
    private var note = ""
    private var look: [String: Any]?
    private var themes: [String: Any] = [:]
    private var anchor = NSRect.zero
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var lastMouseDown: NSEvent?
    /// The menu bar icon's own window: a press there is the icon's business (it toggles the list).
    private weak var iconWindow: NSWindow?

    override init() {
        super.init()
        proxy.target = self
        drag.onEnd = { [weak self] dropped in
            // After a drop the list has done its job, wherever the keyboard is; a drag that was let go nowhere
            // leaves the list open unless the keyboard went to another app meanwhile.
            guard let self, self.isOpen, dropped || self.panel?.isKeyWindow != true else { return }
            self.close()
        }
    }

    /// The icon was pressed: the list comes down under it, or goes away when it is there.
    func toggle(under button: NSStatusBarButton?, webRoot: URL) {
        if isOpen { close() } else { show(under: button, webRoot: webRoot) }
    }

    /// The latest capture list; kept for a list that is opened later.
    func send(captures value: [String: Any]) {
        captures = value
        if ready, isOpen { push(["captures": value]) } // a closed list gets the latest when it opens
    }

    /// The page's process ended: the list is built again the next time it is opened.
    fileprivate func pageEnded() {
        Log.write("shelf web process ended")
        reset()
    }

    /// The Log value: the record field shows its project and whether a record can be written.
    func send(log value: [String: Any]) {
        log = value
        if ready, isOpen { push(["log": value]) }
    }

    /// Whether the line sent with `log.add` was saved: the field is emptied, or keeps its text.
    func send(logSaved saved: Bool) {
        if ready { push(["logSaved": saved]) }
    }

    /// A line above the menu (a settings file that cannot be read); empty for none.
    func send(note text: String) {
        note = text
        if ready { push(["note": text]) }
    }

    /// The look and the user's own themes, for the list's settings.
    func send(look value: [String: Any], themes ownThemes: [String: Any]) {
        look = value
        themes = ownThemes
        if ready, isOpen { push(["themes": ownThemes, "look": value]) }
    }

    /// The page files may have moved (a new `webRoot`): the next opening builds the list again.
    func reset() {
        close()
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "hud")
        webView?.navigationDelegate = nil
        panel?.close()
        panel = nil
        webView = nil
        ready = false
    }

    private func show(under button: NSStatusBarButton?, webRoot: URL) {
        if self.webRoot != webRoot { reset() }
        self.webRoot = webRoot
        let (panel, webView) = ensurePanel(webRoot: webRoot)
        iconWindow = button?.window
        if let icon = button?.window?.frame, icon.width > 0 {
            anchor = icon
        } else if let screen = NSScreen.main {
            anchor = NSRect(x: screen.visibleFrame.maxX - 60, y: screen.visibleFrame.maxY, width: 24, height: 24)
        }
        place(panel, size: panel.frame.size)
        isOpen = true
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(webView) // keys go to the page: Esc closes the list
        if ready { // what changed while the list was closed
            var patch: [String: Any] = [:]
            if let captures { patch["captures"] = captures }
            if let log { patch["log"] = log }
            if !patch.isEmpty { push(patch) }
            if let look { push(["themes": themes, "look": look]) }
        }
        watchClicksElsewhere()
        Log.write("shelf open")
        onOpenChange?(true)
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        lastMouseDown = nil
        panel?.orderOut(nil)
        Log.write("shelf close")
        onOpenChange?(false)
    }

    /// The list hangs from the icon: its top under the menu bar, its right edge near the icon, inside the screen.
    private func place(_ panel: NSPanel, size: NSSize) {
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        let area = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = anchor.midX + 44 - size.width
        x = max(area.minX + 4, min(x, area.maxX - size.width - 4))
        panel.setFrame(NSRect(x: x.rounded(), y: (anchor.minY - size.height).rounded(), width: size.width, height: size.height), display: true)
    }

    /// A press in another app (seen without any permission: only that a button went down) or in another window of
    /// this app closes the list. A press on the icon is left to the icon.
    private func watchClicksElsewhere() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            let window = event.window
            let down = event.type == .leftMouseDown ? event : nil
            MainActor.assumeIsolated {
                guard let self else { return }
                if window === self.panel {
                    if let down { self.lastMouseDown = down }
                } else if window !== self.iconWindow {
                    self.close()
                }
            }
            return event
        }
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        if !drag.isDragging { close() }
    }

    // MARK: the page

    fileprivate func handle(_ body: Any) {
        guard let msg = body as? [String: Any], let type = msg["type"] as? String else { return }
        switch type {
        case "ready":
            ready = true
            var patch: [String: Any] = ["note": note]
            if let captures { patch["captures"] = captures }
            if let log { patch["log"] = log }
            push(patch)
            if let look { push(["themes": themes, "look": look]) }
        case "shelf.size":
            guard let panel, let w = (msg["w"] as? NSNumber)?.doubleValue, let h = (msg["h"] as? NSNumber)?.doubleValue,
                  Self.sizeRange.contains(CGFloat(w)), Self.sizeRange.contains(CGFloat(h)) else { return }
            let size = NSSize(width: CGFloat(w), height: CGFloat(h))
            if size != panel.frame.size { place(panel, size: size) }
        case "shelf.close":
            close()
        case "capture.shoot":
            // The list goes away first, so it is not in the picture.
            close()
            onMessage?(msg)
        case "capture.keep", "capture.folder", "capture.open", "menu.reload", "menu.places", "menu.config", "menu.quit":
            close()
            onMessage?(msg)
        default:
            // The settings keep the list open: the user sees the HUD change behind it.
            if type.hasPrefix("capture.") || type.hasPrefix("look.") || type == "log.add" { onMessage?(msg) }
        }
    }

    /// Starts dragging `file` from the picture at `rect` (the page's box) in the list.
    func beginDrag(file: URL, rect: CGRect) {
        guard isOpen, let webView else { return }
        drag.begin(file: file, rect: rect, in: webView, event: lastMouseDown)
    }

    private func push(_ patch: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(patch), let data = try? JSONSerialization.data(withJSONObject: patch),
              let json = String(data: data, encoding: .utf8) else { return }
        webView?.evaluateJavaScript("window.hud && window.hud.update(\(json))") { _, error in
            if error != nil { Log.write("shelf js error") }
        }
    }

    private func ensurePanel(webRoot: URL) -> (NSPanel, WKWebView) {
        if let panel, let webView { return (panel, webView) }
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(root: webRoot), forURLScheme: SchemeHandler.scheme)
        config.userContentController.add(proxy, name: "hud")
        let webView = WKWebView(frame: NSRect(origin: .zero, size: Self.startSize), configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.autoresizingMask = [.width, .height]
        // An EditPanel: it takes the keyboard without activating the app (Esc closes the list) and gives the record
        // field ⌘X ⌘C ⌘V ⌘A ⌘Z, which nothing else would without a main menu.
        let panel = EditPanel(contentRect: NSRect(origin: .zero, size: Self.startSize), styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false // the page draws its own
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.level = .popUpMenu
        panel.contentView = webView
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() } // Esc when the page is not there to take it
        webView.navigationDelegate = proxy
        webView.load(URLRequest(url: URL(string: "hud://app/shelf.html")!))
        self.panel = panel
        self.webView = webView
        return (panel, webView)
    }
}
