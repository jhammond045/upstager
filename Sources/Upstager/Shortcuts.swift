import AppKit
import Carbon.HIToolbox

/// A key plus modifiers, as Carbon hotkeys understand it.
struct Shortcut: Equatable, Hashable {
    var keyCode: Int
    /// Carbon modifier bits: cmdKey, optionKey, controlKey, shiftKey.
    var modifiers: UInt32

    static let defaultModifiers = UInt32(cmdKey | optionKey | controlKey)

    private static let modifierOrder: [(UInt32, String, String, String)] = [
        (UInt32(controlKey), "⌃", "ctrl", "Control"),
        (UInt32(optionKey), "⌥", "opt", "Option"),
        (UInt32(shiftKey), "⇧", "shift", "Shift"),
        (UInt32(cmdKey), "⌘", "cmd", "Command"),
    ]

    private var key: KeyName? { KeyName.byCode[keyCode] }

    /// Keycaps, in macOS order: ["⌃", "⌥", "⌘", "W"].
    var parts: [String] {
        Self.modifierOrder.filter { modifiers & $0.0 != 0 }.map(\.1) + [key?.display ?? "?"]
    }

    /// "⌃⌥⌘W"
    var display: String { parts.joined() }

    /// "Control Option Command W", for VoiceOver.
    var spoken: String {
        (Self.modifierOrder.filter { modifiers & $0.0 != 0 }.map(\.3) + [key?.spoken ?? "unknown key"]).joined(separator: " ")
    }

    /// "ctrl+opt+cmd+w": how scripts and agents write shortcuts.
    var spec: String {
        (Self.modifierOrder.filter { modifiers & $0.0 != 0 }.map(\.2) + [key?.name ?? "\(keyCode)"]).joined(separator: "+")
    }

    /// Parses "ctrl+opt+cmd+w" (also control, option, alt, command, ⌃⌥⇧⌘). nil if invalid.
    init?(spec: String) {
        var mods: UInt32 = 0
        var keyPart: String?
        for raw in spec.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch raw {
            case "ctrl", "control", "⌃": mods |= UInt32(controlKey)
            case "opt", "option", "alt", "⌥": mods |= UInt32(optionKey)
            case "shift", "⇧": mods |= UInt32(shiftKey)
            case "cmd", "command", "⌘": mods |= UInt32(cmdKey)
            default:
                guard keyPart == nil else { return nil }
                keyPart = raw
            }
        }
        guard let keyPart, let key = KeyName.byName[keyPart] else { return nil }
        self.init(keyCode: key.code, modifiers: mods)
        guard isUsable else { return nil }
    }

    init(keyCode: Int, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// From a key event in the recorder.
    init?(event: NSEvent) {
        guard KeyName.byCode[Int(event.keyCode)] != nil else { return nil }
        var mods: UInt32 = 0
        let flags = event.modifierFlags
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        self.init(keyCode: Int(event.keyCode), modifiers: mods)
        guard isUsable else { return nil }
    }

    /// A system-wide shortcut needs Control, Option or Command, except on function keys;
    /// otherwise it would steal ordinary typing.
    var isUsable: Bool {
        guard let key else { return false }
        let strong = UInt32(cmdKey | optionKey | controlKey)
        return modifiers & strong != 0 || key.isFunctionKey
    }

    /// For NSMenuItem.keyEquivalent, so menus show the shortcut.
    var menuKeyEquivalent: (String, NSEvent.ModifierFlags)? {
        guard let key, let equivalent = key.menuKey else { return nil }
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return (equivalent, flags)
    }
}

/// The keys a shortcut may use, with their names in specs, on keycaps and for VoiceOver.
struct KeyName {
    let name: String
    let code: Int
    let display: String
    let spoken: String
    let menuKey: String?
    var isFunctionKey: Bool { name.hasPrefix("f") && name.count > 1 && Int(name.dropFirst()) != nil }

