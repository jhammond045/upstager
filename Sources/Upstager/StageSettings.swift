import Foundation

/// A named stage size. Width and height are in points; HiDPI doubles the pixels.
struct StagePreset: Codable, Equatable {
    var id: String
    var name: String
    var width: Int
    var height: Int
    var hiDPI: Bool

    var pixelWidth: Int { hiDPI ? width * 2 : width }
    var pixelHeight: Int { hiDPI ? height * 2 : height }
    var aspect: Double { Double(width) / Double(height) }

    /// "1080p HD — 1920 × 1080 (1×)"
    var label: String { "\(name) — \(width) × \(height) (\(hiDPI ? "2×" : "1×"))" }

    /// "1920 × 1080 pt · 3840 × 2160 px · 16:9"
    var detail: String {
        "\(width) × \(height) pt · \(pixelWidth) × \(pixelHeight) px · \(Self.ratio(width, height))"
    }

    static func ratio(_ w: Int, _ h: Int) -> String {
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        let g = max(1, gcd(w, h))
        let (rw, rh) = (w / g, h / g)
        // 64:27 and friends read better as decimals.
        return rw > 32 ? String(format: "%.2f:1", Double(w) / Double(h)) : "\(rw):\(rh)"
    }

    /// The virtual display is created once at this size and later modes must fit inside it.
    static let maxPixels = (width: 7680, height: 4320)
    static let minPoints = 640

    static let builtIn: [StagePreset] = [
        StagePreset(id: "720p", name: "720p", width: 1280, height: 720, hiDPI: false),
        StagePreset(id: "1080p", name: "1080p HD", width: 1920, height: 1080, hiDPI: false),
        StagePreset(id: "1440p", name: "1440p QHD", width: 2560, height: 1440, hiDPI: true),
        StagePreset(id: "4k", name: "4K UHD", width: 3840, height: 2160, hiDPI: false),
        StagePreset(id: "16x10", name: "16:10", width: 1920, height: 1200, hiDPI: true),
        StagePreset(id: "4x3", name: "4:3", width: 1600, height: 1200, hiDPI: true),
        StagePreset(id: "ultrawide", name: "Ultrawide 21:9", width: 2560, height: 1080, hiDPI: true),
    ]
    static let defaultID = "1080p"

    var isBuiltIn: Bool { Self.builtIn.contains { $0.id == id } }

    /// nil if the size is out of range.
    static func validate(width: Int, height: Int, hiDPI: Bool) -> String? {
        if width < minPoints || height < 360 { return "Too small: at least \(minPoints) × 360." }
        let scale = hiDPI ? 2 : 1
        if width * scale > maxPixels.width || height * scale > maxPixels.height {
            return hiDPI
                ? "Too large for HiDPI: at most \(maxPixels.width / 2) × \(maxPixels.height / 2)."
                : "Too large: at most \(maxPixels.width) × \(maxPixels.height)."
        }
        return nil
    }
}

/// How the stage looks and moves. Persisted in user defaults.
final class StageSettings {
    /// Choices offered in the menu, in seconds.
    static let switchDelayChoices: [Double] = [0, 0.25, 0.5, 1, 2]
    static let fadeChoices: [(String, Double)] = [("Off", 0), ("Quick", 0.2), ("Normal", 0.35), ("Slow", 0.7)]

    private let defaults = UserDefaults.standard

    /// How long a newly focused window must stay focused before it goes on stage.
    var switchDelay: Double { didSet { defaults.set(switchDelay, forKey: "switchDelay") } }
    /// Crossfade between windows, and fade of the curtain card.
    var fadeDuration: Double { didSet { defaults.set(fadeDuration, forKey: "fadeDuration") } }
    var customPresets: [StagePreset] { didSet { saveCustom() } }
    var presetID: String { didSet { defaults.set(presetID, forKey: "stagePreset") } }
    /// Capture the on-stage app's menus and popovers too (wider capture, see StageCapture).
    var includeMenus: Bool { didSet { defaults.set(includeMenus, forKey: "includeMenus") } }
    var setupDone: Bool { didSet { defaults.set(setupDone, forKey: "setupDone") } }
    /// "Set Up Later": don't open the walkthrough automatically again.
    var setupDeferred: Bool { didSet { defaults.set(setupDeferred, forKey: "setupDeferred") } }
    /// The walkthrough page to resume at, across the relaunch that permission needs.
    var setupPage: Int { didSet { defaults.set(setupPage, forKey: "setupPage") } }
    /// The system permission prompt has been shown once (it never shows twice).
    var permissionRequested: Bool { didSet { defaults.set(permissionRequested, forKey: "permissionRequested") } }
    /// Scripts, the command-line tool and agents may control Upstager through a private socket.
    var automationEnabled: Bool { didSet { defaults.set(automationEnabled, forKey: "automationEnabled") } }
    var look: StageLook { didSet { if let data = try? JSONEncoder().encode(look) { defaults.set(data, forKey: "look") } } }
    var cards: CardStyle { didSet { if let data = try? JSONEncoder().encode(cards) { defaults.set(data, forKey: "cards") } } }
    /// Shortcut specs by action; "" means none. Actions not listed use their default.
    private var shortcutSpecs: [String: String] { didSet { defaults.set(shortcutSpecs, forKey: "shortcuts") } }

