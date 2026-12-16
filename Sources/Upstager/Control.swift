import AppKit
import ServiceManagement
import UniformTypeIdentifiers

/// Arguments of a command, from JSON (typed) or the command line and URLs (strings).
struct ControlArgs {
    let raw: [String: Any]

    func string(_ key: String) -> String? {
        switch raw[key] {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return nil
        }
    }

    func bool(_ key: String) throws -> Bool? {
        switch raw[key] {
        case nil, is NSNull: return nil
        case let b as Bool: return b
        case let s as String:
            switch s.lowercased() {
            case "true", "yes", "on", "1": return true
            case "false", "no", "off", "0": return false
            default: throw ControlError("\(key) must be true or false, not “\(s)”.")
            }
        case let n as NSNumber: return n.boolValue
        default: throw ControlError("\(key) must be true or false.")
        }
    }

    func double(_ key: String) throws -> Double? {
        switch raw[key] {
        case nil, is NSNull: return nil
        case let n as NSNumber: return n.doubleValue
        case let s as String:
            guard let d = Double(s.trimmingCharacters(in: .whitespaces)) else { throw ControlError("\(key) must be a number, not “\(s)”.") }
            return d
        default: throw ControlError("\(key) must be a number.")
        }
    }

    func int(_ key: String) throws -> Int? {
        guard let d = try double(key) else { return nil }
        guard d == d.rounded() else { throw ControlError("\(key) must be a whole number.") }
        return Int(d)
    }

    func require(_ key: String) throws -> String {
        guard let s = string(key) else { throw ControlError("Missing \(key).") }
        return s
    }
}

private func nn(_ value: Any?) -> Any { value ?? NSNull() }

