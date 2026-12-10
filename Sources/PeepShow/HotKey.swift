import AppKit
import Carbon.HIToolbox
import PeepShowCore

/// A system-wide shortcut through Carbon's hot key API (needs no permission).
@MainActor
final class HotKey {
    private var ref: EventHotKeyRef?
    private static var handlerInstalled = false
    private static var action: (() -> Void)?

    /// Returns false when macOS refuses it, usually because another app already has it.
    @discardableResult
    func register(_ shortcut: Shortcut, _ action: @escaping () -> Void) -> Bool {
        unregister()
        Self.action = action
        if !Self.handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { HotKey.action?() } }
                return noErr
            }, 1, &spec, nil, nil)
            Self.handlerInstalled = true
        }
        let id = EventHotKeyID(signature: OSType(0x5053_484B), id: 1) // "PSHK"
        return RegisterEventHotKey(shortcut.keyCode, Self.carbonFlags(shortcut.modifiers), id,
                                   GetApplicationEventTarget(), 0, &ref) == noErr
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    private static func carbonFlags(_ m: Shortcut.Modifiers) -> UInt32 {
        var flags = 0
        if m.contains(.control) { flags |= controlKey }
        if m.contains(.option) { flags |= optionKey }
        if m.contains(.shift) { flags |= shiftKey }
        if m.contains(.command) { flags |= cmdKey }
        return UInt32(flags)
    }
}

extension Shortcut {
    /// The shortcut a key press makes, or nil for a modifier key on its own.
    init?(event: NSEvent) {
        let flags = event.modifierFlags
        var m: Modifiers = []
        if flags.contains(.control) { m.insert(.control) }
        if flags.contains(.option) { m.insert(.option) }
        if flags.contains(.shift) { m.insert(.shift) }
        if flags.contains(.command) { m.insert(.command) }
        let code = Int(event.keyCode)
        let named: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        guard let key = named[code] ?? event.charactersIgnoringModifiers?.uppercased(), !key.isEmpty else { return nil }
        self.init(keyCode: UInt32(code), modifiers: m, key: key)
    }
}
