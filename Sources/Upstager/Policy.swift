import Foundation
import CoreGraphics

enum FollowMode: String {
    /// Only apps and windows you allowed go on stage. The safe default.
    case allowList
    /// Anything that isn't blocked goes on stage ("All Apps Mode").
    case anyExceptBlocked
}

/// What may appear on stage. App rules persist; window rules last for this session only,
/// because window ids are not stable across app restarts.
final class Policy {
    static let defaultBlocked: [String] = [
        // Messaging and mail
        "com.apple.MobileSMS", "com.tinyspeck.slackmacgap", "com.apple.mail",
        "com.microsoft.Outlook", "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram",
        "org.whispersystems.signal-desktop", "com.hnc.Discord",
        // Passwords and settings
        "com.apple.Passwords", "com.1password.1password", "com.agilebits.onepassword7",
        "com.bitwarden.desktop", "com.apple.keychainaccess", "com.apple.systempreferences",
        // Call apps: sharing the call into itself makes a hall of mirrors
        "us.zoom.xos", "com.microsoft.teams2", "com.microsoft.teams", "com.apple.FaceTime",
        "com.cisco.webexmeetingsapp",
    ]

    /// Names for the default blocks, for when the app isn't installed.
    static let knownNames: [String: String] = [
        "com.apple.MobileSMS": "Messages", "com.tinyspeck.slackmacgap": "Slack", "com.apple.mail": "Mail",
        "com.microsoft.Outlook": "Microsoft Outlook", "net.whatsapp.WhatsApp": "WhatsApp", "ru.keepcoder.Telegram": "Telegram",
        "org.whispersystems.signal-desktop": "Signal", "com.hnc.Discord": "Discord", "com.apple.Passwords": "Passwords",
        "com.1password.1password": "1Password", "com.agilebits.onepassword7": "1Password 7", "com.bitwarden.desktop": "Bitwarden",
        "com.apple.keychainaccess": "Keychain Access", "com.apple.systempreferences": "System Settings",
        "us.zoom.xos": "Zoom", "com.microsoft.teams2": "Microsoft Teams", "com.microsoft.teams": "Microsoft Teams (classic)",
        "com.apple.FaceTime": "FaceTime", "com.cisco.webexmeetingsapp": "Webex",
    ]

    /// Apps where one window can hold many unrelated tabs, so allowing the whole app is risky.
    static let browsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "org.mozilla.firefox",
        "com.microsoft.edgemac", "company.thebrowser.Browser", "com.vivaldi.Vivaldi",
        "com.operasoftware.Opera", "app.zen-browser.zen",
    ]

    private let defaults = UserDefaults.standard

    var allowedApps: Set<String> { didSet { save() } }
    var blockedApps: Set<String> { didSet { save() } }
    var mode: FollowMode { didSet { save() } }
    var passwordCurtain: Bool { didSet { save() } }
    var showPreview: Bool { didSet { save() } }
    var showBorder: Bool { didSet { save() } }

    /// Session exceptions for single windows, with the app they belong to.
    private(set) var allowedWindows: [CGWindowID: WindowInfo] = [:]
    private(set) var blockedWindows: [CGWindowID: WindowInfo] = [:]

    init() {
        defaults.register(defaults: [
            "blockedApps": Self.defaultBlocked,
            "mode": FollowMode.allowList.rawValue,
            "passwordCurtain": true,
            "showPreview": true,
            "showBorder": true,
        ])
        allowedApps = Set(defaults.stringArray(forKey: "allowedApps") ?? [])
        blockedApps = Set(defaults.stringArray(forKey: "blockedApps") ?? [])
        mode = FollowMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .allowList
        passwordCurtain = defaults.bool(forKey: "passwordCurtain")
        showPreview = defaults.bool(forKey: "showPreview")
        showBorder = defaults.bool(forKey: "showBorder")
    }

    private func save() {
        defaults.set(Array(allowedApps).sorted(), forKey: "allowedApps")
        defaults.set(Array(blockedApps).sorted(), forKey: "blockedApps")
        defaults.set(mode.rawValue, forKey: "mode")
        defaults.set(passwordCurtain, forKey: "passwordCurtain")
        defaults.set(showPreview, forKey: "showPreview")
        defaults.set(showBorder, forKey: "showBorder")
    }

    /// A window exception (made deliberately, this session) beats an app rule.
    /// Between app rules, block beats allow.
    func allows(_ w: WindowInfo) -> Bool {
        if blockedWindows[w.id] != nil { return false }
        if allowedWindows[w.id] != nil { return true }
        if let b = w.bundleID, blockedApps.contains(b) { return false }
        if mode == .anyExceptBlocked { return true }
        if let b = w.bundleID { return allowedApps.contains(b) }
        return false
    }

    var hasAnythingAllowed: Bool {
        mode == .anyExceptBlocked || !allowedApps.isEmpty || !allowedWindows.isEmpty
    }

    func isBlocked(app bundle: String?) -> Bool {
        guard let bundle else { return false }
        return blockedApps.contains(bundle)
    }

    func allowWindow(_ w: WindowInfo) {
        blockedWindows[w.id] = nil
        allowedWindows[w.id] = w
    }

    func blockWindow(_ w: WindowInfo) {
        allowedWindows[w.id] = nil
        blockedWindows[w.id] = w
    }

    func removeWindowException(_ id: CGWindowID) {
        allowedWindows[id] = nil
        blockedWindows[id] = nil
    }

    func allowApp(_ bundle: String) {
        blockedApps.remove(bundle)
        allowedApps.insert(bundle)
    }

    func removeAllowedApp(_ bundle: String) {
        allowedApps.remove(bundle)
    }

    /// Blocking an app also drops any window exceptions that let its windows through.
    func blockApp(_ bundle: String) {
        allowedApps.remove(bundle)
        blockedApps.insert(bundle)
        allowedWindows = allowedWindows.filter { $0.value.bundleID != bundle }
    }

    func unblockApp(_ bundle: String) {
        blockedApps.remove(bundle)
    }

    func restoreDefaultBlocks() {
        for b in Self.defaultBlocked { blockApp(b) }
    }
}
