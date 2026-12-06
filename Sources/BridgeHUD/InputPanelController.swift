import AppKit
import HUDCore

/// The dark plate of the input window (and of the keep prompt): the fill, a hairline border and the four corner
/// marks of the HUD's panels.
final class PlateView: NSView {
    private static let fill = NSColor(srgbRed: 5 / 255, green: 11 / 255, blue: 26 / 255, alpha: 0.95)
    private static let edge = NSColor(srgbRed: 150 / 255, green: 195 / 255, blue: 1, alpha: 0.3)
    private static let mark = NSColor(srgbRed: 0xD6 / 255, green: 0xEC / 255, blue: 1, alpha: 0.9)

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        Self.fill.setFill()
        bounds.fill()
        Self.edge.setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        border.lineWidth = 1
        border.stroke()
        Self.mark.setStroke()
        let arm: CGFloat = 14
        let b = bounds.insetBy(dx: 0.75, dy: 0.75)
        let marks = NSBezierPath()
        marks.lineWidth = 1.5
        for (x, y, dx, dy) in [(b.minX, b.minY, arm, arm), (b.maxX, b.minY, -arm, arm), (b.minX, b.maxY, arm, -arm), (b.maxX, b.maxY, -arm, -arm)] {
            marks.move(to: NSPoint(x: x + dx, y: y))
            marks.line(to: NSPoint(x: x, y: y))
            marks.line(to: NSPoint(x: x, y: y + dy))
        }
        marks.stroke()
    }
}

/// One kind in the top row: the kind's mark and name in a hairline box, filled when it is the chosen one.
/// The marks are the approved mockup's: an empty box for a memo (it becomes a to-do line), a triangle for a problem,
/// a diamond for a decision, a ringed check for a fix.
private final class ChipView: NSView {
    static let height: CGFloat = 24
    private static let padX: CGFloat = 10, icon: CGFloat = 11, gap: CGFloat = 5
    private static let font = InputPanelController.font(size: 12.5, light: false)

    let kind: EntryKind
    var on = false { didSet { needsDisplay = true } }

    init(kind: EntryKind) {
        self.kind = kind
        super.init(frame: .zero)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    private var label: NSAttributedString {
        NSAttributedString(string: kind.label, attributes: [
            .font: Self.font, .foregroundColor: on ? NSColor.white : InputPanelController.text.withAlphaComponent(0.85)])
    }

    var fittingWidth: CGFloat { (Self.padX + Self.icon + Self.gap + label.size().width + Self.padX).rounded(.up) }

    override func draw(_ dirtyRect: NSRect) {
        let ink = on ? NSColor.white : InputPanelController.text.withAlphaComponent(0.85)
        if on {
            InputPanelController.chipOn.setFill()
            bounds.fill()
        }
        (on ? InputPanelController.text : InputPanelController.text.withAlphaComponent(0.4)).setStroke()
        let box = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5))
        box.lineWidth = 1
        box.stroke()

        // The mark, drawn in the mockup's 12-unit box.
        let unit = Self.icon / 12
        let origin = NSPoint(x: Self.padX, y: (bounds.height - Self.icon) / 2)
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: origin.x + x * unit, y: origin.y + y * unit) }
        let mark = NSBezierPath()
        mark.lineWidth = 1.3 * unit
        mark.lineJoinStyle = .round
        mark.lineCapStyle = .round
        switch kind {
        case .memo:
            mark.appendRect(NSRect(origin: at(1.5, 1.5), size: NSSize(width: 9 * unit, height: 9 * unit)))
        case .problem:
            mark.move(to: at(6, 1.2)); mark.line(to: at(11, 10.4)); mark.line(to: at(1, 10.4)); mark.close()
        case .decision:
            mark.move(to: at(6, 0.8)); mark.line(to: at(11.2, 6)); mark.line(to: at(6, 11.2)); mark.line(to: at(0.8, 6)); mark.close()
        case .fix:
            mark.appendOval(in: NSRect(origin: at(1.1, 1.1), size: NSSize(width: 9.8 * unit, height: 9.8 * unit)))
            mark.move(to: at(3.6, 6.2)); mark.line(to: at(5.3, 7.9)); mark.line(to: at(8.5, 4.3))
        }
        ink.setStroke()
        mark.stroke()

        let text = label
        let size = text.size()
        text.draw(at: NSPoint(x: Self.padX + Self.icon + Self.gap, y: ((bounds.height - size.height) / 2).rounded()))
    }
}

