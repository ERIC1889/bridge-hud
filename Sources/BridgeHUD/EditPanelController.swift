import AppKit

/// Takes the keyboard without activating the app: the user's app stays frontmost while the line is edited.
private final class EditPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// The one-line edit field laid over the carry-on line. A plain `NSTextField`, so Korean input, selection and the
/// caret behave as in any Mac text field. It ends three ways, all in `finish(save:)`: Enter saves, Esc cancels,
/// losing the keyboard (a click on another window) saves.
@MainActor
final class EditPanelController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    /// The text field draws its text this far inside its edges; the panel is wider by as much on each side,
    /// so the first letter starts where the HUD's line does.
    private static let fieldInset: CGFloat = 2
    private static let caretColor = NSColor(srgbRed: 0x4D / 255, green: 0xFF / 255, blue: 0xD2 / 255, alpha: 1)
    private static let glowColor = NSColor(srgbRed: 50 / 255, green: 130 / 255, blue: 1, alpha: 0.85)

    private var panel: NSPanel?
    private var field: NSTextField?
    private var onEnd: ((String?) -> Void)?

    var isOpen: Bool { onEnd != nil }

    /// `frame` is the line on the screen. `onEnd(text)` after Enter or when the panel loses the keyboard;
    /// `onEnd(nil)` after Esc. Called exactly once.
    func open(frame: NSRect, fontSize: CGFloat, text: String, onEnd: @escaping (String?) -> Void) {
        cancel() // an edit still open ends before the next one starts, so its onEnd is not lost
        let (panel, field) = ensurePanel()
        self.onEnd = onEnd
        field.font = Self.font(size: fontSize)
        let glow = NSShadow()
        glow.shadowColor = Self.glowColor
        glow.shadowOffset = .zero
        glow.shadowBlurRadius = fontSize / 4
        field.shadow = glow
        field.stringValue = text
        panel.setFrame(frame.insetBy(dx: -Self.fieldInset, dy: 0), display: false)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
        if let editor = field.currentEditor() as? NSTextView {
            editor.insertionPointColor = Self.caretColor
            editor.selectAll(nil)
        }
        Log.write("carryon edit open")
    }

    /// Ends an open edit as if Esc was pressed.
    func cancel() { finish(save: false) }

    /// Where every ending meets. `onEnd` is taken before anything that can call back in: `orderOut` makes the
    /// panel lose the keyboard, and `windowDidResignKey` then finds no edit open.
    private func finish(save: Bool) {
        guard let end = onEnd, let panel, let field else { return }
        onEnd = nil
        panel.makeFirstResponder(nil) // ends editing; a letter still being composed becomes part of the text
        let text = field.stringValue
        panel.orderOut(nil)
        Log.write(save ? "carryon edit commit" : "carryon edit cancel")
        end(save ? text : nil)
    }

    // MARK: NSTextFieldDelegate

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): finish(save: true); return true
        case #selector(NSResponder.cancelOperation(_:)): finish(save: false); return true
        // Tab would end editing and leave the panel holding the keyboard with nothing to type into.
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)): return true
        default: return false
        }
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) { finish(save: true) }

    // MARK: building

    private func ensurePanel() -> (NSPanel, NSTextField) {
        if let panel, let field { return (panel, field) }
        let field = NSTextField(string: "")
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.textColor = .white
        field.usesSingleLineMode = true
        field.maximumNumberOfLines = 1
        field.cell?.wraps = false
        field.cell?.isScrollable = true // a line longer than the field slides sideways
        field.delegate = self

        let panel = EditPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.level = .floating // set after the other properties
        panel.contentView = field
        panel.delegate = self
        self.panel = panel
        self.field = field
        return (panel, field)
    }

    /// The HUD's line: Avenir Next Condensed, Apple SD Gothic Neo for Korean; the system font if neither is there.
    private static func font(size: CGFloat) -> NSFont {
        let korean = "AppleSDGothicNeo-Light"
        guard let latin = NSFont(name: "AvenirNextCondensed-UltraLight", size: size) else {
            return NSFont(name: korean, size: size) ?? .systemFont(ofSize: size)
        }
        let cascade = latin.fontDescriptor.addingAttributes([.cascadeList: [NSFontDescriptor(name: korean, size: size)]])
        return NSFont(descriptor: cascade, size: size) ?? latin
    }
}