    static let all: [KeyName] = {
        var keys: [KeyName] = []
        let letters: [(String, Int)] = [
            ("a", kVK_ANSI_A), ("b", kVK_ANSI_B), ("c", kVK_ANSI_C), ("d", kVK_ANSI_D), ("e", kVK_ANSI_E),
            ("f", kVK_ANSI_F), ("g", kVK_ANSI_G), ("h", kVK_ANSI_H), ("i", kVK_ANSI_I), ("j", kVK_ANSI_J),
            ("k", kVK_ANSI_K), ("l", kVK_ANSI_L), ("m", kVK_ANSI_M), ("n", kVK_ANSI_N), ("o", kVK_ANSI_O),
            ("p", kVK_ANSI_P), ("q", kVK_ANSI_Q), ("r", kVK_ANSI_R), ("s", kVK_ANSI_S), ("t", kVK_ANSI_T),
            ("u", kVK_ANSI_U), ("v", kVK_ANSI_V), ("w", kVK_ANSI_W), ("x", kVK_ANSI_X), ("y", kVK_ANSI_Y),
            ("z", kVK_ANSI_Z),
            ("0", kVK_ANSI_0), ("1", kVK_ANSI_1), ("2", kVK_ANSI_2), ("3", kVK_ANSI_3), ("4", kVK_ANSI_4),
            ("5", kVK_ANSI_5), ("6", kVK_ANSI_6), ("7", kVK_ANSI_7), ("8", kVK_ANSI_8), ("9", kVK_ANSI_9),
        ]
        for (n, c) in letters { keys.append(KeyName(name: n, code: c, display: n.uppercased(), spoken: n.uppercased(), menuKey: n)) }
        let punctuation: [(String, Int, String)] = [
            ("-", kVK_ANSI_Minus, "minus"), ("=", kVK_ANSI_Equal, "equals"), ("[", kVK_ANSI_LeftBracket, "left bracket"),
            ("]", kVK_ANSI_RightBracket, "right bracket"), (";", kVK_ANSI_Semicolon, "semicolon"),
            ("'", kVK_ANSI_Quote, "quote"), (",", kVK_ANSI_Comma, "comma"), (".", kVK_ANSI_Period, "period"),
            ("/", kVK_ANSI_Slash, "slash"), ("\\", kVK_ANSI_Backslash, "backslash"), ("`", kVK_ANSI_Grave, "grave"),
        ]
        for (n, c, s) in punctuation { keys.append(KeyName(name: n, code: c, display: n, spoken: s, menuKey: n)) }
        let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                     kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        for (i, c) in fKeys.enumerated() {
            let menu = String(Character(UnicodeScalar(NSF1FunctionKey + i)!))
            keys.append(KeyName(name: "f\(i + 1)", code: c, display: "F\(i + 1)", spoken: "F\(i + 1)", menuKey: menu))
        }
        func fn(_ v: Int) -> String { String(Character(UnicodeScalar(v)!)) }
        keys += [
            KeyName(name: "space", code: kVK_Space, display: "Space", spoken: "Space", menuKey: " "),
            KeyName(name: "return", code: kVK_Return, display: "↩", spoken: "Return", menuKey: "\r"),
            KeyName(name: "tab", code: kVK_Tab, display: "⇥", spoken: "Tab", menuKey: "\t"),
            KeyName(name: "delete", code: kVK_Delete, display: "⌫", spoken: "Delete", menuKey: "\u{8}"),
            KeyName(name: "escape", code: kVK_Escape, display: "⎋", spoken: "Escape", menuKey: "\u{1b}"),
            KeyName(name: "left", code: kVK_LeftArrow, display: "←", spoken: "Left Arrow", menuKey: fn(NSLeftArrowFunctionKey)),
            KeyName(name: "right", code: kVK_RightArrow, display: "→", spoken: "Right Arrow", menuKey: fn(NSRightArrowFunctionKey)),
            KeyName(name: "up", code: kVK_UpArrow, display: "↑", spoken: "Up Arrow", menuKey: fn(NSUpArrowFunctionKey)),
            KeyName(name: "down", code: kVK_DownArrow, display: "↓", spoken: "Down Arrow", menuKey: fn(NSDownArrowFunctionKey)),
            KeyName(name: "home", code: kVK_Home, display: "↖", spoken: "Home", menuKey: fn(NSHomeFunctionKey)),
            KeyName(name: "end", code: kVK_End, display: "↘", spoken: "End", menuKey: fn(NSEndFunctionKey)),
            KeyName(name: "pageup", code: kVK_PageUp, display: "⇞", spoken: "Page Up", menuKey: fn(NSPageUpFunctionKey)),
            KeyName(name: "pagedown", code: kVK_PageDown, display: "⇟", spoken: "Page Down", menuKey: fn(NSPageDownFunctionKey)),
        ]
        return keys
    }()

