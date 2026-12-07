import AppKit
import WebKit
import HUDCore

/// Borderless, non-activating panel that never takes the keyboard: a press on a HUD button must not move the
/// user's typing away from the app they are in. (While it could become key, every press made it key and it then
/// had to be taken off screen and put back to give the keyboard up: the HUD blinked on every press.)
private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Keep the panel exactly on the screen frame; do not slide it below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The HUD's page takes a press at once. WebKit's own answer is "no" for ordinary content: a press on a window
/// that is not key is then only used up, so a button needed two quick presses.
private final class HUDWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Avoids the retain cycle WKUserContentController has with its message handler.
private final class MessageProxy: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var target: HUDWindowController?
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.handle(message.body) }
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        MainActor.assumeIsolated { target?.webProcessEnded() }
    }
}

@MainActor
final class HUDWindowController: NSObject {
    private(set) var panel: NSPanel
    private let webView: WKWebView
    private var placement: HUDPlacement
    private var scale: Double
    /// How many desktop icons the right column starts under.
    private var icons: Int
    private let stateFile: URL
    /// Names of the folded units, as remembered in the state file.
    private(set) var folded: [String]
    /// Where the user dragged widget groups to, as remembered in the state file.
    private(set) var moved: [String: MoveStore.Offset]
    /// What the page is told about its look: the user's own themes and the look (AppController keeps both).
    private var themes: [String: Any] = [:]
    private var look: [String: Any] = [:]
    private let proxy = MessageProxy()
    private var mouseUpMonitor: Any?
    /// The last left press in the HUD panel: a file drag out of the page starts from it.
    private var lastMouseDown: NSEvent?
    private let drag = FileDrag()
    private var crashReloads = ReloadThrottle(interval: 10)
    private var pendingReload: Timer?
    private var sent = SentValues()
    private(set) var mouseTracker: MouseTracker!
    var onMessage: (([String: Any]) -> Void)?
    var onPaint: (([CGRect]) -> Void)?
    var onReady: (() -> Void)?

    /// pid of the WebKit web content process, for the CPU check: 0 until WebKit has started it, and 0 if a system
    /// update removes the private key (reading a missing key through key-value coding would crash the app).
    var webProcessID: Int32 {
        let key = "_webProcessIdentifier"
        guard webView.responds(to: NSSelectorFromString(key)) else { return 0 }
        return (webView.value(forKey: key) as? NSNumber)?.int32Value ?? 0
    }

    init(placement: HUDPlacement, webRoot: URL, scale: Double, icons: Int, stateFile: URL) {
        self.icons = icons
        self.placement = placement
        self.scale = scale
        self.stateFile = stateFile
        self.folded = FoldStore.load(from: stateFile)
        self.moved = MoveStore.load(from: stateFile)

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(root: webRoot), forURLScheme: SchemeHandler.scheme)
        let webView = HUDWebView(frame: NSRect(origin: .zero, size: placement.frame.size), configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.autoresizingMask = [.width, .height]
        self.webView = webView

        let panel = HUDPanel(contentRect: placement.frame,
                             styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isFloatingPanel = false
        // Must stay last: setting isFloatingPanel after level resets the level to 0.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.contentView = webView
        self.panel = panel

        super.init()
        mouseTracker = MouseTracker(panel: panel)
        mouseTracker.onPointer = { [weak self] point in self?.pointerMoved(to: point) }
        // Only looks: the event goes on to the page unchanged. Holds the controller weakly and is removed in close().
        mouseUpMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .rightMouseUp, .otherMouseUp]) { [weak self] event in
            let window = event.window
            let press = event.type == .leftMouseDown ? event : nil
            let left = event.type == .leftMouseUp
            MainActor.assumeIsolated {
                guard let self else { return }
                if let press {
                    if window === self.panel {
                        self.lastMouseDown = press
                        self.mouseTracker.pressBegan()
                    }
                } else {
                    if left { self.mouseTracker.pressEnded() } // another button let go does not end a left press
                    self.mouseReleased(in: window)
                }
            }
            return event
        }
        // A drag that ends leaves the keyboard with the HUD panel if the press gave it to it.
        drag.onEnd = { [weak self] _ in
            self?.mouseTracker.pressEnded() // a file drag takes the release for itself
            self?.releaseKeyIfHeld()
        }
        proxy.target = self
        config.userContentController.add(proxy, name: "hud")
        webView.navigationDelegate = proxy

