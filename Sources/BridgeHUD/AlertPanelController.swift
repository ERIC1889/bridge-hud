import AppKit
import WebKit
import HUDCore

/// A WebView that takes every click as "dismiss" and never needs the app to be active for it.
private final class AlertWebView: WKWebView {
    var onClick: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func rightMouseDown(with event: NSEvent) { onClick?() }
}

/// Never key, never main: showing or clicking it must not move keyboard focus or activate the app.
private final class AlertPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class AlertMessageProxy: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var target: AlertPanelController?
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.handle(message.body) }
    }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        MainActor.assumeIsolated { target?.pageFailed() }
    }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) {
        MainActor.assumeIsolated { target?.pageFailed() }
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        MainActor.assumeIsolated { target?.pageFailed() }
    }
}

/// The small alert above other windows. Created on first use and reused; while hidden its page is told
/// `setVisible(false)`, so it runs no timer and no ticker.
@MainActor
final class AlertPanelController {
    static let size = NSSize(width: 300, height: 88)
    private static let margin: CGFloat = 24
    private static let shownSeconds: TimeInterval = 6
    private static let fadeSeconds: TimeInterval = 0.3

    private let webRoot: URL
    private var panel: NSPanel?
    private var webView: AlertWebView?
    private let proxy = AlertMessageProxy()
    private var pageReady = false
    private var pending: AlertRequest?
    private var onDone: (() -> Void)?
    private var timer: Timer?
    private var watchdog: Timer?
    private static let readySeconds: TimeInterval = 2
    private var generation = 0

    init(webRoot: URL) { self.webRoot = webRoot }

    /// Web process id for the CPU check (0 before the first alert).
    var webProcessID: Int32 {
        (webView?.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value ?? 0
    }

    func show(_ r: AlertRequest, onDone: @escaping () -> Void) {
        self.onDone = onDone
        ensureWindow()
        if pageReady { present(r); return }
        pending = r
        watchdog?.invalidate()
        let t = Timer(timeInterval: Self.readySeconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.pageFailed() }
        }
        RunLoop.main.add(t, forMode: .common)
        watchdog = t
    }

    /// The page never became ready, failed to load or died: drop the window in whatever state it is (also between
    /// alerts), so the next alert builds a new page. An alert being shown or waiting for the page is over: tell the
    /// caller, so the queue moves on.
    fileprivate func pageFailed() {
        guard panel != nil else { return }
        Log.write("alert page failed")
        let done = onDone
        close()
        done?()
    }

    func close() {
        timer?.invalidate()
        timer = nil
        watchdog?.invalidate()
        watchdog = nil
        generation += 1
        pageReady = false
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "hud")
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
        webView = nil
        onDone = nil
        pending = nil
    }

    fileprivate func handle(_ body: Any) {
        guard let msg = body as? [String: Any], msg["type"] as? String == "ready" else { return }
        pageReady = true
        watchdog?.invalidate()
        watchdog = nil
        if let r = pending { pending = nil; present(r) }
    }

    private func ensureWindow() {
        guard panel == nil else { return }
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(root: webRoot), forURLScheme: SchemeHandler.scheme)
        let web = AlertWebView(frame: NSRect(origin: .zero, size: Self.size), configuration: config)
        web.setValue(false, forKey: "drawsBackground")
        web.autoresizingMask = [.width, .height]
        web.onClick = { [weak self] in self?.finish() }
        proxy.target = self
        web.navigationDelegate = proxy
        config.userContentController.add(proxy, name: "hud")

        let panel = AlertPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                               styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar // set after the other properties
        panel.contentView = web
        self.panel = panel
        self.webView = web
        pageReady = false
        web.load(URLRequest(url: URL(string: "hud://app/alert.html")!))
    }

    private func present(_ r: AlertRequest) {
        guard let panel, let webView else { return }
        timer?.invalidate()
        generation += 1
        let gen = generation
        panel.setFrame(frameOnPointerScreen(), display: true)
        panel.alphaValue = 1
        let core: [String: Any] = [
            "phase": r.kind.rawValue, "workingCount": 0, "since": NSNull(),
            "project": r.project ?? NSNull(), "tokensLabel": "0", "ringFraction": 1,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: ["core": core]),
           let json = String(data: data, encoding: .utf8) {
            webView.evaluateJavaScript("window.hud.update(\(json)); window.hud.setVisible(true)", completionHandler: nil)
        }
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        let t = Timer(timeInterval: Self.shownSeconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.fadeOut(generation: gen) }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func fadeOut(generation gen: Int) {
        guard gen == generation, let panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = Self.fadeSeconds
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { if self?.generation == gen { self?.finish() } }
        })
    }

    /// Hides at once, stops the page and tells the caller the alert is over.
    private func finish() {
        guard panel?.isVisible == true else { return }
        timer?.invalidate()
        timer = nil
        generation += 1
        panel?.orderOut(nil)
        webView?.evaluateJavaScript("window.hud.setVisible(false)", completionHandler: nil)
        let done = onDone
        onDone = nil
        done?()
    }

    /// Bottom right of the screen the pointer is on.
    private func frameOnPointerScreen() -> NSRect {
        let p = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let v = screen.visibleFrame
        return NSRect(x: v.maxX - Self.margin - Self.size.width, y: v.minY + Self.margin,
                      width: Self.size.width, height: Self.size.height)
    }
}
