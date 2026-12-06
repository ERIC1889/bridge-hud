import AppKit
import HUDCore

@MainActor
final class AppController: NSObject, NSApplicationDelegate {
    var config: Config = .default
    private var statusItem: NSStatusItem?
    private let home = NSHomeDirectory()

    func start() {
        let data = try? Data(contentsOf: Paths.configFile(home: home))
        let loaded = Config.load(from: data)
        config = loaded.config
        Log.write("start pid=\(ProcessInfo.processInfo.processIdentifier)")
        if let problem = loaded.problem { Log.write("config problem: \(problem)") }
        installStatusItem(problem: loaded.problem)
    }

    private func installStatusItem(problem: String?) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.ringImage()
        let menu = NSMenu()
        if let problem {
            let note = NSMenuItem(title: problem, action: nil, keyEquivalent: "")
            note.isEnabled = false
            menu.addItem(note)
            menu.addItem(.separator())
        }
        // Wired up in Task 2.
        menu.addItem(withTitle: "HUD 다시 불러오기", action: nil, keyEquivalent: "")
        let open = NSMenuItem(title: "설정 폴더 열기", action: #selector(openConfigFolder), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let quit = NSMenuItem(title: "종료", action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
        statusItem = item
    }

    @objc private func openConfigFolder() {
        let dir = Paths.configDir(home: home)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// Broken ring with a centre dot, drawn in code; 18pt template image.
    private static func ringImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.set()
            let c = NSPoint(x: rect.midX, y: rect.midY)
            let ring = NSBezierPath()
            ring.appendArc(withCenter: c, radius: 6.5, startAngle: 30, endAngle: 330)
            ring.lineWidth = 1.6
            ring.lineCapStyle = .round
            ring.stroke()
            NSBezierPath(ovalIn: NSRect(x: c.x - 1.8, y: c.y - 1.8, width: 3.6, height: 3.6)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
