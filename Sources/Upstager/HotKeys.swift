import Carbon.HIToolbox

/// System-wide hotkeys through Carbon, which needs no Accessibility permission.
/// All of Upstager's hotkeys use Control-Option-Command.
final class HotKeys {
    static let modifierSymbols = "⌃⌥⌘"
    private static var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var nextID: UInt32 = 1

    init() {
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

    /// keyCode is a kVK_ constant. Returns false if another app already owns the combination.
    @discardableResult
    func register(keyCode: Int, _ handler: @escaping () -> Void) -> Bool {
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(keyCode), UInt32(cmdKey | optionKey | controlKey),
            EventHotKeyID(signature: OSType(0x5550_5354), id: id), // "UPST"
            GetApplicationEventTarget(), 0, &ref
        )
        guard status == noErr, let ref else {
            log("hotkey \(keyCode) not available (status \(status))")
            return false
        }
        refs.append(ref)
        Self.handlers[id] = handler
        return true
    }
}