    static let byCode: [Int: KeyName] = Dictionary(all.map { ($0.code, $0) }, uniquingKeysWith: { a, _ in a })
    static let byName: [String: KeyName] = Dictionary(all.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
}

/// Everything a shortcut can do.
enum ShortcutAction: String, CaseIterable {
    case toggleHidden, hide, pin, toggleWindow, toggleApp, preview, stage, settings

    var title: String {
        switch self {
        case .toggleHidden: return "Hide or Reveal Stage"
        case .hide: return "Hide Stage (Never Reveals)"
        case .pin: return "Pin or Unpin Live Window"
        case .toggleWindow: return "Allow or Block Focused Window"
        case .toggleApp: return "Always Allow Focused App"
        case .preview: return "Show or Hide Preview"
        case .stage: return "Turn Stage On or Off"
        case .settings: return "Open Settings"
        }
    }

    var defaultShortcut: Shortcut? {
        let code: Int
        switch self {
        case .toggleHidden: code = kVK_ANSI_C
        case .hide: code = kVK_ANSI_H
        case .pin: code = kVK_ANSI_P
        case .toggleWindow: code = kVK_ANSI_W
        case .toggleApp: code = kVK_ANSI_A
        case .preview: code = kVK_ANSI_V
        case .stage, .settings: return nil
        }
        return Shortcut(keyCode: code, modifiers: Shortcut.defaultModifiers)
    }
}

/// A button that records a shortcut: click, then press the keys. Delete clears it, Escape
/// cancels.
@MainActor
final class ShortcutRecorder: NSButton {
    var shortcut: Shortcut? { didSet { updateTitle() } }
    /// Return an error message to refuse the shortcut (e.g. already used).
    var onChange: ((Shortcut?) -> String?)?
    /// Upstager's own hotkeys must be off while recording, or they'd swallow the keys.
    var onRecording: ((Bool) -> Void)?
    var onProblem: ((String?) -> Void)?
    private var monitor: Any?
    private(set) var isRecording = false

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(clicked)
        font = .systemFont(ofSize: 13, weight: .medium)
        widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true
        updateTitle()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func clicked() {
        isRecording ? stop() : start()
    }

    private func start() {
        isRecording = true
        title = "Type Shortcut…"
        onProblem?(nil)
        onRecording?(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self else { return event }
            return MainActor.assumeIsolated { self.handle(event) }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(windowResigned),
                                               name: NSWindow.didResignKeyNotification, object: window)
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
        updateTitle()
        onRecording?(false)
    }

    @objc private func windowResigned() { stop() }

    private func handle(_ event: NSEvent) -> NSEvent? {
        let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.type == .flagsChanged {
            let live = [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
                .filter { mods.contains($0.0) }.map(\.1).joined()
            title = live.isEmpty ? "Type Shortcut…" : live + "…"
            return nil
        }
        if mods.isEmpty, Int(event.keyCode) == kVK_Escape { stop(); return nil }
        if mods.isEmpty, Int(event.keyCode) == kVK_Delete || Int(event.keyCode) == kVK_ForwardDelete {
            commit(nil)
            return nil
        }
        guard let s = Shortcut(event: event) else {
            NSSound.beep()
            onProblem?("Use Control, Option or Command with a key (function keys work alone).")
            return nil
        }
        commit(s)
        return nil
    }

    private func commit(_ s: Shortcut?) {
        if let problem = onChange?(s) {
            NSSound.beep()
            onProblem?(problem)
            return
        }
        shortcut = s
        onProblem?(nil)
        stop()
    }

    private func updateTitle() {
        guard !isRecording else { return }
        title = shortcut?.display ?? "None"
        setAccessibilityLabel(shortcut.map { "Shortcut: \($0.spoken). Click to change." } ?? "No shortcut. Click to record one.")
    }
}
