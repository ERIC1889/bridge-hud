import Carbon.HIToolbox
import HUDCore

/// One system-wide shortcut, registered with the system's hot key service. It needs no permission: the system
/// tells the app only that this one combination was pressed, never what else is typed.
@MainActor
final class HotKey {
    /// The C callback below cannot capture anything, so the action lives here; there is one shortcut in the app.
    private static var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Replaces the shortcut. False when the system refuses the combination.
    @discardableResult
    func register(_ spec: HotKeySpec, action: @escaping () -> Void) -> Bool {
        unregister()
        HotKey.action = action
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                MainActor.assumeIsolated { HotKey.action?() } // hot key events arrive on the main thread
                return noErr
            }, 1, &type, nil, &handler)
        }
        let id = EventHotKeyID(signature: 0x4248_4844, id: 1) // 'BHHD'
        return RegisterEventHotKey(spec.keyCode, spec.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr && ref != nil
    }

    /// Whether a shortcut of the system itself (Mission Control, Spotlight …) that is switched on uses this combination.
    static func isSystemShortcut(_ spec: HotKeySpec) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains { entry in
            (entry[kHISymbolicHotKeyEnabled as String] as? Bool) == true
                && (entry[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value == spec.keyCode
                && (entry[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value == spec.modifiers
        }
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
