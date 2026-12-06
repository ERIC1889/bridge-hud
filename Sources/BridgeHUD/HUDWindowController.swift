import AppKit
import WebKit
import HUDCore

/// Borderless, non-activating panel that can still become key (WKWebView needs it).
private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    // Keep the panel exactly on the screen frame; do not slide it below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Avoids the retain cycle WKUserContentController has with its message handler.
private final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: HUDWindowController?
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.handle(message.body) }
    }
}

@MainActor
final class HUDWindowController: NSObject {
    private(set) var panel: NSPanel
    private let webView: WKWebView
    private var placement: HUDPlacement
    private var scale: Double
    private let proxy = MessageProxy()
    private(set) var mouseTracker: MouseTracker!
    var onMessage: (([String: Any]) -> Void)?
    var onPaint: (([CGRect]) -> Void)?
    var onReady: (() -> Void)?

    /// pid of the WebKit web content process (0 until WebKit has started it).
    var webProcessID: Int32 {
        (webView.value(forKey: "_webProcessIdentifier") as? NSNumber)?.int32Value ?? 0
    }

    init(placement: HUDPlacement, webRoot: URL, scale: Double) {
        self.placement = placement
        self.scale = scale

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(root: webRoot), forURLScheme: SchemeHandler.scheme)
        let webView = WKWebView(frame: NSRect(origin: .zero, size: placement.frame.size), configuration: config)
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
        proxy.target = self
        config.userContentController.add(proxy, name: "hud")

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

    func setScale(_ newScale: Double) {
        guard newScale != scale else { return }
        scale = newScale
        sendEnv()
    }

    func send(_ patch: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(patch),
              let data = try? JSONSerialization.data(withJSONObject: patch),
              let json = String(data: data, encoding: .utf8) else { return }
        call("window.hud && window.hud.update(\(json))")
    }

    func call(_ js: String) {
        webView.evaluateJavaScript(js) { _, error in
            if let error { Log.write("web js error: \(error.localizedDescription)") }
        }
    }

    func reload() {
        Log.write("web reload")
        mouseTracker.hitMap = HitMap(rects: []) // the reloaded page reports its own regions
        load()
    }

    func close() {
        mouseTracker.isEnabled = false
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "hud")
        panel.orderOut(nil)
        panel.close()
    }

    fileprivate func handle(_ body: Any) {
        guard let msg = body as? [String: Any], let type = msg["type"] as? String else { return }
        if type == "ready" {
            Log.write("web ready")
            sendEnv()
            onReady?()
        }
        if type == "hit" { mouseTracker.hitMap = HitMap(rects: Self.rects(from: msg)) }
        if type == "core.ack" { Log.write("msg core.ack") }
        if type == "paint" { onPaint?(Self.rects(from: msg)) }
        onMessage?(msg)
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
            "scale": scale,
        ]])
    }
}