/// The single entry point for scripts, agents, URLs and the command-line tool.
extension AppDelegate {
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    func perform(_ name: String, _ rawArgs: [String: Any]) throws -> Any {
        guard let spec = ControlSpec.command(name) else {
            throw ControlError("Unknown command “\(name)”. Run `upstager help` for the list.")
        }
        let args = ControlArgs(raw: rawArgs)
        for p in spec.params where p.required && args.raw[p.name] == nil {
            throw ControlError("\(spec.name) needs \(p.name). Usage: \(spec.usage)")
        }
        log("control: \(spec.name) \(rawArgs.keys.sorted().joined(separator: ","))")
        defer { settingsChanged() }

        switch spec.name {
        case "status":
            return statusJSON()
        case "version":
            return ["version": Self.appVersion]
        case "windows":
            let filter = args.string("app")
            return try Windows.all()
                .filter { w in try filter.map { try appMatches(w, $0) } ?? true }
                .filter { !isOnStageDisplay($0) }
                .map(windowJSON)
        case "show":
            return try showWindow(args)
        case "follow":
            pinned = false
            reevaluate()
            return statusJSON()
        case "pin":
            guard mode == .live, shownWindow != nil else { throw ControlError("No live window to pin. Use show to put a window on stage.") }
            pinned = true
            refresh()
            return statusJSON()
        case "hide":
            hideStage()
            return statusJSON()
        case "reveal":
            if manualCurtain { toggleHidden() }
            return statusJSON()
        case "toggle-hidden":
            toggleHidden()
            return statusJSON()
        case "stage":
            let on = try args.bool("on") ?? !(stageOn || stageRebuild != nil)
            if on, !stageOn { toggleStage() } else if !on, stageOn || stageRebuild != nil {
                stageRebuild?.cancel()
                stageRebuild = nil
                stopStage()
            }
            return statusJSON()
        case "preview":
            let on = try args.bool("on") ?? (previewPanel == nil)
            policy.showPreview = on
            showPreview(on)
            return ["preview": on]
        case "allow":
            return try changeRule(args, allow: true)
        case "block":
            return try changeRule(args, allow: false)
        case "unallow", "unblock":
            return try removeRule(args, allowed: spec.name == "unallow")
        case "rules":
            return rulesJSON()
        case "restore-default-blocks":
            policy.restoreDefaultBlocks()
            reevaluate()
            return rulesJSON()
        case "settings":
            return ControlSpec.settings.map { s -> [String: Any] in
                var entry: [String: Any] = ["key": s.key, "type": s.type, "help": s.help, "value": nn(settingValue(s.key))]
                if let v = s.values { entry["values"] = v }
                return entry
            }
        case "get":
            let key = try args.require("key")
            guard ControlSpec.settings.contains(where: { $0.key == key }) else { throw ControlError("Unknown setting “\(key)”. Run `upstager settings`.") }
            return [key: nn(settingValue(key))]
        case "set":
            let key = try args.require("key")
            guard args.raw["value"] != nil else { throw ControlError("Missing value.") }
            try setSetting(key, ControlArgs(raw: ["value": args.raw["value"]!]))
            return [key: nn(settingValue(key))]
        case "presets":
            return ["current": settings.presetID, "presets": settings.allPresets.map(presetJSON)]
        case "preset":
            let preset = try findPreset(try args.require("id"))
            guard switchPreset(to: preset) else { throw ControlError("macOS refused that size; the previous size is back.") }
            return presetJSON(preset)
        case "add-preset":
            return try addPreset(args)
        case "remove-preset":
            let preset = try findPreset(try args.require("id"))
            guard !preset.isBuiltIn else { throw ControlError("Built-in sizes can't be removed.") }
            let wasCurrent = settings.presetID == preset.id
            settings.removeCustom(id: preset.id)
            if wasCurrent { switchPreset(to: settings.preset) }
            return ["removed": preset.id, "current": settings.presetID]
        case "card":
            let kind = try args.require("kind").lowercased()
            guard let k = CardStyle.Kind(rawValue: kind) else { throw ControlError("kind must be starting or hidden.") }
            var style = settings.cards
            if let t = args.string("title") { if k == .starting { style.startingTitle = t } else { style.hiddenTitle = t } }
            if let t = args.string("subtitle") { if k == .starting { style.startingSubtitle = t } else { style.hiddenSubtitle = t } }
            setCards(style)
            return ["title": style.title(k), "subtitle": style.subtitle(k)]
        case "snapshot":
            return try snapshot(to: args.string("path"), sample: try args.bool("sample") ?? false)
        case "toast":
            toast.show(try args.require("text"), symbol: "sparkles")
            return ["shown": true]
        case "open":
            switch try args.require("what").lowercased() {
            case "settings": openSettings(tab: args.string("tab").flatMap { SettingsTab(rawValue: $0.lowercased()) })
            case "setup": openSetup()
            case "preview": policy.showPreview = true; showPreview(true)
            default: throw ControlError("what must be settings, setup or preview.")
            }
            return ["opened": true]
        case "retry":
            retryCapture()
            return statusJSON()
        case "quit":
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) }
            return ["quitting": true]
        default:
            throw ControlError("\(spec.name) only works from the command line.")
        }
    }

    // MARK: State as JSON

    func modeName(_ m: StageMode) -> (String, String?) {
        switch m {
        case .off: return ("off", stageRebuild != nil ? "displaysChanging" : nil)
        case .ready: return ("ready", nil)
        case .live: return ("live", nil)
        case .switching: return ("switching", nil)
        case .hold: return ("frozen", "focusNotAllowed")
        case .curtain(let r):
            switch r {
            case .manual: return ("hidden", "manual")
            case .secureInput: return ("hidden", "secureInput")
            case .locked: return ("hidden", "screenLocked")
            case .revoked: return ("hidden", "windowBlocked")
            }
        case .error: return ("error", "captureFailed")
        }
    }

    func statusJSON() -> [String: Any] {
        let m = mode
        let (state, reason) = modeName(m)
        return [
            "version": Self.appVersion,
            "state": state,
            "reason": nn(reason),
            "summary": stateLine(m),
            "viewersSee": m.showsCard
                ? (m == .ready ? "card:starting" : (m == .off ? "nothing" : "card:hidden"))
                : "window",
            "stageOn": stageOn,
            "hidden": manualCurtain,
            "pinned": pinned,
            "live": nn(shownWindow.map(windowJSON)),
            "requested": nn(target.map(windowJSON)),
            "focused": nn(lastFront.map(windowJSON)),
            "output": stageDisplay != nil ? "display" : (stageWindow != nil ? "window" : "none"),
            "preset": presetJSON(settings.preset),
            "rulesMode": policy.mode == .allowList ? "allowList" : "allApps",
            "screenRecordingPermission": CGPreflightScreenCaptureAccess(),
            "captureError": nn(captureError),
            "notice": nn(stageNotice),
            "previewVisible": previewPanel != nil,
            "unavailableShortcuts": ShortcutAction.allCases.compactMap { a in unavailableShortcuts[a].map { "\(a.rawValue): \($0.spec)" } },
        ]
    }

    func windowJSON(_ w: WindowInfo) -> [String: Any] {
        [
            "id": Int(w.id),
            "app": w.appName,
            "bundleId": nn(w.bundleID),
            "title": w.title,
            "frame": ["x": w.frame.minX, "y": w.frame.minY, "width": w.frame.width, "height": w.frame.height],
            "allowed": policy.allows(w),
            "blockedApp": policy.isBlocked(app: w.bundleID),
            "onStage": shownWindow?.id == w.id,
        ]
    }

    func presetJSON(_ p: StagePreset) -> [String: Any] {
        ["id": p.id, "name": p.name, "width": p.width, "height": p.height, "hidpi": p.hiDPI,
         "pixelWidth": p.pixelWidth, "pixelHeight": p.pixelHeight, "builtIn": p.isBuiltIn,
         "current": p.id == settings.presetID]
    }

    func rulesJSON() -> [String: Any] {
        func apps(_ set: Set<String>) -> [[String: Any]] {
            set.sorted { appName($0) < appName($1) }.map { ["bundleId": $0, "name": appName($0)] }
        }
        return [
            "mode": policy.mode == .allowList ? "allowList" : "allApps",
            "allowedApps": apps(policy.allowedApps),
            "blockedApps": apps(policy.blockedApps),
            "allowedWindows": policy.allowedWindows.values.map { ["id": Int($0.id), "label": $0.label] },
            "blockedWindows": policy.blockedWindows.values.map { ["id": Int($0.id), "label": $0.label] },
        ]
    }

    // MARK: Windows and rules

    func appMatches(_ w: WindowInfo, _ query: String) throws -> Bool {
        let q = query.lowercased()
        return w.bundleID?.lowercased() == q || w.appName.lowercased() == q
    }

    /// By id, or by app (and title text). The frontmost match wins.
    func findWindow(_ args: ControlArgs) throws -> WindowInfo {
        if let id = try args.int("window") ?? (args.string("target").flatMap { Int($0) }) {
            guard let w = Windows.lookup(CGWindowID(id)) else { throw ControlError("No on-screen window with id \(id). Run `upstager windows`.") }
            return w
        }
        guard let app = args.string("app") ?? args.string("target") else {
            throw ControlError("Say which window: window=<id>, or app=<name> with an optional title.")
        }
        let title = args.string("title")?.lowercased()
        let matches = try Windows.all().filter { w in
            try appMatches(w, app) && !isOnStageDisplay(w) && (title.map { t in w.title.lowercased().contains(t) } ?? true)
        }
        guard let first = matches.first else {
            throw ControlError("No on-screen window of “\(app)”\(title.map { " titled “\($0)”" } ?? ""). Run `upstager windows`.")
        }
        return first
    }

    func showWindow(_ args: ControlArgs) throws -> Any {
        let w = try findWindow(args)
        if isOnStageDisplay(w) { throw ControlError("That window is on the stage display itself.") }
        if !policy.allows(w) {
            guard try args.bool("allow") == true else {
                throw ControlError("“\(w.label)” isn't allowed on stage. Pass allow=true to allow this window for this session.")
            }
            if policy.isBlocked(app: w.bundleID), try args.bool("force") != true {
                throw ControlError("\(w.appName) is a blocked app. Pass force=true as well to allow this one window.")
            }
            policy.allowWindow(w)
            log("control: allowed window \(w.id) for this session")
        }
        if !stageOn {
            stageRebuild?.cancel()
            stageRebuild = nil
            startStage()
        }
        pinned = false
        goLive(w)
        pinned = true
        refresh()
        var result = statusJSON()
        if manualCurtain { result["note"] = "The stage is hidden: viewers see the Hidden card until you reveal." }
        return result
    }

    /// An installed or running app's bundle id from a name or bundle id.
    func resolveApp(_ query: String) throws -> String {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.contains("."), NSWorkspace.shared.urlForApplication(withBundleIdentifier: q) != nil || policy.blockedApps.contains(q) || policy.allowedApps.contains(q) {
            return q
        }
        if let running = NSWorkspace.shared.runningApplications.first(where: {
            $0.localizedName?.caseInsensitiveCompare(q) == .orderedSame || $0.bundleIdentifier?.caseInsensitiveCompare(q) == .orderedSame
        }), let id = running.bundleIdentifier {
            return id
        }
        for folder in ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"] {
            let url = URL(fileURLWithPath: folder).appendingPathComponent(q.hasSuffix(".app") ? q : q + ".app")
            if let id = Bundle(url: url)?.bundleIdentifier { return id }
        }
        for b in policy.allowedApps.union(policy.blockedApps) where appName(b).caseInsensitiveCompare(q) == .orderedSame {
            return b
        }
        if q.contains(".") { return q }
        throw ControlError("Can't find an app called “\(q)”. Use its bundle id, e.g. com.apple.Safari.")
    }

    /// Splits a target into a window or an app.
    func ruleTarget(_ args: ControlArgs) throws -> (WindowInfo?, String?) {
        if try args.int("window") != nil || args.string("target").flatMap({ Int($0) }) != nil {
            return (try findWindow(args), nil)
        }
        guard let app = args.string("app") ?? args.string("target") else {
            throw ControlError("Say what: window=<id> or app=<name or bundle id>.")
        }
        return (nil, try resolveApp(app))
    }

    func changeRule(_ args: ControlArgs, allow: Bool) throws -> Any {
        let (window, bundle) = try ruleTarget(args)
        var warning: String?
        if let w = window {
            if allow {
                if policy.isBlocked(app: w.bundleID), try args.bool("force") != true {
                    throw ControlError("\(w.appName) is a blocked app. Pass force=true to allow this one window.")
                }
                policy.allowWindow(w)
            } else {
                policy.blockWindow(w)
            }
        } else if let bundle {
            if allow {
                if policy.isBlocked(app: bundle), try args.bool("force") != true {
                    throw ControlError("\(appName(bundle)) is blocked. Pass force=true to allow it anyway.")
                }
                if Policy.browsers.contains(bundle) {
                    warning = "Every window and tab of this browser can now appear on stage when focused, including private ones."
                }
                policy.allowApp(bundle)
            } else {
                policy.blockApp(bundle)
            }
        }
        reevaluate()
        var result = rulesJSON()
        if let warning { result["warning"] = warning }
        return result
    }

    func removeRule(_ args: ControlArgs, allowed: Bool) throws -> Any {
        let (window, bundle) = try ruleTarget(args)
        if let w = window {
            let has = allowed ? policy.allowedWindows[w.id] != nil : policy.blockedWindows[w.id] != nil
            guard has else { throw ControlError("That window has no \(allowed ? "allow" : "block") exception.") }
            policy.removeWindowException(w.id)
        } else if let bundle {
            if allowed { policy.removeAllowedApp(bundle) } else { policy.unblockApp(bundle) }
        }
        reevaluate()
        return rulesJSON()
    }

    // MARK: Settings

    func settingValue(_ key: String) -> Any? {
        let c = settings.cards
        switch key {
        case "stage.preset": return settings.presetID
        case "stage.switchDelay": return settings.switchDelay
        case "stage.fade": return settings.fadeDuration
        case "stage.highlightLiveWindow": return policy.showBorder
        case "stage.preview": return previewPanel != nil
        case "rules.mode": return policy.mode == .allowList ? "allowList" : "allApps"
        case "look.margin": return settings.look.margin
        case "look.cornerRadius": return settings.look.cornerRadius
        case "look.shadow": return settings.look.shadow
        case "look.background": return settings.look.background.rawValue
        case "look.color": return settings.look.color
        case "look.gradientStart": return settings.look.gradientStart
        case "look.gradientEnd": return settings.look.gradientEnd
        case "look.gradientAngle": return settings.look.gradientAngle
        case "look.image": return settings.look.imagePath ?? ""
        case "rules.includeMenus": return settings.includeMenus
        case "rules.hideDuringSecureInput": return policy.passwordCurtain
        case "card.starting.title": return c.startingTitle
        case "card.starting.subtitle": return c.startingSubtitle
        case "card.hidden.title": return c.hiddenTitle
        case "card.hidden.subtitle": return c.hiddenSubtitle
        case "card.background": return c.background.rawValue
        case "card.color": return c.color
        case "card.image": return c.imagePath ?? ""
        case "general.launchAtLogin": return SMAppService.mainApp.status == .enabled
        case "automation.enabled": return settings.automationEnabled
        default:
            if key.hasPrefix("shortcut."), let action = ShortcutAction(rawValue: String(key.dropFirst(9))) {
                return settings.shortcut(for: action)?.spec ?? "none"
            }
            return nil
        }
    }

    func setSetting(_ key: String, _ v: ControlArgs) throws {
        func bool() throws -> Bool {
            guard let b = try v.bool("value") else { throw ControlError("\(key) needs true or false.") }
            return b
        }
        func number(_ range: ClosedRange<Double>) throws -> Double {
            guard let d = try v.double("value"), range.contains(d) else {
                throw ControlError(String(format: "%@ must be a number from %g to %g.", key, range.lowerBound, range.upperBound))
            }
            return d
        }
        let text = v.string("value") ?? ""
        var c = settings.cards
        var l = settings.look
        func hex() throws -> String {
            guard let color = NSColor(hex: text) else { throw ControlError("\(key) must look like #1C1C22.") }
            return color.hexString
        }
        switch key {
        case "look.margin": l.margin = try number(0...30); setLook(l)
        case "look.cornerRadius": l.cornerRadius = try number(0...40); setLook(l)
        case "look.shadow": l.shadow = try bool(); setLook(l)
        case "look.background":
            guard let b = StageLook.Background(rawValue: text) else { throw ControlError("look.background must be black, color, gradient or image.") }
            if b == .image, l.imagePath == nil { throw ControlError("Set look.image to an image file first.") }
            l.background = b
            setLook(l)
        case "look.color": l.color = try hex(); l.background = .color; setLook(l)
        case "look.gradientStart": l.gradientStart = try hex(); l.background = .gradient; setLook(l)
        case "look.gradientEnd": l.gradientEnd = try hex(); l.background = .gradient; setLook(l)
        case "look.gradientAngle": l.gradientAngle = try number(0...360); setLook(l)
        case "look.image":
            if text.isEmpty {
                l.imagePath = nil
                if l.background == .image { l.background = .black }
            } else {
                l.imagePath = try StageLook.importImage(from: text)
                l.background = .image
            }
            setLook(l)
        case "stage.preset":
            guard switchPreset(to: try findPreset(text)) else { throw ControlError("macOS refused that size.") }
        case "stage.switchDelay": settings.switchDelay = try number(0...10)
        case "stage.fade":
            settings.fadeDuration = try number(0...3)
            renderer.fadeDuration = effectiveFade
        case "stage.highlightLiveWindow":
            policy.showBorder = try bool()
            updateBorder()
        case "stage.preview":
            policy.showPreview = try bool()
            showPreview(policy.showPreview)
        case "rules.mode":
            switch text {
            case "allowList": policy.mode = .allowList
            case "allApps": policy.mode = .anyExceptBlocked
            default: throw ControlError("rules.mode must be allowList or allApps.")
            }
            reevaluate()
        case "rules.includeMenus":
            settings.includeMenus = try bool()
            capture.includeMenus = settings.includeMenus
        case "rules.hideDuringSecureInput": policy.passwordCurtain = try bool()
        case "card.starting.title": c.startingTitle = text; setCards(c)
        case "card.starting.subtitle": c.startingSubtitle = text; setCards(c)
        case "card.hidden.title": c.hiddenTitle = text; setCards(c)
        case "card.hidden.subtitle": c.hiddenSubtitle = text; setCards(c)
        case "card.background":
            guard let b = CardStyle.Background(rawValue: text) else { throw ControlError("card.background must be stage, color or image.") }
            if b == .image, c.imagePath == nil { throw ControlError("Set card.image to an image file first.") }
            c.background = b
            setCards(c)
        case "card.color":
            guard let color = NSColor(hex: text) else { throw ControlError("card.color must look like #1C1C22.") }
            c.color = color.hexString
            setCards(c)
        case "card.image":
            if text.isEmpty {
                c.imagePath = nil
                if c.background == .image { c.background = .stage }
            } else {
                c.imagePath = try CardStyle.importImage(from: text)
                c.background = .image
            }
            setCards(c)
        case "general.launchAtLogin": try setLaunchAtLogin(try bool())
        case "automation.enabled":
            settings.automationEnabled = try bool()
            DispatchQueue.main.async { self.updateControlServer() }
        default:
            guard key.hasPrefix("shortcut."), let action = ShortcutAction(rawValue: String(key.dropFirst(9))) else {
                throw ControlError("Unknown setting “\(key)”. Run `upstager settings`.")
            }
            let shortcut: Shortcut?
            switch text.lowercased() {
            case "none", "": shortcut = nil
            case "default": shortcut = action.defaultShortcut
            default:
                guard let s = Shortcut(spec: text) else {
                    throw ControlError("“\(text)” isn't a usable shortcut. Use e.g. ctrl+opt+cmd+h (needs ctrl, opt or cmd unless it's a function key).")
                }
                shortcut = s
            }
            if let shortcut, let other = settings.action(using: shortcut, except: action) {
                throw ControlError("\(shortcut.display) is already used for “\(other.title)”.")
            }
            settings.setShortcut(shortcut, for: action)
            registerHotKeys()
            if let shortcut, unavailableShortcuts[action] != nil {
                throw ControlError("Saved, but \(shortcut.display) is in use by another app, so it won't work.")
            }
        }
    }

    func setLook(_ look: StageLook) {
        settings.look = look
        renderer.setLook(look)
    }

    func setCards(_ style: CardStyle) {
        settings.cards = style
        renderer.setCards(style)
    }

    func setLaunchAtLogin(_ on: Bool) throws {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            throw ControlError("macOS refused: \(error.localizedDescription)")
        }
    }

    // MARK: Presets

    func findPreset(_ query: String) throws -> StagePreset {
        guard let p = settings.allPresets.first(where: { $0.id == query })
                ?? settings.allPresets.first(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) else {
            throw ControlError("No stage size “\(query)”. Run `upstager presets`.")
        }
        return p
    }

    func addPreset(_ args: ControlArgs) throws -> Any {
        let name = try args.require("name").trimmingCharacters(in: .whitespaces)
        guard let w = try args.int("width"), let h = try args.int("height") else { throw ControlError("Give width and height in points.") }
        let hiDPI = try args.bool("hidpi") ?? false
        if let issue = StagePreset.validate(width: w, height: h, hiDPI: hiDPI) { throw ControlError(issue) }
        if settings.nameInUse(name) { throw ControlError("A size named “\(name)” already exists.") }
        let preset = settings.makeCustom(name: name, width: w, height: h, hiDPI: hiDPI)
        settings.customPresets.append(preset)
        if try args.bool("use") == true, !switchPreset(to: preset) {
            settings.customPresets.removeAll { $0.id == preset.id }
            throw ControlError("macOS refused that size; it wasn't added.")
        }
        return presetJSON(preset)
    }

    // MARK: Snapshot

    /// What viewers see right now, at the stage's pixel size.
    func stageImage(sample: Bool = false) -> CGImage? {
        let p = settings.preset
        let size = CGSize(width: p.pixelWidth, height: p.pixelHeight)
        if sample {
            return StageView.renderLook(settings.look, stage: CGSize(width: p.width, height: p.height), pixels: size)
        }
        let m = mode
        if m.showsCard {
            return StageView.renderCard(settings.cards, kind: m == .ready || m == .off ? .starting : .hidden, size: size)
        }
        guard let picture = renderer.snapshot() else { return nil }
        return StageView.renderLook(settings.look, picture: picture, stage: CGSize(width: p.width, height: p.height), pixels: size)
    }

    func snapshot(to path: String?, sample: Bool = false) throws -> Any {
        guard let image = stageImage(sample: sample) else { throw ControlError("Nothing to capture yet.") }
        let url: URL
        if let path, !path.isEmpty {
            url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        } else {
            let stamp = Int(Date().timeIntervalSince1970 * 1000)
            url = FileManager.default.temporaryDirectory.appendingPathComponent("upstager-stage-\(stamp).png")
        }
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw ControlError("Can't write \(url.path).")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw ControlError("Can't write \(url.path).") }
        let (state, _) = modeName(mode)
        return ["path": url.path, "width": image.width, "height": image.height, "state": state]
    }

    // MARK: Server

    func updateControlServer() {
        if settings.automationEnabled {
            guard controlServer == nil else { return }
            let server = ControlServer { [weak self] request in
                MainActor.assumeIsolated { self?.handle(request) ?? ["ok": false, "error": "Upstager is quitting."] }
            }
            do {
                try server.start()
                controlServer = server
                server.broadcast(statusJSON())
            } catch {
                log("control socket: \(error)")
            }
        } else {
            controlServer?.stop()
            controlServer = nil
        }
    }

    func handle(_ request: [String: Any]) -> [String: Any] {
        guard let cmd = request["cmd"] as? String else { return ["ok": false, "error": "Missing cmd."] }
        if cmd == "watch" { return ["ok": true, "result": statusJSON()] }
        do {
            let result = try perform(cmd, request["args"] as? [String: Any] ?? [:])
            return ["ok": true, "result": result]
        } catch let e as ControlError {
            return ["ok": false, "error": e.message]
        } catch {
            return ["ok": false, "error": "\(error)"]
        }
    }

    /// upstager://<command>/<positional>…?<param>=<value>: the same commands as the CLI.
    /// Older forms keep working: curtain[/on|off], delay/<s>, fade/<s>.
    func handleURL(_ url: URL) {
        var parts = ([url.host ?? ""] + url.pathComponents.filter { $0 != "/" }).filter { !$0.isEmpty }
        guard !parts.isEmpty else { return }
        var name = parts.removeFirst().lowercased()
        var args: [String: Any] = [:]
        switch name {
        case "curtain":
            name = parts.first == "on" ? "hide" : parts.first == "off" ? "reveal" : "toggle-hidden"
            parts = []
        case "pin" where pinned: name = "follow"  // URLs have always toggled the pin
        case "delay": name = "set"; parts = ["stage.switchDelay"] + parts
        case "fade": name = "set"; parts = ["stage.fade"] + parts
        default: break
        }
        if let spec = ControlSpec.command(name) {
            for (param, value) in zip(spec.positional, parts) { args[param] = value }
        }
        for q in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            args[q.name] = q.value ?? "true"
        }
        do {
            _ = try perform(name, args)
        } catch {
            log("url command \(name): \(error)")
            toast.show("Upstager: \(error)", symbol: "exclamationmark.triangle", isError: true)
        }
    }

    /// Settings changed from anywhere: the Settings window and watchers catch up.
    func settingsChanged() {
        settingsWindow?.reload()
        controlServer?.broadcast(statusJSON())
    }
}
