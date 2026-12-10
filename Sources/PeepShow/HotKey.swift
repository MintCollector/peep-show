import Carbon.HIToolbox

/// A system-wide shortcut through Carbon's hot key API (needs no permission).
@MainActor
final class HotKey {
    private var ref: EventHotKeyRef?
    private static var handlerInstalled = false
    private static var action: (() -> Void)?

    /// ⌃⌥⌘P.
    func register(_ action: @escaping () -> Void) {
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
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey | cmdKey), id,
                            GetApplicationEventTarget(), 0, &ref)
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