/// The input window: one line, typed over whatever app is in front, saved as a quick memo or as a record of a
/// project. It is called up by the shortcut or by a HUD button, so it takes the keyboard when it appears, without
/// activating this app; closing it gives the keyboard back to the window that had it.
/// Enter saves, Esc closes and throws the line away, Tab changes the kind, ⌥Tab the project. Losing the keyboard
/// (a click elsewhere) closes it and keeps the line for the next time.
@MainActor
final class InputPanelController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private static let size = NSSize(width: 640, height: 132)
    private static let pad: CGFloat = 21
    private static let top: CGFloat = 17, fieldTop: CGFloat = 55, keysTop: CGFloat = 101
    static let text = NSColor(srgbRed: 214 / 255, green: 236 / 255, blue: 1, alpha: 1)
    static let caret = NSColor(srgbRed: 0x4D / 255, green: 0xFF / 255, blue: 0xD2 / 255, alpha: 1)
    fileprivate static let chipOn = NSColor(srgbRed: 90 / 255, green: 162 / 255, blue: 1, alpha: 0.3)
    private static let savedNote = "저장하지 못했습니다"

    /// Saves one line: the kind, the cleaned text and the project it belongs to (nil for a memo). True when kept.
    var onSave: ((EntryKind, String, String?) -> Bool)?
    /// Called after the window went away, however it ended.
    var onClose: (() -> Void)?

    private var panel: NSPanel?
    private var field: NSTextField?
    private var chips: [EntryKind: ChipView] = [:]
    private var divider: NSView?
    private var projectLabel: NSTextField?
    private var keysLabel: NSTextField?
    private var kinds: [EntryKind] = [.memo]
    private var kind: EntryKind = .memo
    /// The kind the shortcut opens with: the last one a line was saved as.
    private var lastKind: EntryKind?
    /// The record kind to open with from the Log's "기록하기": the last one saved, a problem when that was a memo.
    var recordKind: EntryKind { lastKind.flatMap { $0 == .memo ? nil : $0 } ?? .problem }
    private var projects: [String] = []
    private var project: String?
    private var open = false

    var isOpen: Bool { open }

    /// Builds the window ahead of the first call, so it appears at once.
    func prepare() { _ = ensurePanel() }

    /// The shortcut: opens the window, or closes it when it is open (the line stays for the next time).
    func toggle(projects: [String], current: String?) {
        if open { close(keepText: true) } else { show(kind: nil, projects: projects, current: current) }
    }

    /// `kind` nil: the last kind used; a record kind when there are projects, else memo. A line kept from the last
    /// time comes back under the kind and the project it was typed for, not under those of another save since.
    func show(kind requested: EntryKind?, projects: [String], current: String?) {
        let (panel, field) = ensurePanel()
        let draft = !field.stringValue.isEmpty
        self.projects = projects
        project = [draft ? project : nil, current].compactMap { $0 }.first { projects.contains($0) } ?? projects.first
        kinds = projects.isEmpty ? [.memo] : EntryKind.allCases
        let wanted = requested ?? (draft ? kind : nil) ?? lastKind ?? (projects.isEmpty ? .memo : .problem)
        kind = kinds.contains(wanted) ? wanted : .memo
        refresh(note: nil)
        panel.setFrame(Self.frame(size: Self.size), display: true)
        let wasOpen = open
        open = true
        panel.makeKeyAndOrderFront(nil)
        focus(field, in: panel)
        if !wasOpen { Log.write("input open") }
    }

    /// The caret goes to the end of what is there; a field that becomes first responder selects everything.
    private func focus(_ field: NSTextField, in panel: NSPanel) {
        panel.makeFirstResponder(field)
        guard let editor = field.currentEditor() as? NSTextView else { return }
        editor.insertionPointColor = Self.caret
        editor.selectedRange = NSRange(location: field.stringValue.utf16.count, length: 0)
    }

    /// Ends without saving, for the endings the app causes.
    func close() { close(keepText: true) }

    /// `open` is cleared before `orderOut`: that makes the panel lose the keyboard, and `windowDidResignKey` then
    /// finds nothing open.
    private func close(keepText: Bool) {
        guard open, let panel, let field else { return }
        open = false
        panel.makeFirstResponder(nil) // a letter still being composed becomes part of the text
        if !keepText { field.stringValue = "" }
        panel.orderOut(nil)
        Log.write("input close")
        onClose?()
    }

    private func save() {
        guard open, let panel, let field else { return }
        panel.makeFirstResponder(nil)
        let text = EntryText.clean(field.stringValue)
        guard !text.isEmpty else {
            close(keepText: false)
            return
        }
        if onSave?(kind, text, kind == .memo ? nil : project) == true {
            lastKind = kind
            close(keepText: false)
        } else {
            NSSound.beep()
            refresh(note: Self.savedNote)
            focus(field, in: panel)
        }
    }

    // MARK: NSTextFieldDelegate

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): save()
        case #selector(NSResponder.cancelOperation(_:)): close(keepText: false)
        case #selector(NSResponder.insertTab(_:)): step(kind: 1)
        case #selector(NSResponder.insertBacktab(_:)): step(kind: -1)
        case #selector(NSResponder.insertTabIgnoringFieldEditor(_:)): stepProject()
        default: return false
        }
        return true
    }

    /// A pasted line break or tab becomes a space, and the line ends at `EntryText.maxLength`: what is saved is what
    /// the field shows. Not while a Korean letter is still being composed.
    func controlTextDidChange(_ notification: Notification) {
        guard let field, let editor = field.currentEditor() as? NSTextView, !editor.hasMarkedText() else { return }
        let text = field.stringValue
        var flat = String(text.map { $0.isNewline || $0 == "\t" ? " " : $0 })
        if flat.count > EntryText.maxLength {
            flat = String(flat.prefix(EntryText.maxLength))
            NSSound.beep()
        }
        guard flat != text else { return }
        let caret = min(editor.selectedRange.location, flat.utf16.count)
        field.stringValue = flat
        editor.selectedRange = NSRange(location: caret, length: 0)
    }

    private func step(kind by: Int) {
        kind = kind.moved(by: by, in: kinds)
        refresh(note: nil)
    }

    private func stepProject() {
        guard kind != .memo, projects.count >= 2, let now = project, let i = projects.firstIndex(of: now) else { return }
        project = projects[(i + 1) % projects.count]
        refresh(note: nil)
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) { close(keepText: true) }

    // MARK: drawing

    /// Top centre of the screen the pointer is on: where the user is working.
    static func frame(size: NSSize) -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSRect(x: (area.midX - size.width / 2).rounded(), y: (area.maxY - area.height * 0.18 - size.height).rounded(),
                      width: size.width, height: size.height)
    }

    private func refresh(note: String?) {
        var x = Self.pad
        for k in EntryKind.allCases {
            guard let chip = chips[k] else { continue }
            chip.isHidden = !kinds.contains(k)
            guard !chip.isHidden else { continue }
            chip.on = k == kind
            let width = chip.fittingWidth
            chip.frame = NSRect(x: x, y: Self.top, width: width, height: ChipView.height)
            x += width + 8
            if k == .memo, kinds.count > 1 {
                divider?.frame = NSRect(x: x + 3, y: Self.top + 3, width: 1, height: ChipView.height - 6)
                x += 15
            }
        }
        divider?.isHidden = kinds.count < 2
        if let projectLabel {
            let name = kind == .memo ? "Notion" : (project ?? "")
            projectLabel.stringValue = name + (kind != .memo && projects.count >= 2 ? " ▾" : "")
            projectLabel.frame = NSRect(x: x + 8, y: Self.top + 3, width: Self.size.width - Self.pad - x - 8, height: 18)
        }
        keysLabel?.attributedStringValue = Self.keys(note: note, canSwitchKind: kinds.count > 1,
                                                     canSwitchProject: kind != .memo && projects.count >= 2)
    }

    private static func keys(note: String?, canSwitchKind: Bool, canSwitchProject: Bool) -> NSAttributedString {
        var parts = [("⏎", "저장")]
        if canSwitchKind { parts.append(("tab", "종류 바꾸기")) }
        if canSwitchProject { parts.append(("⌥tab", "프로젝트")) }
        parts.append(("esc", "닫기"))
        let out = NSMutableAttributedString()
        let small = font(size: 11.5, light: false)
        for (key, what) in parts {
            out.append(NSAttributedString(string: key + " ", attributes: [.font: small, .foregroundColor: text.withAlphaComponent(0.9)]))
            out.append(NSAttributedString(string: what + "      ", attributes: [.font: small, .foregroundColor: text.withAlphaComponent(0.62)]))
        }
        if let note {
            out.append(NSAttributedString(string: note, attributes: [.font: small, .foregroundColor: caret]))
        }
        return out
    }

    private func ensurePanel() -> (NSPanel, NSTextField) {
        if let panel, let field { return (panel, field) }
        let plate = PlateView(frame: NSRect(origin: .zero, size: Self.size))

        for k in EntryKind.allCases {
            let chip = ChipView(kind: k)
            plate.addSubview(chip)
            chips[k] = chip
        }
        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = Self.text.withAlphaComponent(0.35).cgColor
        plate.addSubview(divider)
        self.divider = divider

        let projectLabel = NSTextField(labelWithString: "")
        projectLabel.font = Self.font(size: 13, light: false)
        projectLabel.textColor = Self.text.withAlphaComponent(0.85)
        projectLabel.alignment = .right
        projectLabel.lineBreakMode = .byTruncatingTail
        plate.addSubview(projectLabel)
        self.projectLabel = projectLabel

        let field = NSTextField(string: "")
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = .white
        field.font = Self.font(size: 24, light: true)
        // Not `usesSingleLineMode`: with it the resting text (and the placeholder) is drawn 11 points above the text
        // being typed. One line is kept by the cell not wrapping and by `controlTextDidChange` below.
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.placeholderAttributedString = NSAttributedString(string: "한 줄 적고 ⏎", attributes: [
            .font: Self.font(size: 24, light: true), .foregroundColor: Self.text.withAlphaComponent(0.35)])
        field.frame = NSRect(x: Self.pad - 2, y: Self.fieldTop, width: Self.size.width - 2 * Self.pad + 4, height: 34)
        field.delegate = self
        plate.addSubview(field)

        let keysLabel = NSTextField(labelWithString: "")
        keysLabel.frame = NSRect(x: Self.pad, y: Self.keysTop, width: Self.size.width - 2 * Self.pad, height: 16)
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
        panel.level = .statusBar // above every app's windows, full-screen ones too
        panel.contentView = plate
        panel.delegate = self
        self.panel = panel
        self.field = field
        return (panel, field)
    }

    /// The HUD's type: Avenir Next Condensed with Apple SD Gothic Neo for Korean; the system font if neither is there.
    static func font(size: CGFloat, light: Bool) -> NSFont {
        let korean = light ? "AppleSDGothicNeo-Light" : "AppleSDGothicNeo-Regular"
        guard let latin = NSFont(name: light ? "AvenirNextCondensed-UltraLight" : "AvenirNextCondensed-Regular", size: size) else {
            return NSFont(name: korean, size: size) ?? .systemFont(ofSize: size)
        }
        let cascade = latin.fontDescriptor.addingAttributes([.cascadeList: [NSFontDescriptor(name: korean, size: size)]])
        return NSFont(descriptor: cascade, size: size) ?? latin
    }
}