        panel.setFrame(placement.frame, display: true)
        panel.orderFrontRegardless()
        Log.write("panel screen=\(placement.screenID) level=\(panel.level.rawValue)")
        load()
    }

    private func load() {
        webView.load(URLRequest(url: URL(string: "hud://app/index.html")!))
    }

    func apply(placement: HUDPlacement) {
        let changed = placement != self.placement
        self.placement = placement
        if panel.frame != placement.frame { panel.setFrame(placement.frame, display: true) }
        panel.orderFrontRegardless()
        if changed { sendEnv() }
    }

    func setScale(_ newScale: Double, icons newIcons: Int) {
        guard newScale != scale || newIcons != icons else { return }
        scale = newScale
        icons = newIcons
        sendEnv()
    }

    func send(_ patch: [String: Any]) {
        guard let json = Self.json(patch) else { return }
        call("window.hud && window.hud.update(\(json))")
    }

    /// Sends `value` under `key` unless the current page already has exactly that value.
    func sendIfChanged(_ key: String, _ value: Any) {
        guard let json = Self.json([key: value]), sent.shouldSend(key, json: json) else { return }
        call("window.hud && window.hud.update(\(json))")
    }

    private static func json(_ patch: [String: Any]) -> String? {
        guard JSONSerialization.isValidJSONObject(patch),
              let data = try? JSONSerialization.data(withJSONObject: patch, options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func call(_ js: String) {
        webView.evaluateJavaScript(js) { _, error in
            if let error { Log.write("web js error: \(error.localizedDescription)") }
        }
    }

    func reload() {
        Log.write("web reload")
        mouseTracker.hitMap = HitMap(rects: []) // the reloaded page reports its own regions
        mouseTracker.hoverMap = HitMap(rects: [])
        load()
    }

    /// The page's web process died (crash or killed by the system): the desktop would stay blank, so load the
    /// page again. A process that keeps dying gets at most one reload per 10 s; a death inside that time waits.
    fileprivate func webProcessEnded() {
        Log.write("web process ended")
        mouseTracker.hitMap = HitMap(rects: []) // nothing on the dead page takes clicks
        mouseTracker.hoverMap = HitMap(rects: [])
        guard pendingReload == nil else { return }
        let wait = crashReloads.delay(at: ProcessInfo.processInfo.systemUptime)
        guard wait > 0 else { reloadAfterCrash(); return }
        let t = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadAfterCrash() }
        }
        RunLoop.main.add(t, forMode: .common)
        pendingReload = t
    }

    private func reloadAfterCrash() {
        pendingReload = nil
        crashReloads.reloaded(at: ProcessInfo.processInfo.systemUptime)
        reload()
    }

    func close() {
        pendingReload?.invalidate()
        pendingReload = nil
        pointerTimer?.invalidate()
        pointerTimer = nil
        webView.navigationDelegate = nil
        mouseTracker.isEnabled = false
        if let mouseUpMonitor { NSEvent.removeMonitor(mouseUpMonitor) }
        mouseUpMonitor = nil
        lastMouseDown = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "hud")
        panel.orderOut(nil)
        panel.close()
    }

    fileprivate func handle(_ body: Any) {
        guard let msg = body as? [String: Any], let type = msg["type"] as? String else { return }
        if type == "ready" {
            Log.write("web ready")
            sent.reset() // a new or reloaded page has nothing yet
            sendEnv()
            send(["themes": themes]) // before the look: it may name one of them
            send(["look": look])
            send(["folds": folded])
            send(["moved": MoveStore.payload(moved)])
            onReady?()
        }
        if type == "hit" { mouseTracker.hitMap = HitMap(rects: Self.rects(from: msg)) }
        if type == "core.ack" { Log.write("msg core.ack") }
        if type == "fold" { handleFold(msg) }
        if type == "move" { handleMove(msg) }
        if type == "paint" {
            let rects = Self.rects(from: msg)
            mouseTracker.hoverMap = HitMap(rects: rects)
            onPaint?(rects)
        }
        onMessage?(msg)
        if Self.clicks.contains(type) {
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.releaseKeyIfHeld() } }
        }
    }

    /// Messages sent by a click inside the HUD that leaves nothing to type into.
    /// `carryon.edit`, `memo.quick`, `log.edit`, `memo.edit` and `capture.keep` are not: the edit panel, the input
    /// window or the keep prompt takes the keyboard and gives it back when it closes. `capture.drag` is not either: the drag does when it ends.
    private static let clicks: Set<String> = ["fold", "move", "size", "widget", "core.ack", "carryon.next", "carryon.open", "calendar.allow", "work.start", "briefing.write",
                                              "capture.shoot", "capture.folder", "capture.copy", "capture.open", "capture.trash",
                                              "capture.release"]

    private var pointerSent: CGPoint?
    private var pointerLatest: CGPoint?
    private var pointerTimer: Timer?

    /// Tells the page where the pointer is, at most about 30 times a second: the first position at once, the
    /// latest one when the wait is over. nil (the pointer left) goes at once.
    private func pointerMoved(to point: CGPoint?) {
        pointerLatest = point
        guard let point else {
            pointerTimer?.invalidate()
            pointerTimer = nil
            pointerSent = nil
            call("window.hud && window.hud.pointer && window.hud.pointer(null)")
            return
        }
        guard pointerTimer == nil else { return }
        sendPointer(point)
        let t = Timer(timeInterval: 0.033, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pointerTimer = nil
                if let latest = self.pointerLatest, latest != self.pointerSent { self.pointerMoved(to: latest) }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        pointerTimer = t
    }

    private func sendPointer(_ point: CGPoint) {
        pointerSent = point
        call("window.hud && window.hud.pointer && window.hud.pointer(\(Int(point.x.rounded())), \(Int(point.y.rounded())))")
    }

    /// Starts dragging `file` out of the page from the picture at `rect` (the page's box, from its top left).
    func beginDrag(file: URL, rect: CGRect) {
        drag.begin(file: file, rect: rect, in: webView, event: lastMouseDown)
    }

    /// How long after a button is released in the HUD the keyboard is handed back, whatever message the press sent.
    private static let releaseAfterMouseUp: TimeInterval = 0.25

    /// A press in the HUD may end without any of the messages above: dragged off before release, the right or another
    /// button, markup rebuilt under the pointer, an edit request that is refused. So every release in the HUD panel
    /// hands the keyboard back a moment later. An edit panel that opened meanwhile holds the keyboard itself, and then
    /// `releaseKeyIfHeld` does nothing.
    private func mouseReleased(in window: NSWindow?) {
        guard window === panel else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.releaseAfterMouseUp) { [weak self] in
            MainActor.assumeIsolated { self?.releaseKeyIfHeld() }
        }
    }

    /// A safety net only: the panel cannot become key (see `HUDPanel`), so this normally does nothing. If the panel
    /// ever is the key window, taking it off screen and straight back leaves no key window.
    func releaseKeyIfHeld() {
        guard panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
        Log.write("key released")
    }

    /// Remembers a widget being folded or unfolded. The log carries only the name and the new state.
    private func handleFold(_ msg: [String: Any]) {
        guard let id = msg["id"] as? String, let isFolded = msg["folded"] as? Bool, FoldStore.isName(id) else { return }
        folded = FoldStore.updating(folded, id: id, folded: isFolded)
        Log.write("fold \(id) \(isFolded)")
        do { try FoldStore.save(folded, to: stateFile) } catch { Log.write("fold save failed") }
    }

    /// Remembers where a widget group was dropped. The log carries only the group's name.
    private func handleMove(_ msg: [String: Any]) {
        guard let id = msg["id"] as? String, FoldStore.isName(id),
              let x = (msg["x"] as? NSNumber)?.doubleValue, let y = (msg["y"] as? NSNumber)?.doubleValue else { return }
        let next = MoveStore.updating(moved, id: id, x: x, y: y)
        guard next != moved else { return }
        moved = next
        Log.write("move \(id)")
        do { try MoveStore.save(moved, to: stateFile) } catch { Log.write("move save failed") }
    }

    /// The look and the user's own themes (`LookStore`): kept for a page that loads later, sent to this one.
    func setLook(_ value: [String: Any], themes ownThemes: [String: Any]) {
        if !NSDictionary(dictionary: ownThemes).isEqual(to: themes) {
            themes = ownThemes
            send(["themes": ownThemes])
        }
        look = value
        send(["look": value])
    }

    /// Every widget group goes back to its own place.
    func resetMoves() {
        Log.write("move reset count=\(moved.count)")
        moved = [:]
        do { try MoveStore.save(moved, to: stateFile) } catch { Log.write("move save failed") }
        send(["moved": MoveStore.payload(moved)])
    }

    private static func rects(from msg: [String: Any]) -> [CGRect] {
        let list = msg["rects"] as? [[String: Any]] ?? []
        return list.compactMap { d -> CGRect? in
            guard let x = (d["x"] as? NSNumber)?.doubleValue, let y = (d["y"] as? NSNumber)?.doubleValue,
                  let w = (d["w"] as? NSNumber)?.doubleValue, let h = (d["h"] as? NSNumber)?.doubleValue else { return nil }
            return CGRect(x: x, y: y, width: w, height: h)
        }
    }

    private func sendEnv() {
        send(["env": [
            "safeTop": placement.safeTop, "safeBottom": placement.safeBottom,
            "safeLeft": placement.safeLeft, "safeRight": placement.safeRight,
            "scale": scale, "iconRows": icons,
        ]])
    }
}
