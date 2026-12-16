import AppKit
import QuartzCore

/// What the walkthrough needs to know, read several times a second.
struct SetupStatus {
    var permission = false
    var permissionRequested = false
    var mode: StageMode = .off
    /// App names: the requested window, and the one confirmed on stage.
    var targetName: String?
    var shownName: String?
    var stageOn = false
    /// The stage is the fallback window rather than a display.
    var usesWindow = false
    var shortcutAllow: Shortcut? = ShortcutAction.toggleWindow.defaultShortcut
    var shortcutHide: Shortcut? = ShortcutAction.hide.defaultShortcut
    var shortcutReveal: Shortcut? = ShortcutAction.toggleHidden.defaultShortcut
    var aspect = NSSize(width: 16, height: 9)
    var setupDone = false
    /// Where to resume, from settings.
    var savedPage = 0
}

/// First-run walkthrough, four pages: Welcome, Permission, Rehearsal (a real window on a
/// miniature stage) and Share. Also opened from "How to Share…". Presenter-only.
@MainActor
final class SetupWindow: NSWindowController, NSWindowDelegate {
    enum Page: Int, CaseIterable { case welcome, permission, rehearsal, share }

    var status: () -> SetupStatus = { SetupStatus() }
    var requestPermission: () -> Void = {}
    var retryCapture: () -> Void = {}
    var turnStageOn: () -> Void = {}
    var attachStage: (StageView) -> Void = { _ in }
    var detachStage: (StageView) -> Void = { _ in }
    var pageChanged: (Int) -> Void = { _ in }
    var onFinish: () -> Void = {}
    var onLater: () -> Void = {}
    var onClose: () -> Void = {}

    private static let size = NSSize(width: 640, height: 540)
    private static let headerHeight: CGFloat = 230

    private var page: Page = .welcome
    private var rehearsed = false
    private var timer: Timer?

    // Fixed structure
    private let header = StageArtView()
    private let illustration = NSView()
    private let middle = NSStackView()
    private let dots = NSStackView()
    private let backButton = NSButton(title: "Back", target: nil, action: nil)
    private let primaryButton = NSButton(title: "Continue", target: nil, action: nil)
    private let laterButton = NSButton(title: "Set Up Later", target: nil, action: nil)

    // Live parts of the current page
    private let stageView = StageView(frame: NSRect(x: 0, y: 0, width: 320, height: 180), isPreview: true)
    private var stageAttached = false
    private let heading = NSTextField(labelWithString: "")
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private lazy var statusRow = NSStackView(views: [statusIcon, statusLabel])
    private let tipLabel = NSTextField(wrappingLabelWithString: "")
    private let pageAction = NSButton(title: "", target: nil, action: nil)
    private let secondaryAction = NSButton(title: "Quit and Reopen", target: nil, action: nil)
    private let permissionSwitch = NSSwitch()
    private let confirmShared = NSButton(checkboxWithTitle: "I can see Upstager Stage in my call", target: nil, action: nil)
    private var pageActionHandler: (() -> Void)?

    init() {
        let window = SetupPanelWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Set Up Upstager"
        window.isMovableByWindowBackground = true
        window.sharingType = .none
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Structure

    private func build() {
        guard let window else { return }
        let content = NSView()
        window.contentView = content

        header.translatesAutoresizingMaskIntoConstraints = false
        illustration.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(illustration)

        middle.orientation = .vertical
        middle.alignment = .leading
        middle.spacing = 10
        middle.edgeInsets = NSEdgeInsets(top: 22, left: 32, bottom: 12, right: 32)
        middle.translatesAutoresizingMaskIntoConstraints = false

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        laterButton.isBordered = false
        laterButton.contentTintColor = .secondaryLabelColor
        laterButton.target = self
        laterButton.action = #selector(setUpLater)
        backButton.target = self
        backButton.action = #selector(goBack)
        backButton.bezelStyle = .rounded
        primaryButton.target = self
        primaryButton.action = #selector(primary)
        primaryButton.bezelStyle = .rounded
        primaryButton.keyEquivalent = "\r"
        dots.orientation = .horizontal
        dots.spacing = 7
        for _ in Page.allCases {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3.5
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.widthAnchor.constraint(equalToConstant: 7).isActive = true
            dot.heightAnchor.constraint(equalToConstant: 7).isActive = true
            dots.addArrangedSubview(dot)
        }
        dots.setAccessibilityElement(true)
        dots.setAccessibilityRole(.staticText)

        let footer = NSView()
        footer.translatesAutoresizingMaskIntoConstraints = false
        for v in [laterButton, dots, backButton, primaryButton] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(v)
        }

        for v in [header, middle, separator, footer] as [NSView] { content.addSubview(v) }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: Self.headerHeight),