    init() {
        defaults.register(defaults: [
            "switchDelay": 0.5,
            "fadeDuration": 0.2,
            "includeMenus": false,
            "setupDone": false,
            "stagePreset": StagePreset.defaultID,
            "automationEnabled": true,
        ])
        switchDelay = defaults.double(forKey: "switchDelay")
        fadeDuration = defaults.double(forKey: "fadeDuration")
        presetID = defaults.string(forKey: "stagePreset") ?? StagePreset.defaultID
        includeMenus = defaults.bool(forKey: "includeMenus")
        setupDone = defaults.bool(forKey: "setupDone")
        setupDeferred = defaults.bool(forKey: "setupDeferred")
        setupPage = defaults.integer(forKey: "setupPage")
        permissionRequested = defaults.bool(forKey: "permissionRequested")
        automationEnabled = defaults.bool(forKey: "automationEnabled")
        shortcutSpecs = defaults.dictionary(forKey: "shortcuts") as? [String: String] ?? [:]
        if let data = defaults.data(forKey: "look"), let l = try? JSONDecoder().decode(StageLook.self, from: data) {
            look = l
        } else {
            look = StageLook()
        }
        if let data = defaults.data(forKey: "cards"), let style = try? JSONDecoder().decode(CardStyle.self, from: data) {
            cards = style
        } else {
            cards = CardStyle()
        }
        if let data = defaults.data(forKey: "customPresets"),
           let list = try? JSONDecoder().decode([StagePreset].self, from: data) {
            customPresets = list
        } else {
            customPresets = []
        }
    }

    func shortcut(for action: ShortcutAction) -> Shortcut? {
        guard let spec = shortcutSpecs[action.rawValue] else { return action.defaultShortcut }
        return spec.isEmpty ? nil : Shortcut(spec: spec)
    }

    func setShortcut(_ shortcut: Shortcut?, for action: ShortcutAction) {
        shortcutSpecs[action.rawValue] = shortcut?.spec ?? ""
    }

    func resetShortcuts() { shortcutSpecs = [:] }

    /// The action already using this shortcut, if any.
    func action(using shortcut: Shortcut, except: ShortcutAction? = nil) -> ShortcutAction? {
        ShortcutAction.allCases.first { $0 != except && self.shortcut(for: $0) == shortcut }
    }

    var allPresets: [StagePreset] { StagePreset.builtIn + customPresets }

    var preset: StagePreset {
        allPresets.first { $0.id == presetID } ?? StagePreset.builtIn.first { $0.id == StagePreset.defaultID }!
    }

    func makeCustom(name: String, width: Int, height: Int, hiDPI: Bool) -> StagePreset {
        StagePreset(id: "custom-\(UUID().uuidString.prefix(8))", name: name, width: width, height: height, hiDPI: hiDPI)
    }

    func nameInUse(_ name: String) -> Bool {
        allPresets.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    func removeCustom(id: String) {
        customPresets.removeAll { $0.id == id }
        if presetID == id { presetID = StagePreset.defaultID }
    }

    private func saveCustom() {
        if let data = try? JSONEncoder().encode(customPresets) {
            defaults.set(data, forKey: "customPresets")
        }
    }

    static func describeDelay(_ s: Double) -> String {
        s == 0 ? "Immediately" : (s < 1 ? "\(Int(s * 1000)) ms" : String(format: "%g s", s))
    }
}
