import Foundation

/// An error with a message meant for the person or agent that sent the command.
struct ControlError: Error, CustomStringConvertible {
    let message: String
    init(_ message: String) { self.message = message }
    var description: String { message }
}

/// Every command scripts and agents can send. The same table drives the command-line tool,
/// the MCP server's tools, upstager:// URLs and `upstager help`.
struct CommandSpec {
    struct Param {
        let name: String
        /// JSON Schema type: string, integer, number or boolean.
        let type: String
        let help: String
        var required = false
        var values: [String]? = nil
    }

    let name: String
    let help: String
    var params: [Param] = []
    /// Parameters that may be given without --name on the command line, in order.
    var positional: [String] = []
    /// Not offered as an MCP tool (e.g. streaming).
    var cliOnly = false

    var mcpName: String { name.replacingOccurrences(of: "-", with: "_") }

    var usage: String {
        var parts = ["upstager", name]
        for p in params {
            let isPositional = positional.contains(p.name)
            let shown = isPositional ? "<\(p.name)>" : (p.type == "boolean" ? "--\(p.name)" : "--\(p.name) <\(p.type)>")
            parts.append(p.required ? shown : "[\(shown)]")
        }
        return parts.joined(separator: " ")
    }
}

struct SettingSpec {
    let key: String
    let type: String
    let help: String
    var values: [String]? = nil
}

enum ControlSpec {
    static let windowParam = CommandSpec.Param(name: "window", type: "integer", help: "Window id, from `windows`.")
    static let appParam = CommandSpec.Param(name: "app", type: "string", help: "App name (\"Safari\") or bundle id (\"com.apple.Safari\").")
    static let forceParam = CommandSpec.Param(name: "force", type: "boolean", help: "Required to allow a window or app on the blocked list.")
    static let onParam = CommandSpec.Param(name: "on", type: "boolean", help: "true or false; omit to toggle.")