            illustration.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            illustration.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -Self.headerHeight * 0.2 - 6),
            illustration.topAnchor.constraint(equalTo: header.topAnchor, constant: 28),
            illustration.widthAnchor.constraint(equalToConstant: 460),

            middle.topAnchor.constraint(equalTo: header.bottomAnchor),
            middle.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            middle.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            middle.bottomAnchor.constraint(lessThanOrEqualTo: separator.topAnchor),

            separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: footer.topAnchor),

            footer.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 56),

            laterButton.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            laterButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            dots.centerXAnchor.constraint(equalTo: footer.centerXAnchor),
            dots.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            primaryButton.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            primaryButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            primaryButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 110),
            backButton.trailingAnchor.constraint(equalTo: primaryButton.leadingAnchor, constant: -10),
            backButton.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
        ])

        heading.font = .systemFont(ofSize: 24, weight: .semibold)
        statusIcon.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        statusIcon.setContentHuggingPriority(.required, for: .horizontal)
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.lineBreakMode = .byTruncatingTail
        statusRow.spacing = 6
        statusRow.setAccessibilityElement(true)
        statusRow.setAccessibilityRole(.staticText)
        tipLabel.font = .systemFont(ofSize: 12)
        tipLabel.textColor = .secondaryLabelColor
        tipLabel.preferredMaxLayoutWidth = 560
        pageAction.bezelStyle = .rounded
        pageAction.target = self
        pageAction.action = #selector(runPageAction)
        secondaryAction.bezelStyle = .rounded
        secondaryAction.target = self
        secondaryAction.action = #selector(relaunch)
        permissionSwitch.isEnabled = false
        confirmShared.font = .systemFont(ofSize: 12)
    }

    // MARK: Presenting

    /// nil resumes where the user left off.
    func present(page requested: Page?) {
        let s = status()
        var target = requested ?? Page(rawValue: s.savedPage) ?? .welcome
        // Never resume past a missing permission; skip the permission page once it's granted.
        if !s.permission, target.rawValue > Page.permission.rawValue { target = .permission }
        if s.permission, requested == nil, target == .permission { target = .rehearsal }
        if !stageAttached {
            attachStage(stageView)
            stageAttached = true
        }
        show(target, animated: false)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    private func show(_ next: Page, animated: Bool) {
        page = next
        pageChanged(next.rawValue)
        // Keep the window above the rehearsal window, so the miniature stage stays visible.
        window?.level = next == .rehearsal ? .floating : .normal
        rebuildPage()
        refresh()

        if animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for v in [illustration, middle] { v.alphaValue = 0 }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                illustration.animator().alphaValue = 1
                middle.animator().alphaValue = 1
            }
        }
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: heading.stringValue, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }

    // MARK: Pages

    private func rebuildPage() {
        let s = status()
        for v in middle.arrangedSubviews { middle.removeArrangedSubview(v); v.removeFromSuperview() }
        for v in illustration.subviews { v.removeFromSuperview() }
        pageActionHandler = nil

        var rows: [NSView] = [heading]
        switch page {
        case .welcome:
            heading.stringValue = "Welcome to Upstager"
            rows.append(body("Share one stage in your video call. Choose which windows appear there, and keep everything else on your Mac."))
            rows.append(menuBarHint())
            embed(WelcomeIllustration(), width: 440, height: 150)

        case .permission:
            heading.stringValue = "Allow screen recording"
            rows.append(body("Upstager needs permission to put your chosen windows on stage. You control which windows can appear."))
            rows.append(statusRow)
            rows.append(buttonRow([pageAction, secondaryAction]))
            embed(permissionIllustration(), width: 380, height: 100)

        case .rehearsal:
            heading.stringValue = "Put a window on stage"
            if let key = s.shortcutAllow {
                rows.append(body("Click a window you’d like to share, then press \(key.display). It will be allowed until you quit Upstager."))
                rows.append(keycaps(key))
                rows.append(caption("Or choose Allow This Window for This Session from the Upstager menu."))
            } else {
                rows.append(body("Click a window you’d like to share, then choose Allow This Window for This Session from the Upstager menu. It will be allowed until you quit Upstager."))
            }
            rows.append(statusRow)
            rows.append(tipLabel)
            rows.append(buttonRow([pageAction]))
            embedStage(height: 150)

        case .share:
            heading.stringValue = "Share Upstager Stage"
            rows.append(body(s.usesWindow
                ? "In your call, choose to share a window and select Upstager Stage."
                : "In Zoom, Meet or Teams, open the sharing picker and select the display named Upstager Stage."))
            rows.append(safetyNote(s.usesWindow
                ? "Choose the Upstager Stage window. Sharing another window or your display can expose more than you intend."
                : "Choose Upstager Stage. Sharing your Mac’s display can expose your entire desktop."))
            rows.append(statusRow)
            rows.append(buttonRow([pageAction]))
            confirmShared.state = .off
            rows.append(confirmShared)
            rows.append(caption(s.shortcutHide.map { "Need a moment? Press \($0.display) to hide the stage instantly." }
                ?? "Need a moment? Choose Hide Stage from the Upstager menu."))
            embed(ShareIllustration(stage: stageView, usesWindow: s.usesWindow), width: 440, height: 150)
        }
        for r in rows { middle.addArrangedSubview(r) }
        middle.setCustomSpacing(6, after: heading)

        backButton.isHidden = page == .welcome
        laterButton.isHidden = s.setupDone
        for (i, dot) in dots.arrangedSubviews.enumerated() {
            dot.layer?.backgroundColor = (i == page.rawValue ? NSColor.controlAccentColor : NSColor(white: 0.5, alpha: 0.35)).cgColor
        }
        dots.setAccessibilityLabel("Step \(page.rawValue + 1) of \(Page.allCases.count)")
    }

    /// Live state: status line, tips and buttons. Cheap; runs on a timer.
    private func refresh() {
        guard window != nil else { return }
        let s = status()
        pageAction.isHidden = true
        secondaryAction.isHidden = true
        tipLabel.isHidden = true
        primaryButton.isEnabled = true

        switch page {
        case .welcome:
            primaryButton.title = "Get Started"

        case .permission:
            permissionSwitch.state = s.permission ? .on : .off
            if s.permission {
                setStatus("checkmark.circle.fill", "Screen recording allowed", .systemGreen)
                primaryButton.title = "Continue"
            } else if !s.permissionRequested {
                setStatus("lock", "Screen recording permission required", .secondaryLabelColor)
                primaryButton.title = "Allow Screen Recording…"
            } else {
                setStatus("lock", "Turn on Upstager in System Settings, then quit and reopen Upstager.", .secondaryLabelColor)
                primaryButton.title = "Open System Settings…"
                secondaryAction.isHidden = false
            }

        case .rehearsal:
            if s.mode == .live { rehearsed = true }
            let on = s.shownName ?? s.targetName ?? ""
            if !s.permission {
                setStatus("lock", "Screen recording isn’t allowed yet. Go back a step to allow it.", .secondaryLabelColor)
            } else {
                switch s.mode {
                case .off:
                    setStatus("power", "The stage is off", .secondaryLabelColor)
                    action("Turn Stage On") { [weak self] in self?.turnStageOn() }
                case .ready, .switching:
                    if let t = s.targetName {
                        setStatus("hourglass", "Preparing \(t)…", .secondaryLabelColor)
                    } else {
                        setStatus("hand.point.up.left", "Waiting for you to choose a window", .secondaryLabelColor)
                    }
                case .live:
                    setStatus("record.circle", "On stage — \(on)", .systemRed)
                    tip("Switch to a window you haven’t allowed. Your stage keeps the last picture.")
                case .hold:
                    setStatus("pause.circle", "Frozen — \(on)", .systemOrange)
                    tip("Return to an allowed window to resume.")
                case .curtain(let reason):
                    switch reason {
                    case .manual:
                        setStatus("eye.slash", "Stage hidden", .systemPurple)
                        tip(s.shortcutReveal.map { "Press \($0.display) to reveal it." } ?? "Choose Reveal Stage from the Upstager menu.")
                    case .secureInput:
                        setStatus("eye.slash", "Stage hidden — secure input active", .systemPurple)
                    case .locked:
                        setStatus("eye.slash", "Stage hidden — screen locked", .systemPurple)
                    case .revoked:
                        setStatus("eye.slash", "Stage hidden — window blocked", .systemPurple)
                        tip("Focus an allowed window to continue.")
                    }
                case .error:
                    setStatus("exclamationmark.triangle", "Capture failed", .systemYellow)
                    action("Retry Capture") { [weak self] in self?.retryCapture() }
                }
            }
            primaryButton.title = rehearsed ? "Continue" : "Skip"

        case .share:
            if !s.stageOn {
                setStatus("power", "The stage is off", .secondaryLabelColor)
                action("Turn Stage On") { [weak self] in self?.turnStageOn() }
            } else {
                setStatus("checkmark.circle.fill", "Stage ready", .systemGreen)
            }
            primaryButton.title = s.setupDone ? "Done" : "Finish Setup"
        }
    }

    // MARK: Building blocks

    private func setStatus(_ symbol: String, _ text: String, _ tint: NSColor) {
        statusIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        statusIcon.contentTintColor = tint
        guard statusLabel.stringValue != text else { return }
        statusLabel.stringValue = text
        statusRow.setAccessibilityLabel(text)
        if window?.isKeyWindow == true {
            NSAccessibility.post(
                element: NSApp as Any, notification: .announcementRequested,
                userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue]
            )
        }
    }

    private func tip(_ text: String) {
        tipLabel.stringValue = text
        tipLabel.isHidden = false
    }

    private func action(_ title: String, _ handler: @escaping () -> Void) {
        pageAction.title = title
        pageAction.isHidden = false
        pageActionHandler = handler
    }

    private func body(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 14)
        label.preferredMaxLayoutWidth = 560
        return label
    }

    private func caption(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabelColor
        label.preferredMaxLayoutWidth = 560
        return label
    }

    private func buttonRow(_ buttons: [NSView]) -> NSStackView {
        let row = NSStackView(views: buttons)
        row.spacing = 8
        return row
    }

    private func menuBarHint() -> NSView {
        let icon = NSImageView()
        if let url = Bundle.main.url(forResource: "menubar", withExtension: "png"), let image = NSImage(contentsOf: url) {
            image.isTemplate = true
            icon.image = image
        }
        icon.contentTintColor = .labelColor
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [icon, caption("Find Upstager in your menu bar.")])
        row.spacing = 6
        return row
    }

    private func keycaps(_ shortcut: Shortcut) -> NSView {
        let caps: [NSView] = shortcut.parts.map { key in
            let label = NSTextField(labelWithString: key)
            label.font = .systemFont(ofSize: 14, weight: .medium)
            label.alignment = .center
            let box = KeycapView()
            box.translatesAutoresizingMaskIntoConstraints = false
            label.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(label)
            NSLayoutConstraint.activate([
                box.widthAnchor.constraint(greaterThanOrEqualToConstant: 30),
                box.widthAnchor.constraint(greaterThanOrEqualTo: label.widthAnchor, constant: 14),
                box.heightAnchor.constraint(equalToConstant: 28),
                label.centerXAnchor.constraint(equalTo: box.centerXAnchor),
                label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            ])
            return box
        }
        let row = NSStackView(views: caps)
        row.spacing = 5
        row.setAccessibilityElement(true)
        row.setAccessibilityRole(.staticText)
        row.setAccessibilityLabel(shortcut.spoken)
        return row
    }

    private func safetyNote(_ text: String) -> NSView {
        let icon = NSImageView(image: NSImage(systemSymbolName: "exclamationmark.shield.fill", accessibilityDescription: "Warning") ?? NSImage())
        icon.contentTintColor = .systemOrange
        icon.symbolConfiguration = .init(pointSize: 15, weight: .semibold)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.preferredMaxLayoutWidth = 520
        let row = NSStackView(views: [icon, label])
        row.alignment = .top
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        row.wantsLayer = true
        row.layer?.cornerRadius = 8
        row.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.12).cgColor
        return row
    }

    private func embed(_ view: NSView, width: CGFloat, height: CGFloat) {
        view.translatesAutoresizingMaskIntoConstraints = false
        illustration.addSubview(view)
        NSLayoutConstraint.activate([
            view.centerXAnchor.constraint(equalTo: illustration.centerXAnchor),
            view.bottomAnchor.constraint(equalTo: illustration.bottomAnchor),
            view.widthAnchor.constraint(equalToConstant: width),
            view.heightAnchor.constraint(equalToConstant: height),
        ])
    }

    private func permissionIllustration() -> NSView {
        let container = NSView()
        let title = NSTextField(labelWithString: "Privacy & Security  ›  Screen Recording")
        title.font = .systemFont(ofSize: 11, weight: .medium)
        title.textColor = NSColor(white: 1, alpha: 0.75)

        let panel = NSVisualEffectView()
        panel.material = .menu
        panel.state = .active
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 10
        panel.appearance = NSAppearance(named: .aqua)
        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        icon.imageScaling = .scaleProportionallyUpOrDown
        let name = NSTextField(labelWithString: "Upstager")
        name.font = .systemFont(ofSize: 13, weight: .medium)
        name.textColor = .black
        permissionSwitch.removeFromSuperview()

        for v in [title, panel, icon, name, permissionSwitch] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false }
        container.addSubview(title)
        container.addSubview(panel)
        panel.addSubview(icon)
        panel.addSubview(name)
        panel.addSubview(permissionSwitch)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 4),
            title.bottomAnchor.constraint(equalTo: panel.topAnchor, constant: -6),
            panel.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8),
            panel.heightAnchor.constraint(equalToConstant: 60),
            icon.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 14),
            icon.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 36),
            icon.heightAnchor.constraint(equalToConstant: 36),
            name.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            name.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
            permissionSwitch.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            permissionSwitch.centerYAnchor.constraint(equalTo: panel.centerYAnchor),
        ])
        container.setAccessibilityElement(false)
        return container
    }

    /// The real stage, in a little display frame, for the rehearsal.
    private func embedStage(height: CGFloat) {
        let aspect = status().aspect
        let width = min(440, height * aspect.width / max(1, aspect.height))
        let frame = NSView()
        frame.wantsLayer = true
        frame.layer?.backgroundColor = NSColor.black.cgColor
        frame.layer?.cornerRadius = 6
        frame.layer?.borderWidth = 2
        frame.layer?.borderColor = NSColor(white: 1, alpha: 0.3).cgColor
        frame.layer?.masksToBounds = true
        stageView.removeFromSuperview()
        stageView.translatesAutoresizingMaskIntoConstraints = false
        frame.addSubview(stageView)
        NSLayoutConstraint.activate([
            stageView.leadingAnchor.constraint(equalTo: frame.leadingAnchor, constant: 2),
            stageView.trailingAnchor.constraint(equalTo: frame.trailingAnchor, constant: -2),
            stageView.topAnchor.constraint(equalTo: frame.topAnchor, constant: 2),
            stageView.bottomAnchor.constraint(equalTo: frame.bottomAnchor, constant: -2),
        ])
        embed(frame, width: width, height: height)
    }

    // MARK: Actions

    @objc private func primary() {
        let s = status()
        switch page {
        case .welcome:
            show(s.permission ? .rehearsal : .permission, animated: true)
        case .permission:
            if s.permission {
                show(.rehearsal, animated: true)
            } else if !s.permissionRequested {
                requestPermission()
                refresh()
            } else {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
            }
        case .rehearsal:
            show(.share, animated: true)
        case .share:
            onFinish()
            close()
        }
    }

    @objc private func goBack() {
        guard let previous = Page(rawValue: page.rawValue - 1) else { return }
        show(previous, animated: true)
    }

    @objc private func setUpLater() {
        onLater()
        close()
    }

    @objc private func runPageAction() {
        pageActionHandler?()
        refresh()
    }

    @objc private func relaunch() {
        let path = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", path]
        try? task.run()
        NSApp.terminate(nil)
    }

    /// Debug: render every page to PNGs in a folder (UPSTAGER_SNAPSHOT_DIR), for design review.
    func snapshotPages(to folder: String, appearance: NSAppearance.Name, suffix: String) {
        window?.appearance = NSAppearance(named: appearance)
        for p in Page.allCases {
            show(p, animated: false)
            guard let view = window?.contentView else { continue }
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            // Render the layer tree directly: works even with the screen locked.
            view.wantsLayer = true
            let scale: CGFloat = 2
            let size = view.bounds.size
            guard let layer = view.layer,
                  let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { continue }
            ctx.scaleBy(x: scale, y: scale)
            var background = NSColor.windowBackgroundColor.cgColor
            view.effectiveAppearance.performAsCurrentDrawingAppearance {
                background = NSColor.windowBackgroundColor.cgColor
            }
            ctx.setFillColor(background)
            ctx.fill(CGRect(origin: .zero, size: size))
            layer.render(in: ctx)
            // Views that draw themselves (text, controls) aren't in the layer tree until the
            // display cycle runs, which a locked Mac skips: draw those on top.
            for part in [illustration, middle] {
                guard let rep = part.bitmapImageRepForCachingDisplay(in: part.bounds) else { continue }
                part.cacheDisplay(in: part.bounds, to: rep)
                guard let partImage = rep.cgImage else { continue }
                let rect = part.convert(part.bounds, to: view)
                ctx.draw(partImage, in: rect)
            }
            let image = ctx.makeImage()
            guard let image else { continue }
            let rep = NSBitmapImageRep(cgImage: image)
            let url = URL(fileURLWithPath: folder).appendingPathComponent("page\(p.rawValue + 1)-\(suffix).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
        }
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        if stageAttached {
            detachStage(stageView)
            stageAttached = false
        }
        window?.level = .normal
        onClose()
    }
}

