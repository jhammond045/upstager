import Carbon.HIToolbox

/// System-wide hotkeys through Carbon, which needs no Accessibility permission.
final class HotKeys {
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var nextID: UInt32 = 1

    init() {
        guard !Self.installed else { return }
        Self.installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKey = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey
            )
            if let handler = HotKeys.handlers[hotKey.id] {
                DispatchQueue.main.async(execute: handler)
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    /// Returns false if another app already owns the combination.
    @discardableResult
    func register(_ shortcut: Shortcut, _ handler: @escaping () -> Void) -> Bool {
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode), shortcut.modifiers,
            EventHotKeyID(signature: OSType(0x5550_5354), id: id), // "UPST"
            GetApplicationEventTarget(), 0, &ref
        )
        guard status == noErr, let ref else {
            log("hotkey \(shortcut.spec) not available (status \(status))")
            return false
        }
        refs[id] = ref
        Self.handlers[id] = handler
        return true
    }

    func unregisterAll() {
        for (id, ref) in refs {
            UnregisterEventHotKey(ref)
            Self.handlers[id] = nil
        }
        refs = [:]
    }
}