    static let commands: [CommandSpec] = [
        CommandSpec(name: "status", help: "What is on stage now: state, live window, hidden/pinned, stage size, output and problems."),
        CommandSpec(name: "windows", help: "On-screen windows (not Upstager's own) with their ids, and whether each is allowed on stage.",
                    params: [.init(name: "app", type: "string", help: "Only windows of this app (name or bundle id).")],
                    positional: ["app"]),
        CommandSpec(name: "show", help: "Put a window on stage and pin it there, whatever has focus. Find it by id, or by app and optional title text. Turns the stage on if needed. Does not reveal a hidden stage.",
                    params: [windowParam, appParam,
                             .init(name: "title", type: "string", help: "Text in the window title, with app."),
                             .init(name: "allow", type: "boolean", help: "Allow this window for the session if it isn't allowed yet."),
                             forceParam],
                    positional: ["window"]),
        CommandSpec(name: "follow", help: "Unpin: the stage follows the focused window again (only allowed windows go live)."),
        CommandSpec(name: "pin", help: "Pin the live window so focus changes don't replace it."),
        CommandSpec(name: "hide", help: "Cover the stage with the Hidden card at once. Never reveals."),
        CommandSpec(name: "reveal", help: "Remove the manual cover. The stage stays covered if secure input, a locked screen or a blocked window still requires it."),
        CommandSpec(name: "toggle-hidden", help: "Hide if visible, reveal if hidden."),
        CommandSpec(name: "stage", help: "Turn the stage (the virtual display viewers see) on or off.", params: [onParam], positional: ["on"]),
        CommandSpec(name: "preview", help: "Show or hide the presenter-only preview panel.", params: [onParam], positional: ["on"]),
        CommandSpec(name: "allow", help: "Allow a window (this session only) or an app (saved) to appear on stage.",
                    params: [windowParam, appParam, forceParam,
                             .init(name: "target", type: "string", help: "Window id or app; for the command line.")],
                    positional: ["target"]),
        CommandSpec(name: "block", help: "Block a window (this session) or an app (saved). Anything blocked that is on stage is covered at once.",
                    params: [windowParam, appParam, .init(name: "target", type: "string", help: "Window id or app; for the command line.")],
                    positional: ["target"]),
        CommandSpec(name: "unallow", help: "Remove an app from Allowed Apps, or a window's allow exception.",
                    params: [windowParam, appParam, .init(name: "target", type: "string", help: "Window id or app; for the command line.")],
                    positional: ["target"]),
        CommandSpec(name: "unblock", help: "Remove an app from Blocked Apps, or a window's block exception.",
                    params: [windowParam, appParam, .init(name: "target", type: "string", help: "Window id or app; for the command line.")],
                    positional: ["target"]),
        CommandSpec(name: "rules", help: "Sharing rules: mode, allowed and blocked apps, and this session's window exceptions."),
        CommandSpec(name: "restore-default-blocks", help: "Block the default list again (messaging, mail, passwords, call apps…)."),
        CommandSpec(name: "settings", help: "Every setting with its current value, type and meaning."),
        CommandSpec(name: "get", help: "One setting's value.",
                    params: [.init(name: "key", type: "string", help: "Setting key, from `settings`.", required: true)],
                    positional: ["key"]),
        CommandSpec(name: "set", help: "Change a setting. Takes effect at once and is saved.",
                    params: [.init(name: "key", type: "string", help: "Setting key, from `settings`.", required: true),
                             .init(name: "value", type: "string", help: "New value. Booleans: true/false. Shortcuts: e.g. ctrl+opt+cmd+h, none or default.", required: true)],
                    positional: ["key", "value"]),
        CommandSpec(name: "presets", help: "Stage sizes, built-in and custom, and which is in use."),
        CommandSpec(name: "preset", help: "Switch the stage size.",
                    params: [.init(name: "id", type: "string", help: "Preset id or name, from `presets`.", required: true)],
                    positional: ["id"]),
        CommandSpec(name: "add-preset", help: "Add a custom stage size in points (HiDPI doubles the pixels).",
                    params: [.init(name: "name", type: "string", help: "Name.", required: true),
                             .init(name: "width", type: "integer", help: "Width in points.", required: true),
                             .init(name: "height", type: "integer", help: "Height in points.", required: true),
                             .init(name: "hidpi", type: "boolean", help: "2× pixels."),
                             .init(name: "use", type: "boolean", help: "Switch to it now.")],
                    positional: ["name", "width", "height"]),
        CommandSpec(name: "remove-preset", help: "Remove a custom stage size.",
                    params: [.init(name: "id", type: "string", help: "Preset id or name.", required: true)],
                    positional: ["id"]),
        CommandSpec(name: "card", help: "Set a card's text in one go. Empty subtitle removes it.",
                    params: [.init(name: "kind", type: "string", help: "Which card.", required: true, values: ["starting", "hidden"]),
                             .init(name: "title", type: "string", help: "Title."),
                             .init(name: "subtitle", type: "string", help: "Smaller line under the title.")],
                    positional: ["kind", "title", "subtitle"]),
        CommandSpec(name: "snapshot", help: "Save exactly what viewers see now as a PNG. Returns its path (MCP: also the image).",
                    params: [.init(name: "path", type: "string", help: "Where to save; default: a temporary file."),
                             .init(name: "sample", type: "boolean", help: "Show the current look (margin, corners, shadow, background) with a stand-in window instead of the live stage, e.g. to try a look before going live.")],
                    positional: ["path"]),
        CommandSpec(name: "toast", help: "Show a brief message to the presenter (never on stage).",
                    params: [.init(name: "text", type: "string", help: "Message.", required: true)],
                    positional: ["text"]),
        CommandSpec(name: "open", help: "Open a window for the presenter.",
                    params: [.init(name: "what", type: "string", help: "Window.", required: true,
                                   values: ["settings", "setup", "preview"]),
                             .init(name: "tab", type: "string", help: "Settings tab.",
                                   values: SettingsTab.allCases.map(\.rawValue))],
                    positional: ["what", "tab"]),
        CommandSpec(name: "retry", help: "Retry capture after an error."),
        CommandSpec(name: "version", help: "Upstager's version."),
        CommandSpec(name: "quit", help: "Quit Upstager. The stage disappears."),
        CommandSpec(name: "watch", help: "Print status as a JSON line now and on every change, until interrupted.", cliOnly: true),
    ]

    static func command(_ name: String) -> CommandSpec? {
        let n = name.lowercased().replacingOccurrences(of: "_", with: "-")
        return commands.first { $0.name == n }
    }