/// A keyboard key, coloured for the current appearance.
private final class KeycapView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
    }

    required init?(coder: NSCoder) { fatalError() }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.controlColor.cgColor
            layer?.borderColor = NSColor.separatorColor.cgColor
            layer?.shadowColor = NSColor.black.cgColor
        }
        layer?.shadowOpacity = 0.15
        layer?.shadowRadius = 0.5
        layer?.shadowOffset = CGSize(width: 0, height: -1)
    }
}

/// Escape closes the walkthrough (without finishing it).
private final class SetupPanelWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

// MARK: Illustrations

/// A miniature Mac window drawn with layers.
@MainActor
private func miniWindow(_ frame: CGRect, fill: NSColor, chrome: NSColor, glow: Bool = false) -> CALayer {
    let w = CALayer()
    w.frame = frame
    w.cornerRadius = 5
    w.backgroundColor = fill.cgColor
    w.borderWidth = 0.5
    w.borderColor = NSColor(white: 0, alpha: 0.25).cgColor
    w.shadowOpacity = glow ? 0.8 : 0.35
    w.shadowRadius = glow ? 12 : 5
    w.shadowOffset = .zero
    w.shadowColor = (glow ? NSColor(srgbRed: 1, green: 0.85, blue: 0.5, alpha: 1) : NSColor.black).cgColor
    let bar = CALayer()
    bar.frame = CGRect(x: 0, y: frame.height - 12, width: frame.width, height: 12)
    bar.backgroundColor = chrome.cgColor
    bar.cornerRadius = 5
    bar.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
    w.addSublayer(bar)
    for i in 0..<3 {
        let dot = CALayer()
        dot.frame = CGRect(x: 6 + CGFloat(i) * 7, y: frame.height - 8.5, width: 5, height: 5)
        dot.cornerRadius = 2.5
        dot.backgroundColor = NSColor(white: 0, alpha: 0.25).cgColor
        w.addSublayer(dot)
    }
    for (i, fraction) in [0.72, 0.5, 0.62].enumerated() {
        let line = CALayer()
        line.frame = CGRect(x: 8, y: frame.height - 24 - CGFloat(i) * 10, width: frame.width * fraction, height: 4)
        line.cornerRadius = 2
        line.backgroundColor = NSColor(white: 0, alpha: 0.18).cgColor
        w.addSublayer(line)
    }
    return w
}

