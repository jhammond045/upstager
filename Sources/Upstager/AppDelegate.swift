import AppKit
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let policy = Policy()
    let settings = StageSettings()
    let renderer = StageRenderer()
    let capture = StageCapture()
    let border = OnAirBorder()
    let toast = Toast()
    var hotKeys: HotKeys?
    var setupWindow: SetupWindow?
    var feedbackWindow: NSWindow?

    var statusItem: NSStatusItem!
    var stageDisplay: StageDisplay?
    var stageWindow: StageWindow?
    var previewPanel: PreviewPanel?
    var tickTimer: Timer?

    // MARK: Stage state

    var stageOn = false
    /// The window we asked capture for. Nil when nothing allowed is wanted.
    var target: WindowInfo?
    /// The window whose frames are actually on stage (confirmed by a frame). Status, outline
    /// and preview describe this one, never just the request.
    var shownWindow: WindowInfo?
    var held = false
    var pinned = false
    var manualCurtain = false
    var secureCurtain = false
    var lockCurtain = false
    /// Something on stage was blocked: covered until a newly allowed window is confirmed.
    var revoked = false
    var captureError: String?
    /// Problems with the stage itself (e.g. no virtual display), shown in the menu.
    var stageNotice: String?
    /// Shortcuts that are working, and those another app already owns.
    var registeredShortcuts: [ShortcutAction: Shortcut] = [:]
    var unavailableShortcuts: [ShortcutAction: Shortcut] = [:]
    var settingsWindow: SettingsWindow?
    var controlServer: ControlServer?
    /// "⌃⌥⌘C", or nil when the action has no working shortcut.
    func keys(_ action: ShortcutAction) -> String? { registeredShortcuts[action]?.display }

    // MARK: Focus following

    /// The most recent focused window that isn't Upstager's own.
    var lastFront: WindowInfo?
    /// The focused window when the menu was opened; menu commands act on it.
    var menuTarget: WindowInfo?
    var candidateKey: CGWindowID?
    var candidateSince = Date.distantPast
    static let tickInterval: TimeInterval = 0.1
    /// Focus must rest this long on something not allowed before the stage holds, so
    /// flicking through apps doesn't freeze and unfreeze the picture.
    static let holdDelay: TimeInterval = 0.15

    var mode: StageMode {
        if !stageOn { return .off }
        if manualCurtain { return .curtain(.manual) }
        if lockCurtain { return .curtain(.locked) }
        if secureCurtain { return .curtain(.secureInput) }
        if revoked { return .curtain(.revoked) }
        if captureError != nil, target != nil, shownWindow?.id != target?.id { return .error }
        if held { return shownWindow == nil ? .ready : .hold }
        guard let target else { return shownWindow == nil ? .ready : .hold }
        guard let shown = shownWindow else { return .ready }
        return shown.id == target.id ? .live : .switching
    }

    var effectiveFade: Double {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : settings.fadeDuration
    }

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: Self.statusWidth())
        statusItem.button?.setAccessibilityLabel("Upstager")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        renderer.fadeDuration = effectiveFade
        renderer.setCards(settings.cards)
        renderer.stageWidth = CGFloat(settings.preset.width)
        renderer.setLook(settings.look)
        capture.includeMenus = settings.includeMenus
        capture.onFrame = { [weak self] surface, windowID in
            self?.handleFrame(surface, windowID: windowID)
        }
        capture.onError = { [weak self] message in
            guard let self else { return }
            self.captureError = message
            // Frames have stopped: don't keep claiming the old picture is live.
            if !self.held, self.target != nil { self.shownWindow = nil }
            self.announce("Capture failed")
            self.refresh()
        }

        // The permission prompt comes from the walkthrough, after explaining why.
        if !CGPreflightScreenCaptureAccess() { log("no Screen Recording permission yet") }

        registerHotKeys()
        updateControlServer()
        observeSystem()
        lockCurtain = Self.screenIsLocked()
        if policy.showPreview { showPreview(true) }

        tickTimer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        refresh()
        if let folder = ProcessInfo.processInfo.environment["UPSTAGER_SETTINGS_SNAPSHOT_DIR"] {
            openSettings(tab: .general)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.settingsWindow?.snapshotTabs(to: folder, appearance: .aqua, suffix: "light")
                self?.settingsWindow?.snapshotTabs(to: folder, appearance: .darkAqua, suffix: "dark")
                NSApp.terminate(nil)
            }
        } else if let folder = ProcessInfo.processInfo.environment["UPSTAGER_SNAPSHOT_DIR"] {
            showSetup(page: 0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.setupWindow?.snapshotPages(to: folder, appearance: .aqua, suffix: "light")
                self?.setupWindow?.snapshotPages(to: folder, appearance: .darkAqua, suffix: "dark")
                log("snapshots written to \(folder)")
                NSApp.terminate(nil)
            }
        } else if !settings.setupDone && !settings.setupDeferred {
            showSetup(page: nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        capture.setTarget(nil)
        controlServer?.stop()
    }

    /// upstager:// URLs run the same commands as the command-line tool (see Control.swift):
    /// for Stream Deck, Raycast, Shortcuts and scripts.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "upstager" {
            log("url command: \(url.host ?? "")\(url.path)")
            handleURL(url)
        }
    }

    // MARK: Stage display

    var presetAspect: NSSize { NSSize(width: settings.preset.width, height: settings.preset.height) }

    func startStage(display ready: StageDisplay? = nil) {
        guard !stageOn else { return }
        resetPresentation()
        stageOn = true
        stageNotice = nil
        let preset = settings.preset
        capture.maxPixels = CGSize(width: preset.pixelWidth, height: preset.pixelHeight)
        let view = StageView(frame: NSRect(x: 0, y: 0, width: preset.width, height: preset.height), isPreview: false)
        renderer.add(view)
        if let display = ready ?? StageDisplay(preset: preset) {
            stageDisplay = display
            placeStageWindow(view: view, attempt: 0)
        } else {
            stageNotice = "Stage display unavailable for now: share the “Upstager Stage” window, or wait while Upstager retries."
            stageWindow = makeFallbackWindow(view: view)
            retryStageDisplay()
        }
        refresh()
        reevaluate()
    }

    /// macOS takes a moment to publish a new display as a screen.
    func placeStageWindow(view: StageView, attempt: Int) {
        guard stageOn, let display = stageDisplay else { return }
        if let screen = display.screen {
            stageWindow = StageWindow(view: view, screen: screen, aspect: presetAspect)
            log("stage window on display \(display.displayID) at \(screen.frame)")
            return
        }
        if attempt < 40 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self, weak display] in
                MainActor.assumeIsolated {
                    guard let display, self?.stageDisplay === display else { return }
                    self?.placeStageWindow(view: view, attempt: attempt + 1)
                }
            }
        } else {
            log("stage display never appeared as a screen; using a window")
            stageNotice = "Stage display didn't appear: share the “Upstager Stage” window instead."
            stageDisplay = nil
            stageWindow = makeFallbackWindow(view: view)
            retryStageDisplay()
        }
    }

    /// The stage as an ordinary window. Closing it turns the stage off.
    func makeFallbackWindow(view: StageView) -> StageWindow {
        let window = StageWindow(view: view, screen: nil, aspect: presetAspect)
        window.onClose = { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.stageOn, self.stageWindow === window else { return }
                self.stopStage()
                self.toast.show("Stage Off — turn it back on from the Upstager menu", symbol: "rectangle.on.rectangle.slash")
            }
        }
        return window
    }

    func stopStage() {
        guard stageOn else { return }
        stageOn = false
        displayRetry?.invalidate()
        displayRetry = nil
        stageNotice = nil
        resetPresentation()
        stageWindow?.orderOut(nil)
        if let view = stageWindow?.contentView as? StageView {
            renderer.remove(view)
        }
        stageWindow = nil
        stageDisplay = nil  // releasing it removes the virtual display
        refresh()
    }

    /// Back to a clean, covered stage. Saved rules and settings are kept.
    func resetPresentation() {
        capture.setTarget(nil)
        renderer.clear()
        target = nil
        shownWindow = nil
        held = false
        pinned = false
        revoked = false
        captureError = nil
        candidateKey = nil
    }

    var displayRetry: Timer?

    /// Creating the display can fail for a while, e.g. while displays sleep or the screen is
    /// locked. Keep trying (every 3 s at first, then every 30 s) for as long as the stage is a
    /// window, and switch over once it works.
    func retryStageDisplay() {
        guard displayRetry == nil else { return }
        var ticks = 0
        displayRetry = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.stageOn, self.stageDisplay == nil else {
                    timer.invalidate()
                    self?.displayRetry = nil
                    return
                }
                ticks += 1
                guard ticks <= 100 || ticks % 10 == 0 else { return }
                self.tryStageDisplayNow()
            }
        }
    }

    /// One attempt to move a window stage onto a real stage display. Also tried on wake and
    /// unlock, when it most often starts working again.
    func tryStageDisplayNow() {
        guard stageOn, stageDisplay == nil, stageWindow != nil, !Self.screenIsLocked(),
              let display = StageDisplay(preset: settings.preset) else { return }
        displayRetry?.invalidate()
        displayRetry = nil
        log("stage display available; leaving the fallback window")
        stopStage()
        startStage(display: display)
    }

    /// The real displays last seen, to notice monitors being plugged in or out.
    var physicalDisplays = Set(StageDisplay.physicalDisplays())

    // A replacement display can inherit other apps' windows from the old layout.
    // Only a new explicit request should put the stage back on the desktop.
    func endStageForDisplayChange(_ reason: String) {
        guard stageOn else { return }
        log("turning stage off: " + reason)
        stopStage()
        stageNotice = reason + " Turn Stage On to share again."
    }

    func physicalDisplaysChanged() {
        let now = Set(StageDisplay.physicalDisplays())
        guard now != physicalDisplays else { return }
        physicalDisplays = now
        endStageForDisplayChange("Connected displays changed.")
    }

    @objc func screensChanged() {
        physicalDisplaysChanged()
        guard let display = stageDisplay, let screen = display.screen, let window = stageWindow else { return }
        if window.frame != screen.frame {
            window.setFrame(screen.frame, display: true)
            log("stage window resized to \(screen.frame)")
        }
    }

    // MARK: Frames

    func handleFrame(_ surface: IOSurface, windowID: CGWindowID) {
        // Late frames from a superseded request, or anything while held, are dropped.
        guard stageOn, !held, let target, target.id == windowID else { return }
        renderer.show(surface: surface)
        if shownWindow?.id != target.id || revoked || captureError != nil {
            shownWindow = target
            revoked = false
            captureError = nil
            log("live (confirmed): \(target.label)")
            refresh()
        } else {
            shownWindow = target
        }
    }

    // MARK: Focus following

    func tick() {
        let secure = policy.passwordCurtain && IsSecureEventInputEnabled()
        if secure != secureCurtain {
            secureCurtain = secure
            log(secure ? "hidden: secure input" : "secure input ended")
            if secure { announce("Stage hidden, secure input active") }
            refresh()
        }

        var settled: WindowInfo??  // .some(nil) means "settled on nothing usable"
        let windows = Windows.onScreen()
        if let display = stageDisplay, stageWindow != nil,
           Windows.hasOtherWindow(in: CGDisplayBounds(display.displayID), windows: windows) {
            endStageForDisplayChange("Another app’s window moved onto the stage.")
        }
        switch Windows.frontmost(in: windows) {
        case .ownApp:
            break
        case .none:
            settled = debounce(key: 0, delay: Self.holdDelay) ? .some(nil) : nil
        case .window(let w):
            lastFront = w
            let delay = willGoLive(w) ? settings.switchDelay : Self.holdDelay
            settled = debounce(key: w.id, delay: delay) ? .some(w) : nil
        }
        if let settled, !pinned, stageOn {
            decide(settled)
        }

        // Follow the live window as it moves or resizes; notice when it closes.
        if stageOn, let t = target, !held {
            if let fresh = Windows.lookup(t.id) {
                if fresh.frame != t.frame || fresh.title != t.title {
                    target = fresh
                    if shownWindow?.id == fresh.id { shownWindow = fresh }
                    capture.setTarget(fresh)
                }
            } else {
                log("stage window \(t.id) closed or hidden; holding")
                pinned = false
                hold()
            }
        }
        updateBorder()
    }

    /// True once focus has rested on the same key for `delay` seconds and the stage
    /// disagrees with it.
    func debounce(key: CGWindowID, delay: TimeInterval) -> Bool {
        let now = Date()
        if candidateKey != key {
            candidateKey = key
            candidateSince = now
        }
        return now.timeIntervalSince(candidateSince) >= delay && needsDecision(key)
    }

    func needsDecision(_ key: CGWindowID) -> Bool {
        if key == 0 { return !held && target != nil }
        return target?.id != key || held
    }

    func willGoLive(_ w: WindowInfo) -> Bool {
        policy.allows(w) && !isOnStageDisplay(w)
    }

    func decide(_ w: WindowInfo?) {
        guard let w, willGoLive(w) else {
            hold()
            return
        }
        goLive(w)
    }

    func goLive(_ w: WindowInfo) {
        let changed = target?.id != w.id || held
        if target?.id != w.id, shownWindow != nil {
            renderer.beginCrossfade()
        }
        if target?.id != w.id { captureError = nil }
        target = w
        held = false
        capture.setTarget(w)
        if changed {
            log("requested: \(w.label)")
            refresh()
        }
    }

    /// Focus moved to something not allowed: keep a frozen copy of the last frame.
    func hold() {
        guard !held, target != nil else { return }
        if shownWindow == nil {
            // Nothing confirmed yet: just stop asking.
            target = nil
            capture.setTarget(nil)
        } else {
            held = true
            renderer.freeze()
            log("hold")
        }
        refresh()
    }

    /// Something on stage (live, switching or frozen) was blocked: cover the stage now and
    /// forget every picture of it.
    func revoke() {
        log("revoked: stage covered")
        resetPresentation()
        revoked = true
        announce("Stage hidden")
        refresh()
    }

    func isOnStageDisplay(_ w: WindowInfo) -> Bool {
        guard let id = stageDisplay?.displayID else { return false }
        return Windows.display(for: w.frame) == id
    }

    /// Apply a rule change right away: anything on stage that is no longer allowed is
    /// covered at once (even when pinned), then the stage follows focus again.
    func reevaluate() {
        guard stageOn else { refresh(); return }
        for w in [target, shownWindow].compactMap({ $0 }) where !policy.allows(w) {
            revoke()
            break
        }
        if !pinned {
            if case .window(let w) = Windows.frontmost() { decide(w) } else if let w = lastFront { decide(w) }
        }
        refresh()
    }

    // MARK: Presentation

    func refresh() {
        let m = mode
        renderer.setMode(m)
        updateBorder()
        updateStatusItem(m)
        updatePreviewStatus(m)
        settingsChanged()
    }

    func updateBorder() {
        guard policy.showBorder, stageOn, mode == .live, let shown = shownWindow else {
            border.hide()
            return
        }
        border.show(around: shown.frame, pinned: pinned)
    }

    var hasAllowedSomething: Bool { policy.hasAnythingAllowed }

    /// One line describing what is on stage, for the menu header, preview and VoiceOver.
    func stateLine(_ m: StageMode) -> String {
        switch m {
        case .off: return "Stage Off"
        case .ready:
            if let t = target { return "Starting — \(t.appName)" }
            return hasAllowedSomething ? "Ready — Focus an Allowed Window" : "Ready — Allow a Window to Begin"
        case .live: return (pinned ? "Pinned — " : "Live — ") + (shownWindow?.appName ?? "?")
        case .switching: return "Switching to \(target?.appName ?? "?")…"
        case .hold: return "Frozen — \(shownWindow?.appName ?? "?")"
        case .curtain(.manual): return "Stage Hidden"
        case .curtain(.secureInput): return "Stage Hidden — Secure Input Active"
        case .curtain(.locked): return "Stage Hidden — Screen Locked"
        case .curtain(.revoked): return "Stage Hidden — Window Blocked"
        case .error: return "Capture Failed — \(target?.appName ?? "?")"
        }
    }

    static let statusWords = ["LIVE", "PINNED", "FROZEN", "HIDDEN", "READY", "ERROR", "OFF"]
    /// One indicator per state, with distinct shapes for people who can't tell the colours apart.
    static let indicators = ["●", "◆", "■", "◐", "▲"]
    static let statusFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)

    /// Wide enough for the longest state word, so the menu bar doesn't shift.
    static func statusWidth() -> CGFloat {
        // Glyph plus a state dot only: a wide item gets hidden behind the notch on MacBooks.
        let dot = indicators.map { ($0 as NSString).size(withAttributes: [.font: statusFont]).width }.max() ?? 8
        return ceil(18 + 2 + dot + 8)
    }

    /// The state's indicator and colour; idle states show none.
    func statusIndicator(_ m: StageMode) -> (String, NSColor) {
        switch m {
        case .off, .ready: return ("●", .clear)
        case .live, .switching: return pinned ? ("◆", .systemBlue) : ("●", .systemRed)
        case .hold: return ("■", .systemOrange)
        case .curtain: return ("◐", .systemPurple)
        case .error: return ("▲", .systemYellow)
        }
    }

    func updateStatusItem(_ m: StageMode) {
        guard let button = statusItem?.button else { return }
        let (shape, color) = statusIndicator(m)
        // The state in words is in the tooltip, the menu header and VoiceOver.
        let title = NSAttributedString(string: shape, attributes: [.foregroundColor: color, .font: Self.statusFont])
        if let glyph = Self.glyph("menubar") {
            button.image = glyph
            button.imagePosition = .imageLeading
        }
        button.attributedTitle = title
        let line = stateLine(m)
        button.toolTip = "Upstager — \(line)"
        button.setAccessibilityValue(line)
    }

    func updatePreviewStatus(_ m: StageMode) {
        guard let preview = previewPanel else { return }
        let name = shownWindow?.label ?? target?.label ?? ""
        let (symbol, text, tint): (String, String, NSColor) = {
            switch m {
            case .off: return ("power", "Stage Off — Turn On from the Menu", .secondaryLabelColor)
            case .ready:
                if let t = target { return ("hourglass", "Starting — \(t.label)", .secondaryLabelColor) }
                return hasAllowedSomething
                    ? ("hand.point.up.left", "Focus an allowed window to go live", .secondaryLabelColor)
                    : ("hand.point.up.left", keys(.toggleWindow).map { "Focus a window and press \($0)" } ?? "Focus a window and allow it from the menu", .secondaryLabelColor)
            case .live: return pinned ? ("pin.fill", "Pinned — \(name)", .systemBlue) : ("record.circle", "Live — \(name)", .systemRed)
            case .switching: return ("arrow.triangle.2.circlepath", "Switching to \(target?.label ?? "")…", .systemRed)
            case .hold: return ("pause.circle", "Frozen — \(name)", .systemOrange)
            case .curtain(let reason):
                let why: String = {
                    switch reason {
                    case .manual:
                        let key = keys(.toggleHidden)
                        if target != nil { return "Ready to Resume — \(name)" + (key.map { "  (\($0))" } ?? "") }
                        return key.map { "Resume with \($0)" } ?? "Reveal from the Menu"
                    case .secureInput: return "Secure Input Active"
                    case .locked: return "Screen Locked"
                    case .revoked: return "Window Blocked — Focus an Allowed Window"
                    }
                }()
                return ("eye.slash", "Hidden — \(why)", .systemPurple)
            case .error: return ("exclamationmark.triangle", "Capture Failed — Retry from the Menu", .systemYellow)
            }
        }()
        preview.setStatus(symbol: symbol, text: text, tint: tint, badge: policy.mode == .anyExceptBlocked ? "All Apps" : nil)
    }

    /// Menu-bar template glyph from the app bundle (tinted by macOS), or nil before branding exists.
    static var glyphCache: [String: NSImage] = [:]
    static func glyph(_ name: String) -> NSImage? {
        if let cached = glyphCache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        if let retina = Bundle.main.url(forResource: name + "@2x", withExtension: "png"),
           let rep = NSImageRep(contentsOf: retina) {
            rep.size = NSSize(width: 18, height: 18)
            image.addRepresentation(rep)
        }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        image.accessibilityDescription = "Upstager"
        glyphCache[name] = image
        return image
    }

    func showPreview(_ show: Bool) {
        if show {
            if previewPanel == nil {
                let view = StageView(frame: NSRect(x: 0, y: 0, width: 340, height: 191), isPreview: true)
                renderer.add(view)
                let panel = PreviewPanel(view: view, aspect: presetAspect)
                panel.onClose = { [weak self] in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.renderer.remove(view)
                        self.previewPanel = nil
                        self.policy.showPreview = false
                    }
                }
                previewPanel = panel
                updatePreviewStatus(mode)
            }
            previewPanel?.orderFrontRegardless()
        } else {
            previewPanel?.close()
        }
    }

    func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }

    /// The walkthrough. nil resumes where the user left off.
    func showSetup(page: Int?) {
        if setupWindow == nil {
            let w = SetupWindow()
            w.status = { [weak self] in self?.setupStatus() ?? SetupStatus() }
            w.requestPermission = { [weak self] in
                self?.settings.permissionRequested = true
                log("asking for Screen Recording permission")
                _ = CGRequestScreenCaptureAccess()
            }
            w.retryCapture = { [weak self] in self?.retryCapture() }
            w.turnStageOn = { [weak self] in self?.startStage() }
            w.attachStage = { [weak self] view in self?.renderer.add(view) }
            w.detachStage = { [weak self] view in self?.renderer.remove(view) }
            w.pageChanged = { [weak self] page in self?.settings.setupPage = page }
            w.onFinish = { [weak self] in
                guard let self else { return }
                if !self.settings.setupDone {
                    self.settings.setupDone = true
                    self.toast.show("Upstager is ready in your menu bar.", symbol: "checkmark.circle")
                }
            }
            w.onLater = { [weak self] in self?.settings.setupDeferred = true }
            w.onClose = { [weak self] in
                guard let self else { return }
                // The rehearsal replaces the floating preview on first run; bring it back.
                if self.policy.showPreview { self.previewPanel?.orderFrontRegardless() }
            }
            setupWindow = w
        }
        if !settings.setupDone { previewPanel?.orderOut(nil) }
        setupWindow?.present(page: page.flatMap { SetupWindow.Page(rawValue: $0) })
    }

    func setupStatus() -> SetupStatus {
        SetupStatus(
            permission: CGPreflightScreenCaptureAccess(),
            permissionRequested: settings.permissionRequested,
            mode: mode,
            targetName: target?.appName,
            shownName: shownWindow?.appName,
            stageOn: stageOn,
            usesWindow: stageOn && stageDisplay == nil,
            shortcutAllow: registeredShortcuts[.toggleWindow],
            shortcutHide: registeredShortcuts[.hide],
            shortcutReveal: registeredShortcuts[.toggleHidden],
            aspect: presetAspect,
            setupDone: settings.setupDone,
            savedPage: settings.setupPage
        )
    }

    // MARK: Hotkeys

    /// (Re)registers every shortcut from settings. Called at launch and after any change.
    func registerHotKeys() {
        let keys = hotKeys ?? HotKeys()
        hotKeys = keys
        keys.unregisterAll()
        registeredShortcuts = [:]
        unavailableShortcuts = [:]
        guard !hotKeysSuspended else { return }
        for action in ShortcutAction.allCases {
            guard let shortcut = settings.shortcut(for: action) else { continue }
            let ok = keys.register(shortcut) { [weak self] in
                MainActor.assumeIsolated { self?.runShortcut(action) }
            }
            if ok { registeredShortcuts[action] = shortcut } else { unavailableShortcuts[action] = shortcut }
        }
        refresh()
    }

    /// While a shortcut is being recorded, Upstager's own hotkeys must not swallow the keys.
    var hotKeysSuspended = false {
        didSet { if hotKeysSuspended != oldValue { registerHotKeys() } }
    }

    func runShortcut(_ action: ShortcutAction) {
        switch action {
        case .toggleHidden: toggleHidden()
        case .hide: hideStage()
        case .pin: togglePin()
        case .toggleWindow: hotkeyToggleWindow()
        case .toggleApp: hotkeyToggleApp()
        case .preview: togglePreview()
        case .stage: toggleStage()
        case .settings: openSettings(tab: nil)
        }
    }

    /// The window a hotkey should act on: whatever is focused right now.
    func focusedWindowNow() -> WindowInfo? {
        switch Windows.frontmost() {
        case .window(let w): lastFront = w; return w
        case .ownApp: return lastFront
        case .none: return nil
        }
    }

    // MARK: Actions

    /// Hide or reveal. Hiding is instant; revealing shows only what is allowed now.
    @objc func toggleHidden() {
        if manualCurtain {
            manualCurtain = false
            if case .curtain(let reason) = mode {
                let why = reason == .secureInput ? "Secure input active" : reason == .locked ? "Screen locked" : "Window blocked"
                toast.show("Still hidden — \(why)", symbol: "eye.slash")
                announce("Still hidden — \(why)")
            } else {
                toast.show("Stage revealed", symbol: "eye")
                announce("Stage revealed")
            }
        } else {
            manualCurtain = true
            renderer.cancelCrossfade()
            toast.show("Stage hidden", symbol: "eye.slash")
            announce("Stage hidden")
        }
        refresh()
    }

    /// Only ever hides: pressing it twice never reveals anything.
    @objc func hideStage() {
        guard !manualCurtain else { return }
        toggleHidden()
    }

    @objc func togglePin() {
        if pinned {
            pinned = false
            toast.show("Following allowed windows")
            reevaluate()
            return
        }
        guard mode == .live, let shown = shownWindow else {
            toast.show("No live window to pin")
            return
        }
        pinned = true
        toast.show("Pinned — \(shown.appName)", symbol: "pin")
        refresh()
    }

    func hotkeyToggleWindow() {
        guard let w = focusedWindowNow() else { toast.show("No Window Selected"); return }
        toggleWindow(w)
    }

    func hotkeyToggleApp() {
        guard let w = focusedWindowNow() else { toast.show("No Window Selected"); return }
        toggleApp(w)
    }

    @objc func menuToggleWindow() {
        guard let w = menuTarget else { return }
        toggleWindow(w)
    }

    @objc func menuToggleApp() {
        guard let w = menuTarget else { return }
        toggleApp(w)
    }

    @objc func menuToggleBlockApp() {
        guard let w = menuTarget, let bundle = w.bundleID else { return }
        if policy.isBlocked(app: bundle) {
            policy.unblockApp(bundle)
            toast.show("App unblocked — \(w.appName)", symbol: "checkmark.circle")
        } else {
            policy.blockApp(bundle)
            toast.show("App blocked — \(w.appName)", symbol: "hand.raised")
        }
        reevaluate()
    }

    func toggleWindow(_ w: WindowInfo) {
        if policy.allows(w) {
            policy.blockWindow(w)
            toast.show("Window blocked — \(w.appName)", symbol: "hand.raised")
        } else {
            if policy.isBlocked(app: w.bundleID) {
                guard confirm(
                    title: "Allow this \(w.appName) window?",
                    text: "\(w.appName) is blocked. Only this window will be allowed, until Upstager quits. Everything it shows can appear on stage.",
                    button: "Allow This Window"
                ) else { return }
            }
            policy.allowWindow(w)
            toast.show("Window allowed — \(w.appName)", symbol: "checkmark.circle")
        }
        reevaluate()
    }

    func toggleApp(_ w: WindowInfo) {
        guard let bundle = w.bundleID else { toast.show("Can't identify that app"); return }
        if policy.allowedApps.contains(bundle) {
            policy.removeAllowedApp(bundle)
            toast.show(policy.allows(w)
                ? "Removed from Allowed Apps — \(w.appName) still appears in All Apps Mode"
                : "Removed from Allowed Apps — \(w.appName)")
        } else {
            let browser = Policy.browsers.contains(bundle)
            let blocked = policy.isBlocked(app: bundle)
            if browser || blocked {
                let why = browser
                    ? "Every \(w.appName) window and tab can appear on stage when focused, including private ones. Upstager can't tell tabs apart. To show one window, use Allow This Window instead."
                    : "\(w.appName) is blocked. Allowing it lets every \(w.appName) window appear on stage when focused."
                guard confirm(title: "Always allow \(w.appName)?", text: why, button: "Always Allow") else { return }
            }
            policy.allowApp(bundle)
            toast.show("Always allowed — \(w.appName)", symbol: "checkmark.circle")
        }
        reevaluate()
    }

    func confirm(title: String, text: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        // These all widen what can appear on stage, so Return means Cancel.
        let cancel = alert.addButton(withTitle: "Cancel")
        let ok = alert.addButton(withTitle: button)
        cancel.keyEquivalent = "\r"
        ok.keyEquivalent = ""
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    @objc func togglePreview() {
        policy.showPreview = previewPanel == nil
        showPreview(policy.showPreview)
    }

    @objc func toggleStage() {
        if stageOn { stopStage() } else { startStage() }
    }

    @objc func toggleBorder() {
        policy.showBorder.toggle()
        updateBorder()
    }

    @objc func togglePasswordCurtain() {
        policy.passwordCurtain.toggle()
    }

    @objc func toggleIncludeMenus() {
        if !settings.includeMenus {
            guard confirm(
                title: "Include menus and dialogs?",
                text: "Menus, popovers and dialogs of the app on stage will appear too. So can other windows of that app if they open over the shared window. Leave this off for the strictest privacy.",
                button: "Include Menus and Dialogs"
            ) else { return }
        }
        settings.includeMenus.toggle()
        capture.includeMenus = settings.includeMenus
    }

    @objc func setModeAllowList() {
        policy.mode = .allowList
        reevaluate()
    }

    @objc func setModeAnyExceptBlocked() {
        guard policy.mode != .anyExceptBlocked else { return }
        guard confirm(
            title: "Allow all unblocked apps?",
            text: "Any window you focus can appear on stage, including private browser tabs, email and chats. Blocked apps stay excluded unless you allow an individual window.",
            button: "Allow All Unblocked Apps"
        ) else { return }
        policy.mode = .anyExceptBlocked
        reevaluate()
    }

    @objc func removeAllowedApp(_ sender: NSMenuItem) {
        guard let bundle = sender.representedObject as? String else { return }
        policy.removeAllowedApp(bundle)
        reevaluate()
    }

    @objc func removeBlockedApp(_ sender: NSMenuItem) {
        guard let bundle = sender.representedObject as? String else { return }
        policy.unblockApp(bundle)
        reevaluate()
    }

    @objc func removeWindowException(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? CGWindowID else { return }
        policy.removeWindowException(id)
        reevaluate()
    }

    @objc func restoreDefaultBlocks() {
        policy.restoreDefaultBlocks()
        toast.show("Default blocks restored")
        reevaluate()
    }

    @objc func retryCapture() {
        captureError = nil
        capture.retry()
        refresh()
    }

    @objc func openScreenRecordingSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    /// "How to Share…": the sharing page, or permission first if that's missing.
    @objc func openSetup() { showSetup(page: CGPreflightScreenCaptureAccess() ? 3 : 1) }

    @objc func showPermissionSetup() { showSetup(page: 1) }

    @objc func showSettings() { openSettings(tab: nil) }

    @objc func openShortcutSettings() { openSettings(tab: .shortcuts) }

    @objc func openLookSettings() { openSettings(tab: .presentation) }

    func openSettings(tab: SettingsTab?) {
        if settingsWindow == nil { settingsWindow = SettingsWindow(app: self) }
        settingsWindow?.present(tab: tab)
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let m = mode
        // Upstager's menu doesn't take focus, so the frontmost app is still the user's.
        switch Windows.frontmost() {
        case .window(let w): menuTarget = w
        case .ownApp: menuTarget = lastFront
        case .none: menuTarget = nil
        }

        menu.addItem(disabled(truncate(stateLine(m)), symbol: nil))
        if policy.mode == .anyExceptBlocked {
            menu.addItem(disabled("All Apps Mode — Anything Not Blocked Can Appear", symbol: "exclamationmark.triangle"))
        }
        if !CGPreflightScreenCaptureAccess() {
            menu.addItem(item("Allow Screen Recording…", #selector(showPermissionSetup), symbol: "lock.shield"))
        } else if stageOn, m == .ready || m == .off {
            menu.addItem(disabled(stageDisplay != nil
                ? "Share “Upstager Stage” in Your Call"
                : "Share the Window “Upstager Stage”", symbol: nil))
        }
        if let captureError {
            menu.addItem(disabled("Capture failed: " + truncate(captureError, 48), symbol: "exclamationmark.triangle"))
            menu.addItem(item("Retry Capture", #selector(retryCapture), symbol: "arrow.clockwise"))
        }
        if let stageNotice {
            menu.addItem(disabled(truncate(stageNotice), symbol: "exclamationmark.triangle"))
        }
        if !unavailableShortcuts.isEmpty {
            let parent = NSMenuItem(title: "Unavailable Shortcuts", action: nil, keyEquivalent: "")
            parent.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
            let sub = NSMenu()
            for action in ShortcutAction.allCases {
                guard let s = unavailableShortcuts[action] else { continue }
                sub.addItem(disabled("\(s.display) — Used by Another App", symbol: nil))
            }
            sub.addItem(.separator())
            sub.addItem(item("Change Shortcuts…", #selector(openShortcutSettings)))
            parent.submenu = sub
            menu.addItem(parent)
        }

        menu.addItem(.separator())
        menu.addItem(item(manualCurtain ? "Reveal Stage" : "Hide Stage", #selector(toggleHidden),
                          action: .toggleHidden, symbol: manualCurtain ? "eye" : "eye.slash"))
        let pin = item(pinned ? "Unpin Window" : "Pin Live Window", #selector(togglePin), action: .pin, symbol: "pin")
        pin.isEnabled = pinned || m == .live
        menu.addItem(pin)
        menu.addItem(item(previewPanel == nil ? "Show Preview" : "Hide Preview", #selector(togglePreview),
                          action: .preview, symbol: "rectangle.inset.filled"))

        menu.addItem(.separator())
        if let w = menuTarget {
            menu.addItem(disabled("Focused Window — " + truncate(w.label, 44), symbol: nil))
            menu.addItem(item(policy.allows(w) ? "Block This Window for This Session" : "Allow This Window for This Session",
                              #selector(menuToggleWindow), action: .toggleWindow))
            if let bundle = w.bundleID {
                menu.addItem(item(policy.allowedApps.contains(bundle) ? "Remove \(w.appName) from Allowed Apps" : "Always Allow \(w.appName)…",
                                  #selector(menuToggleApp), action: .toggleApp))
                menu.addItem(item(policy.isBlocked(app: bundle) ? "Unblock \(w.appName)" : "Block \(w.appName)",
                                  #selector(menuToggleBlockApp)))
            }
        } else {
            menu.addItem(disabled("No Window Selected", symbol: nil))
        }

        menu.addItem(.separator())
        menu.addItem(sharingRulesMenu())
        menu.addItem(stageSizeMenu())
        menu.addItem(stageSettingsMenu())
        menu.addItem(item("How to Share…", #selector(openSetup)))
        menu.addItem(item("Send Feedback…", #selector(openFeedback), symbol: "bubble.left"))
        menu.addItem(item("Report an Issue…", #selector(reportIssue), symbol: "arrow.up.right.square"))
        let settingsItem = item("Settings…", #selector(showSettings), action: .settings)
        if settingsItem.keyEquivalent.isEmpty { settingsItem.keyEquivalent = ","; settingsItem.keyEquivalentModifierMask = .command }
        menu.addItem(settingsItem)

        menu.addItem(.separator())
        menu.addItem(item(stageOn ? "Turn Stage Off" : "Turn Stage On", #selector(toggleStage)))
        let quitItem = NSMenuItem(title: "Quit Upstager", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    func sharingRulesMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Sharing Rules", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.addItem(item("Only Allowed Apps and Windows", #selector(setModeAllowList), checked: policy.mode == .allowList))
        sub.addItem(item("Share All Apps Except Blocked Apps…", #selector(setModeAnyExceptBlocked), checked: policy.mode == .anyExceptBlocked))
        sub.addItem(.separator())
        sub.addItem(item("Include Menus and Dialogs…", #selector(toggleIncludeMenus), checked: settings.includeMenus))
        sub.addItem(item("Hide Stage During Secure Input", #selector(togglePasswordCurtain), checked: policy.passwordCurtain))
        sub.addItem(.separator())
        sub.addItem(appListItem("Allowed Apps", policy.allowedApps, #selector(removeAllowedApp(_:))))
        sub.addItem(appListItem("Blocked Apps", policy.blockedApps, #selector(removeBlockedApp(_:))))
        sub.addItem(windowExceptionsItem())
        sub.addItem(item("Restore Default Blocks", #selector(restoreDefaultBlocks)))
        parent.submenu = sub
        return parent
    }

    func stageSettingsMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Stage Settings", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.addItem(switchDelayMenu())
        sub.addItem(fadeMenu())
        sub.addItem(item("Highlight Live Window", #selector(toggleBorder), checked: policy.showBorder))
        sub.addItem(.separator())
        sub.addItem(item("Margin, Shadow and Background…", #selector(openLookSettings)))
        parent.submenu = sub
        return parent
    }

    func stageSizeMenu() -> NSMenuItem {
        let parent = NSMenuItem(title: "Stage Size · \(settings.preset.name)", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for p in StagePreset.builtIn {
            sub.addItem(presetItem(p))
        }
        if !settings.customPresets.isEmpty {
            sub.addItem(.separator())
            for p in settings.customPresets { sub.addItem(presetItem(p)) }
        }
        sub.addItem(.separator())
        sub.addItem(item("Add Custom Size…", #selector(newCustomPreset)))
        if !settings.customPresets.isEmpty {
            let remove = NSMenuItem(title: "Remove Custom Size", action: nil, keyEquivalent: "")
            let removeMenu = NSMenu()
            for p in settings.customPresets {
                let it = item(p.label, #selector(removeCustomPreset(_:)))
                it.representedObject = p.id
                removeMenu.addItem(it)
            }
            remove.submenu = removeMenu
            sub.addItem(remove)
        }
        parent.submenu = sub
        return parent
    }

    func presetItem(_ p: StagePreset) -> NSMenuItem {
        let it = item(p.label, #selector(choosePreset(_:)), checked: p.id == settings.presetID)
        it.representedObject = p.id
        it.toolTip = p.detail
        return it
    }

    func switchDelayMenu() -> NSMenuItem {
        let current = settings.switchDelay
        let parent = NSMenuItem(title: "Window Switch Delay · \(StageSettings.describeDelay(current))", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.addItem(disabled("Time a window must stay focused before it goes on stage", symbol: nil))
        sub.addItem(disabled("The previous window stays live until then", symbol: nil))
        var matched = false
        for d in StageSettings.switchDelayChoices {
            let on = abs(d - current) < 0.001
            matched = matched || on
            let it = item(StageSettings.describeDelay(d), #selector(chooseSwitchDelay(_:)), checked: on)
            it.representedObject = d
            sub.addItem(it)
        }
        sub.addItem(.separator())
        sub.addItem(item(matched ? "Custom…" : "Custom (\(StageSettings.describeDelay(current)))…",
                         #selector(customSwitchDelay), checked: !matched))
        parent.submenu = sub
        return parent
    }

    func fadeMenu() -> NSMenuItem {
        let current = settings.fadeDuration
        let name = StageSettings.fadeChoices.first { abs($0.1 - current) < 0.001 }?.0 ?? String(format: "%g s", current)
        let parent = NSMenuItem(title: "Window Transition · \(name)", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            sub.addItem(disabled("Off while Reduce Motion is on", symbol: nil))
        }
        for (label, d) in StageSettings.fadeChoices {
            let it = item(d == 0 ? label : "\(label) (\(StageSettings.describeDelay(d)))",
                          #selector(chooseFade(_:)), checked: abs(d - current) < 0.001)
            it.representedObject = d
            sub.addItem(it)
        }
        parent.submenu = sub
        return parent
    }

    // MARK: Stage size

    @objc func choosePreset(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let preset = settings.allPresets.first(where: { $0.id == id }) else { return }
        switchPreset(to: preset)
    }

    /// The choice is saved only once macOS accepts it.
    @discardableResult
    func switchPreset(to preset: StagePreset) -> Bool {
        if let display = stageDisplay {
            let previous = display.preset
            guard display.apply(preset) else {
                display.apply(previous)
                toast.show("Couldn't change stage size. Previous size restored.", symbol: "exclamationmark.triangle", isError: true)
                return false
            }
        } else if let window = stageWindow {
            let aspect = NSSize(width: preset.width, height: preset.height)
            window.contentAspectRatio = aspect
            window.setContentSize(NSSize(width: 960, height: 960 * aspect.height / aspect.width))
        }
        settings.presetID = preset.id
        renderer.stageWidth = CGFloat(preset.width)
        capture.maxPixels = CGSize(width: preset.pixelWidth, height: preset.pixelHeight)
        previewPanel?.fitAspect(presetAspect)
        toast.show("Stage Size — \(preset.label)")
        return true
    }

    @objc func newCustomPreset() {
        let base = settings.preset
        var nameText = ""
        var widthText = "\(base.width)"
        var heightText = "\(base.height)"
        var hiDPIOn = base.hiDPI
        var problem: String?

        while true {
            let name = NSTextField(string: nameText)
            name.placeholderString = "e.g. Portrait"
            let width = NSTextField(string: widthText)
            let height = NSTextField(string: heightText)
            let hiDPI = NSButton(checkboxWithTitle: "HiDPI (2× pixels, sharper text)", target: nil, action: nil)
            hiDPI.state = hiDPIOn ? .on : .off
            let grid = NSGridView(views: [
                [NSTextField(labelWithString: "Name:"), name],
                [NSTextField(labelWithString: "Width (pt):"), width],
                [NSTextField(labelWithString: "Height (pt):"), height],
                [NSGridCell.emptyContentView, hiDPI],
            ])
            grid.column(at: 1).width = 200
            grid.rowSpacing = 8
            grid.frame = NSRect(x: 0, y: 0, width: 300, height: 120)

            let alert = NSAlert()
            alert.messageText = "Add Custom Size"
            if let problem {
                alert.alertStyle = .warning
                alert.informativeText = problem
            } else {
                alert.informativeText = "Sizes are in points; HiDPI doubles the pixels. Viewers see the stage scaled to fit. Now: \(base.detail)."
            }
            alert.accessoryView = grid
            alert.addButton(withTitle: "Add and Use")
            alert.addButton(withTitle: "Cancel")
            alert.window.initialFirstResponder = name
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }

            nameText = name.stringValue.trimmingCharacters(in: .whitespaces)
            widthText = width.stringValue.trimmingCharacters(in: .whitespaces)
            heightText = height.stringValue.trimmingCharacters(in: .whitespaces)
            hiDPIOn = hiDPI.state == .on
            let w = Int(widthText) ?? 0
            let h = Int(heightText) ?? 0
            if nameText.isEmpty { nameText = "Custom \(w) × \(h)" }
            if let issue = StagePreset.validate(width: w, height: h, hiDPI: hiDPIOn) {
                problem = issue
                continue
            }
            if settings.nameInUse(nameText) {
                problem = "A size named “\(nameText)” already exists. Choose another name."
                continue
            }
            let preset = settings.makeCustom(name: nameText, width: w, height: h, hiDPI: hiDPIOn)
            settings.customPresets.append(preset)
            if !switchPreset(to: preset) {
                settings.customPresets.removeAll { $0.id == preset.id }
            }
            return
        }
    }

    @objc func removeCustomPreset(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        let wasCurrent = settings.presetID == id
        settings.removeCustom(id: id)
        if wasCurrent { switchPreset(to: settings.preset) }
    }

    @objc func chooseSwitchDelay(_ sender: NSMenuItem) {
        guard let d = sender.representedObject as? Double else { return }
        settings.switchDelay = d
    }

    @objc func customSwitchDelay() {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimum = 0
        formatter.maximum = 10
        formatter.maximumFractionDigits = 2
        let field = NSTextField(string: formatter.string(from: NSNumber(value: settings.switchDelay)) ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 80, height: 24)
        let unit = NSTextField(labelWithString: "seconds")
        let row = NSStackView(views: [field, unit])
        row.frame = NSRect(x: 0, y: 0, width: 200, height: 24)
        var problem: String?
        while true {
            let alert = NSAlert()
            alert.messageText = "Window Switch Delay"
            alert.informativeText = problem ?? "How long a window must stay focused before it goes on stage (0 to 10 seconds)."
            if problem != nil { alert.alertStyle = .warning }
            alert.accessoryView = row
            alert.addButton(withTitle: "Set")
            alert.addButton(withTitle: "Cancel")
            alert.window.initialFirstResponder = field
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            if let n = formatter.number(from: field.stringValue.trimmingCharacters(in: .whitespaces)) {
                settings.switchDelay = n.doubleValue
                return
            }
            problem = "Enter a number of seconds from 0 to 10."
        }
    }

    @objc func chooseFade(_ sender: NSMenuItem) {
        guard let d = sender.representedObject as? Double else { return }
        settings.fadeDuration = d
        renderer.fadeDuration = effectiveFade
    }

    // MARK: Menu helpers

    func item(_ title: String, _ selector: Selector, action shortcut: ShortcutAction? = nil, checked: Bool = false, symbol: String? = nil) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        // Show a shortcut only if it was actually registered.
        if let shortcut, let (key, mods) = registeredShortcuts[shortcut]?.menuKeyEquivalent {
            it.keyEquivalent = key
            it.keyEquivalentModifierMask = mods
        }
        it.target = self
        it.state = checked ? .on : .off
        if let symbol { it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return it
    }

    func disabled(_ title: String, symbol: String?) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.isEnabled = false
        if let symbol { it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return it
    }

    func appListItem(_ title: String, _ bundles: Set<String>, _ remove: Selector) -> NSMenuItem {
        let parent = NSMenuItem(title: "\(title) (\(bundles.count))", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        if bundles.isEmpty {
            sub.addItem(disabled("None", symbol: nil))
        } else {
            sub.addItem(disabled("Choose an App to Remove It from This List", symbol: nil))
            for bundle in bundles.sorted(by: { appName($0) < appName($1) }) {
                let it = item(appName(bundle), remove)
                it.representedObject = bundle
                it.toolTip = bundle
                sub.addItem(it)
            }
        }
        parent.submenu = sub
        return parent
    }

    func windowExceptionsItem() -> NSMenuItem {
        let all = policy.allowedWindows.map { ($0.value, true) } + policy.blockedWindows.map { ($0.value, false) }
        let parent = NSMenuItem(title: "Window Exceptions This Session (\(all.count))", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        if all.isEmpty {
            sub.addItem(disabled("None", symbol: nil))
        } else {
            sub.addItem(disabled("Choose One to Remove It", symbol: nil))
            for (w, allowed) in all.sorted(by: { $0.0.label < $1.0.label }) {
                let it = item((allowed ? "Allowed: " : "Blocked: ") + truncate(w.label, 50), #selector(removeWindowException(_:)))
                it.representedObject = w.id
                sub.addItem(it)
            }
        }
        parent.submenu = sub
        return parent
    }

    func appName(_ bundle: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else {
            return Policy.knownNames[bundle] ?? bundle
        }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    func truncate(_ s: String, _ n: Int = 60) -> String {
        s.count > n ? String(s.prefix(n - 1)) + "…" : s
    }

    // MARK: System events

    func observeSystem() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lockCurtain = true; self?.refresh() }
        }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.lockCurtain = false
                self?.reevaluate()
                self?.tryStageDisplayNow()
            }
        }
        let wnc = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            wnc.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.lockCurtain = true
                    self?.endStageForDisplayChange("Displays went to sleep.")
                    self?.refresh()
                }
            }
        }
        wnc.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            // Stay hidden until unlock if the screen locked.
            MainActor.assumeIsolated {
                guard let self else { return }
                self.physicalDisplaysChanged()
                if !Self.screenIsLocked() { self.lockCurtain = false }
                self.reevaluate()
                self.tryStageDisplayNow()
            }
        }
        wnc.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.renderer.fadeDuration = self.effectiveFade
            }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
    }

    static func screenIsLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (session["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }
}

/// A brief message near the top of the main display, for actions the presenter just took.
final class Toast {
    let panel: NSPanel
    let icon = NSImageView()
    let label = NSTextField(labelWithString: "")
    var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 36),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 10
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.lineBreakMode = .byTruncatingMiddle
        icon.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        background.addSubview(icon)
        background.addSubview(label)
        panel.contentView = background
    }

    /// Errors stay up longer than confirmations.
    func show(_ text: String, symbol: String? = nil, isError: Bool = false) {
        label.stringValue = text
        icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        icon.contentTintColor = isError ? .systemYellow : .secondaryLabelColor
        let iconWidth: CGFloat = icon.image == nil ? 0 : 22
        let width = min(560, max(180, label.intrinsicContentSize.width + iconWidth + 40))
        let screen = NSScreen.main?.visibleFrame ?? .zero
        let frame = NSRect(x: screen.midX - width / 2, y: screen.maxY - 60, width: width, height: 36)
        panel.setFrame(frame, display: false)
        let textWidth = min(label.intrinsicContentSize.width, width - 40 - iconWidth)
        let start = (width - textWidth - iconWidth) / 2
        icon.frame = NSRect(x: start, y: 9, width: 18, height: 18)
        label.frame = NSRect(x: start + iconWidth, y: 9, width: textWidth, height: 18)
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (isError ? 3 : 1.6), execute: work)
    }
}