    static let settings: [SettingSpec] = [
        SettingSpec(key: "stage.preset", type: "string", help: "Stage size: a preset id from `presets`."),
        SettingSpec(key: "stage.switchDelay", type: "number", help: "Seconds a newly focused window must stay focused before it goes on stage (0–10)."),
        SettingSpec(key: "stage.fade", type: "number", help: "Crossfade between windows and card fade, in seconds (0–3). Off while Reduce Motion is on."),
        SettingSpec(key: "stage.highlightLiveWindow", type: "boolean", help: "Outline the real window that is live (presenter only)."),
        SettingSpec(key: "stage.preview", type: "boolean", help: "Show the presenter-only preview panel."),
        SettingSpec(key: "look.margin", type: "number", help: "Space around the window, in percent of the stage's shorter side (0–30)."),
        SettingSpec(key: "look.cornerRadius", type: "number", help: "Rounded corners on the window, in stage points (0–40)."),
        SettingSpec(key: "look.shadow", type: "boolean", help: "Drop shadow under the window (shows best with a margin)."),
        SettingSpec(key: "look.background", type: "string", help: "Behind the window.", values: StageLook.Background.allCases.map(\.rawValue)),
        SettingSpec(key: "look.color", type: "string", help: "Solid background colour, #RRGGBB."),
        SettingSpec(key: "look.gradientStart", type: "string", help: "Gradient start colour, #RRGGBB."),
        SettingSpec(key: "look.gradientEnd", type: "string", help: "Gradient end colour, #RRGGBB."),
        SettingSpec(key: "look.gradientAngle", type: "number", help: "Gradient direction in degrees (0 = left to right, 90 = bottom to top)."),
        SettingSpec(key: "look.image", type: "string", help: "Path of a background image (copied into Upstager); empty to remove."),
        SettingSpec(key: "rules.mode", type: "string", help: "allowList: only allowed apps/windows go on stage. allApps: anything not blocked.", values: ["allowList", "allApps"]),
        SettingSpec(key: "rules.includeMenus", type: "boolean", help: "Also capture menus, popovers and dialogs of the app on stage."),
        SettingSpec(key: "rules.hideDuringSecureInput", type: "boolean", help: "Cover the stage while a password field has secure input."),
        SettingSpec(key: "card.starting.title", type: "string", help: "Title on the card viewers see before anything is live."),
        SettingSpec(key: "card.starting.subtitle", type: "string", help: "Smaller line under it (empty for none)."),
        SettingSpec(key: "card.hidden.title", type: "string", help: "Title on the card viewers see while the stage is hidden."),
        SettingSpec(key: "card.hidden.subtitle", type: "string", help: "Smaller line under it (empty for none)."),
        SettingSpec(key: "card.background", type: "string", help: "Card background.", values: CardStyle.Background.allCases.map(\.rawValue)),
        SettingSpec(key: "card.color", type: "string", help: "Solid background colour, #RRGGBB."),
        SettingSpec(key: "card.image", type: "string", help: "Path of a background image (copied into Upstager); empty to remove."),
        SettingSpec(key: "general.launchAtLogin", type: "boolean", help: "Open Upstager when you log in."),
        SettingSpec(key: "automation.enabled", type: "boolean", help: "Accept commands from scripts and agents. Turning it off ends this connection."),
    ] + ShortcutAction.allCases.map {
        SettingSpec(key: "shortcut.\($0.rawValue)", type: "string",
                    help: "Shortcut for “\($0.title)”, e.g. ctrl+opt+cmd+h; none to disable; default to restore.")
    }

    /// Instructions an agent sees when it connects over MCP.
    static let agentInstructions = """
    Upstager mirrors only allowed windows onto a virtual display named "Upstager Stage", which \
    the presenter shares in video calls. Viewers see a window, or a card ("Starting" before \
    anything is live, "Hidden" while covered). Call status first. To put a specific window on \
    stage use windows then show (it pins; follow unpins). hide is instant and always safe; \
    reveal only removes the manual cover. Use snapshot to see exactly what viewers see \
    (sample=true previews the look with a stand-in window). If status shows \
    screenRecordingPermission false, nothing can go live: ask the presenter to grant it \
    (open what=setup). Never allow, show or reveal what the presenter didn't ask for: \
    viewers may be watching live. Settings: settings, get, set (look.* for margin, corners, \
    shadow and background; card for card text).
    """
}

/// Tabs of the Settings window.
enum SettingsTab: String, CaseIterable {
    case general, stage, presentation, rules, cards, shortcuts, automation
}