/// Several windows on the left; the chosen one, alone, on a stage display on the right.
private final class WelcomeIllustration: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("One chosen window shown alone on the Upstager Stage")
        let muted1 = NSColor(srgbRed: 0.62, green: 0.64, blue: 0.70, alpha: 0.75)
        let muted2 = NSColor(srgbRed: 0.58, green: 0.66, blue: 0.62, alpha: 0.75)
        let chosen = NSColor(srgbRed: 1, green: 0.95, blue: 0.84, alpha: 1)
        let chrome = NSColor(srgbRed: 0.9, green: 0.88, blue: 0.84, alpha: 1)
        guard let root = layer else { return }
        root.addSublayer(miniWindow(CGRect(x: 8, y: 48, width: 128, height: 86), fill: muted1, chrome: muted1))
        root.addSublayer(miniWindow(CGRect(x: 44, y: 8, width: 128, height: 86), fill: muted2, chrome: muted2))
        root.addSublayer(miniWindow(CGRect(x: 82, y: 34, width: 128, height: 86), fill: chosen, chrome: chrome, glow: true))

        let arrow = NSImageView(image: NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil) ?? NSImage())
        arrow.symbolConfiguration = .init(pointSize: 22, weight: .semibold)
        arrow.contentTintColor = NSColor(white: 1, alpha: 0.8)
        arrow.frame = NSRect(x: 220, y: 60, width: 30, height: 30)
        addSubview(arrow)

        let display = CALayer()
        display.frame = CGRect(x: 262, y: 22, width: 172, height: 106)
        display.backgroundColor = NSColor(white: 0.05, alpha: 1).cgColor
        display.cornerRadius = 6
        display.borderWidth = 2
        display.borderColor = NSColor(white: 1, alpha: 0.35).cgColor
        root.addSublayer(display)
        display.addSublayer(miniWindow(CGRect(x: 10, y: 10, width: 152, height: 86), fill: chosen, chrome: chrome))
        let label = CATextLayer()
        label.string = "Upstager Stage"
        label.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        label.fontSize = 10
        label.foregroundColor = NSColor(white: 1, alpha: 0.75).cgColor
        label.alignmentMode = .center
        label.contentsScale = 2
        label.frame = CGRect(x: 262, y: 4, width: 172, height: 14)
        root.addSublayer(label)
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// A stylised sharing picker: the desktop dimmed, Upstager Stage selected and live.
private final class ShareIllustration: NSView {
    init(stage: StageView, usesWindow: Bool) {
        super.init(frame: .zero)
        let panel = NSVisualEffectView()
        panel.material = .menu
        panel.state = .active
        panel.appearance = NSAppearance(named: .aqua)
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 10

        let title = NSTextField(labelWithString: usesWindow ? "Choose a window to share" : "Choose what to share")
        title.font = .systemFont(ofSize: 11, weight: .semibold)
        title.textColor = NSColor(white: 0.35, alpha: 1)

        let desktop = NSView()
        desktop.layer = CALayer()
        desktop.wantsLayer = true
        desktop.alphaValue = 0.45
        if let root = desktop.layer {
            root.cornerRadius = 4
            root.masksToBounds = true
            let wallpaper = CAGradientLayer()
            wallpaper.colors = [NSColor(srgbRed: 0.35, green: 0.45, blue: 0.75, alpha: 1).cgColor,
                                NSColor(srgbRed: 0.55, green: 0.35, blue: 0.6, alpha: 1).cgColor]
            wallpaper.frame = CGRect(x: 0, y: 0, width: 160, height: 90)
            root.addSublayer(wallpaper)
            if usesWindow {
                root.addSublayer(miniWindow(CGRect(x: 18, y: 10, width: 124, height: 70),
                                            fill: NSColor(white: 0.95, alpha: 1), chrome: NSColor(white: 0.85, alpha: 1)))
            } else {
                let bar = CALayer()
                bar.frame = CGRect(x: 0, y: 84, width: 160, height: 6)
                bar.backgroundColor = NSColor(white: 1, alpha: 0.6).cgColor
                root.addSublayer(bar)
                root.addSublayer(miniWindow(CGRect(x: 12, y: 22, width: 70, height: 50),
                                            fill: NSColor(white: 0.95, alpha: 1), chrome: NSColor(white: 0.85, alpha: 1)))
                root.addSublayer(miniWindow(CGRect(x: 70, y: 16, width: 74, height: 54),
                                            fill: NSColor(white: 0.9, alpha: 1), chrome: NSColor(white: 0.8, alpha: 1)))
                let dock = CALayer()
                dock.frame = CGRect(x: 40, y: 3, width: 80, height: 8)
                dock.cornerRadius = 3
                dock.backgroundColor = NSColor(white: 1, alpha: 0.5).cgColor
                root.addSublayer(dock)
            }
        }

        let selected = NSView()
        selected.wantsLayer = true
        selected.layer?.cornerRadius = 6
        selected.layer?.borderWidth = 3
        selected.layer?.borderColor = NSColor.controlAccentColor.cgColor
        selected.layer?.backgroundColor = NSColor.black.cgColor
        selected.layer?.masksToBounds = true
        stage.removeFromSuperview()

        let left = NSTextField(labelWithString: usesWindow ? "Other Windows" : "Built-in Display")
        left.font = .systemFont(ofSize: 11)
        left.textColor = NSColor(white: 0.45, alpha: 1)
        let right = NSTextField(labelWithString: "Upstager Stage")
        right.font = .systemFont(ofSize: 11, weight: .semibold)
        right.textColor = .black

        addSubview(panel)
        for v in [panel, title, desktop, selected, left, right, stage] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
        }
        for v in [title, desktop, selected, left, right] as [NSView] { panel.addSubview(v) }
        selected.addSubview(stage)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.topAnchor.constraint(equalTo: topAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            title.topAnchor.constraint(equalTo: panel.topAnchor, constant: 8),
            title.centerXAnchor.constraint(equalTo: panel.centerXAnchor),

            desktop.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 44),
            desktop.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 8),
            desktop.widthAnchor.constraint(equalToConstant: 160),
            desktop.heightAnchor.constraint(equalToConstant: 90),
            left.centerXAnchor.constraint(equalTo: desktop.centerXAnchor),
            left.topAnchor.constraint(equalTo: desktop.bottomAnchor, constant: 4),

            selected.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -44),
            selected.centerYAnchor.constraint(equalTo: desktop.centerYAnchor),
            selected.widthAnchor.constraint(equalToConstant: 166),
            selected.heightAnchor.constraint(equalToConstant: 96),
            stage.leadingAnchor.constraint(equalTo: selected.leadingAnchor, constant: 3),
            stage.trailingAnchor.constraint(equalTo: selected.trailingAnchor, constant: -3),
            stage.topAnchor.constraint(equalTo: selected.topAnchor, constant: 3),
            stage.bottomAnchor.constraint(equalTo: selected.bottomAnchor, constant: -3),
            right.centerXAnchor.constraint(equalTo: selected.centerXAnchor),
            right.topAnchor.constraint(equalTo: left.topAnchor),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("A sharing picker with Upstager Stage selected")
    }

    required init?(coder: NSCoder) { fatalError() }
}
