import AppKit
import HUDCore

/// Asks for a name and a project when a capture is kept. Both can be skipped: Enter alone keeps the capture as it
/// is. Tab goes through "no project" and the registered projects; Esc, or a click elsewhere, keeps nothing.
/// The user called it with "보관", so it takes the keyboard without activating the app, like the input window.
@MainActor
final class KeepPanelController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private static let size = NSSize(width: 520, height: 124)
    private static let pad: CGFloat = 21
    private static let noProject = "프로젝트 없음"

    /// Called after the prompt went away, however it ended.
    var onClose: (() -> Void)?

    private var panel: NSPanel?
    private var field: NSTextField?
    private var projectLabel: NSTextField?
    private var keysLabel: NSTextField?
    private var projects: [String] = []
    private var project: String?
    private var done: ((String?, String?) -> Void)?
    private var open = false

    var isOpen: Bool { open }

    /// `done` gets the typed name (nil when nothing was typed) and the chosen project (nil for none), once, and only
    /// when the capture is to be kept.
    func show(projects: [String], done: @escaping (_ name: String?, _ project: String?) -> Void) {
        if open { finish(keep: false) }
        let (panel, field) = ensurePanel()
        self.projects = projects
        self.done = done
        project = nil
        field.stringValue = ""
        refresh()
        panel.setFrame(InputPanelController.frame(size: Self.size), display: true)
        open = true
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        (field.currentEditor() as? NSTextView)?.insertionPointColor = InputPanelController.caret
        Log.write("keep prompt open")
    }

    /// Ends without keeping, for the endings the app causes.
    func close() { finish(keep: false) }

    /// `open` is cleared before `orderOut`, which makes the panel lose the keyboard: `windowDidResignKey` then finds
    /// nothing open.
    private func finish(keep: Bool) {
        guard open, let panel, let field else { return }
        open = false
        panel.makeFirstResponder(nil) // a letter still being composed becomes part of the name
        let name = CaptureRules.cleanName(field.stringValue)
        let handler = done
        done = nil
        panel.orderOut(nil)
        Log.write(keep ? "keep prompt done" : "keep prompt cancel")
        if keep { handler?(name.isEmpty ? nil : name, project) }
        onClose?()
    }

    // MARK: NSTextFieldDelegate

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finish(keep: true)
        case #selector(NSResponder.cancelOperation(_:)): finish(keep: false)
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertTabIgnoringFieldEditor(_:)): step(1)
        case #selector(NSResponder.insertBacktab(_:)): step(-1)
        default: return false
        }
        return true
    }

    /// A pasted line break becomes a space and the name ends at `CaptureRules.maxNameLength`.
    func controlTextDidChange(_ notification: Notification) {
        guard let field, let editor = field.currentEditor() as? NSTextView, !editor.hasMarkedText() else { return }
        let text = field.stringValue
        var flat = String(text.map { $0.isNewline || $0 == "\t" ? " " : $0 })
        if flat.count > CaptureRules.maxNameLength {
            flat = String(flat.prefix(CaptureRules.maxNameLength))
            NSSound.beep()
        }
        guard flat != text else { return }
        let caret = min(editor.selectedRange.location, flat.utf16.count)
        field.stringValue = flat
        editor.selectedRange = NSRange(location: caret, length: 0)
    }

    /// No project, then each project in turn, then no project again.
    private func step(_ by: Int) {
        guard !projects.isEmpty else { return }
        let places: [String?] = [nil] + projects.map { Optional($0) }
        let i = places.firstIndex(of: project) ?? 0
        project = places[((i + by) % places.count + places.count) % places.count]
        refresh()
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) { finish(keep: false) }

    // MARK: drawing

    private func refresh() {
        projectLabel?.stringValue = (project ?? Self.noProject) + (projects.isEmpty ? "" : " ▾")
        var parts = [("⏎", "보관")]
        if !projects.isEmpty { parts.append(("tab", "프로젝트")) }
        parts.append(("esc", "취소"))
        let out = NSMutableAttributedString()
        let small = InputPanelController.font(size: 11.5, light: false)
        for (key, what) in parts {
            out.append(NSAttributedString(string: key + " ", attributes: [.font: small, .foregroundColor: InputPanelController.text.withAlphaComponent(0.9)]))
            out.append(NSAttributedString(string: what + "      ", attributes: [.font: small, .foregroundColor: InputPanelController.text.withAlphaComponent(0.62)]))
        }
        keysLabel?.attributedStringValue = out
    }

    private func ensurePanel() -> (NSPanel, NSTextField) {
        if let panel, let field { return (panel, field) }
        let plate = PlateView(frame: NSRect(origin: .zero, size: Self.size))
        let width = Self.size.width - 2 * Self.pad

        let title = NSTextField(labelWithString: "캡처 보관")
        title.font = InputPanelController.font(size: 12.5, light: false)
        title.textColor = InputPanelController.text.withAlphaComponent(0.85)
        title.frame = NSRect(x: Self.pad, y: 17, width: width / 2, height: 18)
        plate.addSubview(title)

        let projectLabel = NSTextField(labelWithString: "")
        projectLabel.font = InputPanelController.font(size: 13, light: false)
        projectLabel.textColor = InputPanelController.text.withAlphaComponent(0.85)
        projectLabel.alignment = .right
        projectLabel.lineBreakMode = .byTruncatingTail
        projectLabel.frame = NSRect(x: Self.pad + width / 2, y: 17, width: width / 2, height: 18)
        plate.addSubview(projectLabel)
        self.projectLabel = projectLabel

        let field = NSTextField(string: "")
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = .white
        field.font = InputPanelController.font(size: 22, light: true)
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.placeholderAttributedString = NSAttributedString(string: "이름 (비워 두면 그대로)", attributes: [
            .font: InputPanelController.font(size: 22, light: true), .foregroundColor: InputPanelController.text.withAlphaComponent(0.35)])
        field.frame = NSRect(x: Self.pad - 2, y: 48, width: width + 4, height: 32)
        field.delegate = self
        plate.addSubview(field)

        let keysLabel = NSTextField(labelWithString: "")
        keysLabel.frame = NSRect(x: Self.pad, y: 93, width: width, height: 16)
        plate.addSubview(keysLabel)
        self.keysLabel = keysLabel

        let panel = EditPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.ignoresMouseEvents = false
        panel.level = .statusBar
        panel.contentView = plate
        panel.delegate = self
        self.panel = panel
        self.field = field
        return (panel, field)
    }
}
