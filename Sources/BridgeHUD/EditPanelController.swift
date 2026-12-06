import AppKit

/// Takes the keyboard without activating the app: the user's app stays frontmost while the line is edited.
/// The input window uses it too.
final class EditPanel: NSPanel {
    /// Esc that nothing in the panel took (the menu bar list, when its page is not there to take it).
    var onCancel: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onCancel?() }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// The app has no main menu, so nothing else turns ⌘X ⌘C ⌘V ⌘A ⌘Z ⇧⌘Z into the Edit menu's actions. They go up
    /// the panel's responder chain from the field editor, as the menu items would send them; any other key goes on.
    /// One that is not valid now beeps, as a disabled menu item's shortcut does, and is not passed on either.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let action = Self.editAction(for: event) else { return super.performKeyEquivalent(with: event) }
        if !performIfValid(action) { NSSound.beep() }
        return true
    }

    /// Sends `action` to the responder in this panel's chain that would get it, but only if that responder says it
    /// is valid now, the check an Edit menu item gets before it acts. Without it ⌘C or ⌘X with nothing selected
    /// would write an empty selection to the clipboard and so empty it.
    private func performIfValid(_ action: Selector) -> Bool {
        var next = firstResponder
        while let responder = next, !responder.responds(to: action) { next = responder.nextResponder }
        guard let target = next else { return false }
        let item = NSMenuItem(title: "", action: action, keyEquivalent: "")
        let valid = (target as? NSMenuItemValidation)?.validateMenuItem(item)
            ?? (target as? NSUserInterfaceValidations)?.validateUserInterfaceItem(item) ?? true
        return valid && NSApp.sendAction(action, to: target, from: self)
    }

    private static let undo = NSSelectorFromString("undo:") // NSWindow's, not declared in the SDK headers
    private static let redo = NSSelectorFromString("redo:")

    /// Matched on the key's characters without modifiers, so it works with a Korean input source (its keys give
    /// the Latin letters while ⌘ is held) and with any keyboard layout.
    private static func editAction(for event: NSEvent) -> Selector? {
        guard event.type == .keyDown, let key = event.charactersIgnoringModifiers?.lowercased() else { return nil }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if modifiers == [.command, .shift] { return key == "z" ? redo : nil }
        guard modifiers == .command else { return nil }
        switch key {
        case "x": return #selector(NSText.cut(_:))
        case "c": return #selector(NSText.copy(_:))
        case "v": return #selector(NSText.paste(_:))
        case "a": return #selector(NSText.selectAll(_:))
        case "z": return undo
        default: return nil
        }
    }
}

/// The one-line edit field laid over the carry-on line. A plain `NSTextField`, so Korean input, selection and the
/// caret behave as in any Mac text field. It ends four ways, all in `finish(save:)`: Enter saves, Esc cancels,
/// losing the keyboard (a click on another window) saves, and the app ending it (`finishSaving()`) saves.
/// Esc is the only way the typed text is thrown away.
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

    /// `frame` is the line on the screen. `onEnd(text)` after Enter, when the panel loses the keyboard or when the app
    /// ends the edit; `onEnd(nil)` after Esc. Called exactly once.
    func open(frame: NSRect, fontSize: CGFloat, text: String, onEnd: @escaping (String?) -> Void) {
        finishSaving() // an edit still open ends before the next one starts, so its onEnd is not lost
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
    }

    /// Ends an open edit as if Enter was pressed, for the endings the app causes (screens, settings, closing the HUD,
    /// quitting). Synchronous: when it returns `onEnd` has run, so a line that is kept has been written. Nothing happens
    /// if no edit is open.
    func finishSaving() { finish(save: true) }

    /// Where every ending meets. `onEnd` is taken before anything that can call back in: `orderOut` makes the
    /// panel lose the keyboard, and `windowDidResignKey` then finds no edit open.
    private func finish(save: Bool) {
        guard let end = onEnd, let panel, let field else { return }
        onEnd = nil
        panel.makeFirstResponder(nil) // ends editing; a letter still being composed becomes part of the text
        let text = field.stringValue
        panel.orderOut(nil)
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
        // Set explicitly: left at its default, a clear window lets a click on a pixel with nothing drawn (right of
        // the text, an empty line) through to the window below, which ends the edit instead of placing the caret.
        panel.ignoresMouseEvents = false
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
