import AppKit
import UniformTypeIdentifiers

/// Settings, in six tabs. Every control goes through the same code paths as the menu and the
/// control commands, and the window refreshes when anything changes elsewhere.
@MainActor
final class SettingsWindow: NSWindowController, NSWindowDelegate {
    private unowned let app: AppDelegate
    private let tabs = NSTabViewController()
    private var panes: [SettingsTab: SettingsPane] = [:]

    init(app: AppDelegate) {
        self.app = app
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 420),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        super.init(window: window)
        tabs.tabStyle = .toolbar
        let made: [(SettingsTab, String, String, SettingsPane)] = [
            (.general, "General", "gearshape", GeneralPane(app: app)),
            (.stage, "Stage Size", "rectangle.on.rectangle", StagePane(app: app)),
            (.presentation, "Presentation", "photo.on.rectangle.angled", PresentationPane(app: app)),
            (.rules, "Sharing Rules", "hand.raised", RulesPane(app: app)),
            (.cards, "Cards", "rectangle.inset.filled.and.person.filled", CardsPane(app: app)),
            (.shortcuts, "Shortcuts", "keyboard", ShortcutsPane(app: app)),
            (.automation, "Automation", "terminal", AutomationPane(app: app)),
        ]
        for (tab, label, symbol, pane) in made {
            pane.title = label
            let item = NSTabViewItem(viewController: pane)
            item.label = label
            item.identifier = tab.rawValue
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
            tabs.addTabViewItem(item)
            panes[tab] = pane
        }
        window.contentViewController = tabs
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrameAutosaveName("UpstagerSettings")
        // Presenter-only, like every Upstager window besides the stage.
        window.sharingType = .none
    }

    required init?(coder: NSCoder) { fatalError() }

    func present(tab: SettingsTab?) {
        if let tab, let index = SettingsTab.allCases.firstIndex(of: tab) { tabs.selectedTabViewItemIndex = index }
        reload()
        if window?.isVisible != true { window?.center() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func reload() {
        guard window?.isVisible == true else { return }
        for pane in panes.values where pane.isViewLoaded { pane.reload() }
    }

    func windowDidBecomeKey(_ notification: Notification) { reload() }

    /// PNGs of every tab, for documentation; works with the screen locked.
    func snapshotTabs(to folder: String, appearance: NSAppearance.Name, suffix: String) {
        window?.appearance = NSAppearance(named: appearance)
        for (i, tab) in SettingsTab.allCases.enumerated() {
            tabs.selectedTabViewItemIndex = i
            guard let pane = panes[tab] else { continue }
            pane.reload()
            let view = pane.view
            view.appearance = NSAppearance(named: appearance)
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            let size = view.bounds.size
            guard let image = rep.cgImage,
                  let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { continue }
            var background = NSColor.windowBackgroundColor.cgColor
            view.effectiveAppearance.performAsCurrentDrawingAppearance { background = NSColor.windowBackgroundColor.cgColor }
            ctx.setFillColor(background)
            ctx.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let out = ctx.makeImage() else { continue }
            let url = URL(fileURLWithPath: folder).appendingPathComponent("settings-\(tab.rawValue)-\(suffix).png")
            try? NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])?.write(to: url)
            log("settings snapshot \(tab.rawValue) \(size)")
        }
    }

    func windowWillClose(_ notification: Notification) {
        (panes[.shortcuts] as? ShortcutsPane)?.stopRecording()
    }
}

// MARK: - Building blocks

@MainActor
class SettingsPane: NSViewController {
    unowned let app: AppDelegate
    let stack = NSStackView()

    init(app: AppDelegate) {
        self.app = app
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 22, right: 24)
        build()
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            stack.widthAnchor.constraint(equalToConstant: 620),
        ])
        view = container
        reload()
        view.layoutSubtreeIfNeeded()
        preferredContentSize = view.fittingSize
    }

    func build() {}
    func reload() {}

    var settings: StageSettings { app.settings }
    var policy: Policy { app.policy }

    func add(_ views: NSView..., spacingAfter: CGFloat? = nil) {
        for v in views {
            stack.addArrangedSubview(v)
            if v is NSGridView || v is NSBox || v is ListTable || v.identifier?.rawValue == "full" {
                v.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -48).isActive = true
            }
        }
        if let spacingAfter, let last = views.last { stack.setCustomSpacing(spacingAfter, after: last) }
    }

    func heading(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        return label
    }

    func note(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.identifier = NSUserInterfaceItemIdentifier("full")
        label.preferredMaxLayoutWidth = 560
        return label
    }

    func checkbox(_ title: String, _ action: Selector) -> NSButton {
        NSButton(checkboxWithTitle: title, target: self, action: action)
    }

    func button(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.bezelStyle = .rounded
        return b
    }

    func row(_ views: NSView..., spacing: CGFloat = 8) -> NSStackView {
        let r = NSStackView(views: views)
        r.orientation = .horizontal
        r.spacing = spacing
        r.alignment = .firstBaseline
        return r
    }

    /// Two columns: right-aligned labels, then controls.
    func form(_ rows: [(String, NSView)]) -> NSGridView {
        let grid = NSGridView(views: rows.map { [label($0.0), $0.1] })
        grid.rowSpacing = 10
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = 150
        grid.rowAlignment = .firstBaseline
        return grid
    }

    func label(_ text: String) -> NSView {
        text.isEmpty ? NSGridCell.emptyContentView : NSTextField(labelWithString: text)
    }

    func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    /// Don't overwrite a field the user is typing in.
    func set(_ field: NSTextField, _ value: String) {
        if field.currentEditor() == nil, field.stringValue != value { field.stringValue = value }
    }
}

/// A one-column list with an optional icon and a second line.
@MainActor
final class ListTable: NSView, NSTableViewDataSource, NSTableViewDelegate {
    struct Row: Equatable {
        var id: String
        var title: String
        var detail: String? = nil
        var icon: NSImage? = nil
        static func == (a: Row, b: Row) -> Bool { a.id == b.id && a.title == b.title && a.detail == b.detail && (a.icon == nil) == (b.icon == nil) }
    }

    let table = NSTableView()
    private let scroll = NSScrollView()
    var onSelect: ((Row?) -> Void)?
    var onDoubleClick: ((Row) -> Void)?
    private let emptyLabel: NSTextField

    var rows: [Row] = [] {
        didSet {
            guard rows != oldValue else { return }
            let keep = selected?.id
            table.reloadData()
            if let keep, let i = rows.firstIndex(where: { $0.id == keep }) {
                table.selectRowIndexes([i], byExtendingSelection: false)
            }
            emptyLabel.isHidden = !rows.isEmpty
            onSelect?(selected)
        }
    }

    var selected: Row? {
        table.selectedRow >= 0 && table.selectedRow < rows.count ? rows[table.selectedRow] : nil
    }

    init(height: CGFloat, empty: String) {
        emptyLabel = NSTextField(labelWithString: empty)
        super.init(frame: .zero)
        let column = NSTableColumn(identifier: .init("main"))
        table.addTableColumn(column)
        table.headerView = nil
        table.dataSource = self
        table.delegate = self
        table.style = .inset
        table.usesAutomaticRowHeights = true
        table.target = self
        table.doubleAction = #selector(doubleClicked)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        heightAnchor.constraint(equalToConstant: height).isActive = true
        emptyLabel.textColor = .tertiaryLabelColor
        for v in [scroll, emptyLabel] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let r = rows[row]
        let title = NSTextField(labelWithString: r.title)
        title.lineBreakMode = .byTruncatingTail
        var texts: [NSView] = [title]
        if let detail = r.detail {
            let d = NSTextField(labelWithString: detail)
            d.font = .systemFont(ofSize: 11)
            d.textColor = .secondaryLabelColor
            d.lineBreakMode = .byTruncatingTail
            texts.append(d)
        }
        let textStack = NSStackView(views: texts)
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1
        var views: [NSView] = []
        // Keep text aligned when only some rows have an icon.
        if rows.contains(where: { $0.icon != nil }) {
            let image = NSImageView()
            image.image = r.icon
            image.widthAnchor.constraint(equalToConstant: 18).isActive = true
            image.heightAnchor.constraint(equalToConstant: 18).isActive = true
            views.append(image)
        }
        views.append(textStack)
        let cell = NSStackView(views: views)
        cell.spacing = 8
        cell.edgeInsets = NSEdgeInsets(top: 3, left: 2, bottom: 3, right: 2)
        cell.setAccessibilityElement(true)
        cell.setAccessibilityLabel([r.title, r.detail].compactMap { $0 }.joined(separator: ", "))
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) { onSelect?(selected) }

    @objc private func doubleClicked() {
        if let r = selected { onDoubleClick?(r) }
    }
}

// MARK: - General

final class GeneralPane: SettingsPane {
    private let stageSwitch = NSSwitch()
    private let stageState = NSTextField(labelWithString: "")
    private let login = NSButton(checkboxWithTitle: "Open Upstager when you log in", target: nil, action: nil)
    private let preview = NSButton(checkboxWithTitle: "Show the preview panel (only you see it)", target: nil, action: nil)
    private let border = NSButton(checkboxWithTitle: "Outline the live window (only you see it)", target: nil, action: nil)
    private let delayField = NSTextField()
    private let delayStepper = NSStepper()
    private let fade = NSPopUpButton()
    private let reduceMotion = NSTextField(labelWithString: "Off while Reduce Motion is on.")

    override func build() {
        stageSwitch.target = self
        stageSwitch.action = #selector(stageToggled)
        stageState.textColor = .secondaryLabelColor
        for (b, a) in [(login, #selector(loginToggled)), (preview, #selector(previewToggled)), (border, #selector(borderToggled))] {
            b.target = self
            b.action = a
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimum = 0
        formatter.maximum = 10
        formatter.maximumFractionDigits = 2
        delayField.formatter = formatter
        delayField.widthAnchor.constraint(equalToConstant: 56).isActive = true
        delayField.target = self
        delayField.action = #selector(delayTyped)
        delayStepper.minValue = 0
        delayStepper.maxValue = 10
        delayStepper.increment = 0.25
        delayStepper.valueWraps = false
        delayStepper.target = self
        delayStepper.action = #selector(delayStepped)
        fade.target = self
        fade.action = #selector(fadeChosen)
        reduceMotion.font = .systemFont(ofSize: 11)
        reduceMotion.textColor = .secondaryLabelColor

        add(form([
            ("Stage:", row(stageSwitch, stageState)),
            ("", login),
        ]))
        add(separator())
        add(form([
            ("Window switch delay:", row(delayField, delayStepper, NSTextField(labelWithString: "seconds"))),
            ("", note("How long a newly focused window must stay focused before it goes on stage. The previous window stays live until then.")),
            ("Window transition:", row(fade, reduceMotion)),
        ]))
        add(separator())
        add(form([
            ("Presenter aids:", preview),
            ("", border),
        ]))
        add(separator())
        add(row(button("Show Walkthrough…", #selector(walkthrough)), button("Quit Upstager", #selector(quit))))
    }

    override func reload() {
        let on = app.stageOn || app.stageRebuild != nil
        stageSwitch.state = on ? .on : .off
        stageState.stringValue = app.stateLine(app.mode)
        login.state = (app.settingValue("general.launchAtLogin") as? Bool) == true ? .on : .off
        preview.state = app.previewPanel != nil ? .on : .off
        border.state = policy.showBorder ? .on : .off
        delayStepper.doubleValue = settings.switchDelay
        if delayField.currentEditor() == nil { delayField.doubleValue = settings.switchDelay }
        fade.removeAllItems()
        var matched = false
        for (label, d) in StageSettings.fadeChoices {
            fade.addItem(withTitle: d == 0 ? label : "\(label) (\(StageSettings.describeDelay(d)))")
            fade.lastItem?.representedObject = d
            if abs(d - settings.fadeDuration) < 0.001 { fade.select(fade.lastItem); matched = true }
        }
        if !matched {
            fade.addItem(withTitle: "Custom (\(StageSettings.describeDelay(settings.fadeDuration)))")
            fade.lastItem?.representedObject = settings.fadeDuration
            fade.select(fade.lastItem)
        }
        reduceMotion.isHidden = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    @objc private func stageToggled() {
        _ = try? app.perform("stage", ["on": stageSwitch.state == .on])
    }

    @objc private func loginToggled() {
        do {
            try app.setLaunchAtLogin(login.state == .on)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Open at Login"
            alert.informativeText = "\(error). Move Upstager to Applications and try again, or add it in System Settings › General › Login Items."
            alert.beginSheetModal(for: view.window!)
        }
        reload()
    }

    @objc private func previewToggled() { _ = try? app.perform("preview", ["on": preview.state == .on]) }
    @objc private func borderToggled() { _ = try? app.perform("set", ["key": "stage.highlightLiveWindow", "value": border.state == .on]) }

    @objc private func delayTyped() {
        settings.switchDelay = max(0, min(10, delayField.doubleValue))
        reload()
    }

    @objc private func delayStepped() {
        settings.switchDelay = delayStepper.doubleValue
        delayField.doubleValue = delayStepper.doubleValue
    }

    @objc private func fadeChosen() {
        guard let d = fade.selectedItem?.representedObject as? Double else { return }
        _ = try? app.perform("set", ["key": "stage.fade", "value": d])
    }

    @objc private func walkthrough() { app.openSetup() }
    @objc private func quit() { app.quit() }
}

// MARK: - Stage size

final class StagePane: SettingsPane, NSTextFieldDelegate {
    private let list = ListTable(height: 190, empty: "")
    private let use = NSButton()
    private let remove = NSButton()
    private let name = NSTextField()
    private let width = NSTextField()
    private let height = NSTextField()
    private let hiDPI = NSButton(checkboxWithTitle: "HiDPI (2× pixels, sharper text)", target: nil, action: nil)
    private let result = NSTextField(labelWithString: "")
    private let addButton = NSButton()

    override func build() {
        add(heading("Stage size"))
        add(note("The size of the Upstager Stage display. Viewers see it scaled to fit their window. Double-click a size to use it."))
        list.onSelect = { [weak self] _ in self?.updateButtons() }
        list.onDoubleClick = { [weak self] row in self?.choose(row.id) }
        add(list)
        use.title = "Use Size"
        use.bezelStyle = .rounded
        use.target = self
        use.action = #selector(useSelected)
        remove.title = "Remove"
        remove.bezelStyle = .rounded
        remove.target = self
        remove.action = #selector(removeSelected)
        add(row(use, remove), spacingAfter: 18)

        add(heading("Add a custom size"))
        for f in [name, width, height] { f.delegate = self }
        name.placeholderString = "e.g. Portrait"
        width.placeholderString = "1920"
        height.placeholderString = "1080"
        for f in [width, height] { f.widthAnchor.constraint(equalToConstant: 70).isActive = true }
        name.widthAnchor.constraint(equalToConstant: 220).isActive = true
        hiDPI.target = self
        hiDPI.action = #selector(customChanged)
        addButton.title = "Add and Use"
        addButton.bezelStyle = .rounded
        addButton.target = self
        addButton.action = #selector(addCustom)
        result.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        add(form([
            ("Name:", name),
            ("Size in points:", row(width, NSTextField(labelWithString: "×"), height)),
            ("", hiDPI),
            ("", result),
            ("", addButton),
        ]))
        customChanged()
    }

    override func reload() {
        list.rows = settings.allPresets.map { p in
            ListTable.Row(id: p.id, title: p.name + (p.isBuiltIn ? "" : "  (custom)"), detail: p.detail,
                          icon: p.id == settings.presetID ? NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "In use") : nil)
        }
        updateButtons()
    }

    private func updateButtons() {
        let selected = list.selected.flatMap { r in settings.allPresets.first { $0.id == r.id } }
        use.isEnabled = selected != nil && selected?.id != settings.presetID
        remove.isEnabled = selected.map { !$0.isBuiltIn } ?? false
    }

    private func choose(_ id: String) {
        do { _ = try app.perform("preset", ["id": id]) } catch { NSSound.beep() }
        reload()
    }

    @objc private func useSelected() { if let r = list.selected { choose(r.id) } }

    @objc private func removeSelected() {
        guard let r = list.selected else { return }
        _ = try? app.perform("remove-preset", ["id": r.id])
        reload()
    }

    func controlTextDidChange(_ obj: Notification) { customChanged() }

    /// Live pixel size and ratio, or what's wrong.
    @objc private func customChanged() {
        let w = Int(width.stringValue) ?? 0
        let h = Int(height.stringValue) ?? 0
        let dpi = hiDPI.state == .on
        let label = name.stringValue.trimmingCharacters(in: .whitespaces)
        var problem: String?
        if width.stringValue.isEmpty || height.stringValue.isEmpty {
            problem = "Enter a width and height."
        } else if let issue = StagePreset.validate(width: w, height: h, hiDPI: dpi) {
            problem = issue
        } else if !label.isEmpty, settings.nameInUse(label) {
            problem = "A size named “\(label)” already exists."
        }
        if let problem {
            result.stringValue = problem
            result.textColor = width.stringValue.isEmpty || height.stringValue.isEmpty ? .secondaryLabelColor : .systemRed
        } else {
            let p = StagePreset(id: "", name: "", width: w, height: h, hiDPI: dpi)
            result.stringValue = "→ \(p.pixelWidth) × \(p.pixelHeight) pixels · \(StagePreset.ratio(w, h))"
            result.textColor = .secondaryLabelColor
        }
        addButton.isEnabled = problem == nil
    }

    @objc private func addCustom() {
        let w = Int(width.stringValue) ?? 0, h = Int(height.stringValue) ?? 0
        var label = name.stringValue.trimmingCharacters(in: .whitespaces)
        if label.isEmpty { label = "Custom \(w) × \(h)" }
        do {
            _ = try app.perform("add-preset", ["name": label, "width": w, "height": h, "hidpi": hiDPI.state == .on, "use": true])
            name.stringValue = ""
        } catch {
            result.stringValue = "\(error)"
            result.textColor = .systemRed
        }
        reload()
        customChanged()
    }
}

// MARK: - Presentation

final class PresentationPane: SettingsPane {
    private let preview = NSImageView()
    private let margin = NSSlider(value: 0, minValue: 0, maxValue: 30, target: nil, action: nil)
    private let marginLabel = NSTextField(labelWithString: "")
    private let corners = NSSlider(value: 0, minValue: 0, maxValue: 40, target: nil, action: nil)
    private let cornersLabel = NSTextField(labelWithString: "")
    private let shadow = NSButton(checkboxWithTitle: "Drop shadow under the window", target: nil, action: nil)
    private let background = NSPopUpButton()
    private let color = NSColorWell()
    private let gradientStart = NSColorWell()
    private let gradientEnd = NSColorWell()
    private let angle = NSSlider(value: 135, minValue: 0, maxValue: 360, target: nil, action: nil)
    private let angleLabel = NSTextField(labelWithString: "")
    private let chooseImage = NSButton()
    private let imageName = NSTextField(labelWithString: "")
    private var colorRow: NSView!
    private var gradientRow: NSView!
    private var imageRow: NSView!
    private var lastRendered: (StageLook, String)?

    override func build() {
        add(note("How a live window sits on the stage. With a margin, viewers see your window framed on a background, like a slide. Cards are unaffected."))
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.wantsLayer = true
        preview.layer?.cornerRadius = 6
        preview.layer?.masksToBounds = true
        preview.widthAnchor.constraint(equalToConstant: 400).isActive = true
        preview.heightAnchor.constraint(equalToConstant: 225).isActive = true
        preview.setAccessibilityLabel("Preview of the stage with a sample window")
        add(preview, spacingAfter: 14)

        for (slider, sel) in [(margin, #selector(marginMoved)), (corners, #selector(cornersMoved)), (angle, #selector(angleMoved))] {
            slider.target = self
            slider.action = sel
            slider.isContinuous = true
            slider.widthAnchor.constraint(equalToConstant: slider === angle ? 90 : 220).isActive = true
        }
        angle.toolTip = "Direction of the gradient"
        for l in [marginLabel, cornersLabel, angleLabel] {
            l.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            l.textColor = .secondaryLabelColor
        }
        shadow.target = self
        shadow.action = #selector(shadowToggled)
        for b in StageLook.Background.allCases { background.addItem(withTitle: b.title) }
        background.target = self
        background.action = #selector(backgroundChosen)
        for (well, sel) in [(color, #selector(colorChosen)), (gradientStart, #selector(gradientChosen)), (gradientEnd, #selector(gradientChosen))] {
            well.target = self
            well.action = sel
            well.widthAnchor.constraint(equalToConstant: 44).isActive = true
        }
        chooseImage.title = "Choose Image…"
        chooseImage.bezelStyle = .rounded
        chooseImage.target = self
        chooseImage.action = #selector(imageClicked)
        imageName.textColor = .secondaryLabelColor
        imageName.lineBreakMode = .byTruncatingMiddle
        colorRow = row(color)
        gradientRow = row(gradientStart, NSTextField(labelWithString: "to"), gradientEnd, angle, angleLabel, spacing: 6)
        imageRow = row(chooseImage, imageName)
        add(form([
            ("Margin:", row(margin, marginLabel)),
            ("Corner radius:", row(corners, cornersLabel)),
            ("", shadow),
            ("Background:", row(background, colorRow, gradientRow, imageRow, spacing: 12)),
        ]))
        add(row(button("Restore Defaults", #selector(restoreDefaults))))
    }

    override func reload() {
        let l = settings.look
        margin.doubleValue = l.margin
        marginLabel.stringValue = l.margin == 0 ? "None" : String(format: "%.0f%%", l.margin)
        corners.doubleValue = l.cornerRadius
        cornersLabel.stringValue = l.cornerRadius == 0 ? "Square" : String(format: "%.0f pt", l.cornerRadius)
        shadow.state = l.shadow ? .on : .off
        background.selectItem(at: StageLook.Background.allCases.firstIndex(of: l.background) ?? 0)
        color.color = NSColor(hex: l.color) ?? .black
        gradientStart.color = NSColor(hex: l.gradientStart) ?? .black
        gradientEnd.color = NSColor(hex: l.gradientEnd) ?? .black
        angle.doubleValue = l.gradientAngle
        angleLabel.stringValue = String(format: "%.0f°", l.gradientAngle)
        colorRow.isHidden = l.background != .color
        gradientRow.isHidden = l.background != .gradient
        imageRow.isHidden = l.background != .image
        imageName.stringValue = l.imagePath.map { ($0 as NSString).lastPathComponent } ?? "No image chosen"
        renderPreview(l)
    }

    private func renderPreview(_ l: StageLook) {
        let p = settings.preset
        if let last = lastRendered, last.0 == l, last.1 == p.id { return }
        lastRendered = (l, p.id)
        let stage = CGSize(width: p.width, height: p.height)
        let pixels = CGSize(width: 800, height: 800 * stage.height / stage.width)
        if let image = StageView.renderLook(l, stage: stage, pixels: pixels) {
            preview.image = NSImage(cgImage: image, size: NSSize(width: 400, height: 400 * stage.height / stage.width))
        }
    }

    private func update(_ change: (inout StageLook) -> Void) {
        var l = settings.look
        change(&l)
        app.setLook(l)
        reload()
    }

    @objc private func marginMoved() { update { $0.margin = margin.doubleValue.rounded() } }
    @objc private func cornersMoved() { update { $0.cornerRadius = corners.doubleValue.rounded() } }
    @objc private func angleMoved() { update { $0.gradientAngle = (angle.doubleValue / 5).rounded() * 5 } }
    @objc private func shadowToggled() { update { $0.shadow = shadow.state == .on } }
    @objc private func colorChosen() { update { $0.color = color.color.hexString } }

    @objc private func gradientChosen() {
        update {
            $0.gradientStart = gradientStart.color.hexString
            $0.gradientEnd = gradientEnd.color.hexString
        }
    }

    @objc private func backgroundChosen() {
        let b = StageLook.Background.allCases[background.indexOfSelectedItem]
        if b == .image, settings.look.imagePath == nil {
            imageClicked()
            return
        }
        update { $0.background = b }
    }

    @objc private func imageClicked() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a background for the stage. It fills the stage behind your window."
        panel.beginSheetModal(for: view.window!) { [weak self] response in
            guard let self else { return }
            if response == .OK, let url = panel.url {
                do {
                    _ = try self.app.perform("set", ["key": "look.image", "value": url.path])
                } catch {
                    let alert = NSAlert()
                    alert.messageText = "Couldn’t use that image"
                    alert.informativeText = "\(error)"
                    alert.runModal()
                }
            }
            self.reload()
        }
    }

    @objc private func restoreDefaults() { update { $0 = StageLook() } }
}

// MARK: - Sharing rules

final class RulesPane: SettingsPane {
    private let allowList = NSButton(radioButtonWithTitle: "Only allowed apps and windows (recommended)", target: nil, action: nil)
    private let allApps = NSButton(radioButtonWithTitle: "All apps except blocked apps", target: nil, action: nil)
    private let menus = NSButton(checkboxWithTitle: "Include menus and dialogs of the app on stage", target: nil, action: nil)
    private let secure = NSButton(checkboxWithTitle: "Hide the stage while typing a password (secure input)", target: nil, action: nil)
    private let allowed = ListTable(height: 150, empty: "No apps")
    private let blocked = ListTable(height: 150, empty: "No apps")
    private let exceptions = ListTable(height: 70, empty: "None this session")
    private let removeAllowed = NSButton()
    private let removeBlocked = NSButton()
    private let removeException = NSButton()

    override func build() {
        for (b, a) in [(allowList, #selector(modeChosen)), (allApps, #selector(modeChosen)),
                       (menus, #selector(menusToggled)), (secure, #selector(secureToggled))] {
            b.target = self
            b.action = a
        }
        add(form([("What can go on stage:", allowList), ("", allApps), ("", menus), ("", secure)]))
        add(separator())

        func column(_ title: String, _ list: ListTable, _ addAction: Selector, _ remove: NSButton, _ removeAction: Selector) -> NSStackView {
            let plus = NSButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: "Add \(title)")!, target: self, action: addAction)
            remove.image = NSImage(systemSymbolName: "minus", accessibilityDescription: "Remove from \(title)")
            remove.target = self
            remove.action = removeAction
            remove.isEnabled = false
            for b in [plus, remove] { b.bezelStyle = .smallSquare; b.widthAnchor.constraint(equalToConstant: 26).isActive = true }
            let buttons = NSStackView(views: [plus, remove])
            buttons.spacing = 0
            let col = NSStackView(views: [heading(title), list, buttons])
            col.orientation = .vertical
            col.alignment = .leading
            col.spacing = 6
            list.widthAnchor.constraint(equalTo: col.widthAnchor).isActive = true
            return col
        }
        allowed.onSelect = { [weak self] r in self?.removeAllowed.isEnabled = r != nil }
        blocked.onSelect = { [weak self] r in self?.removeBlocked.isEnabled = r != nil }
        exceptions.onSelect = { [weak self] r in self?.removeException.isEnabled = r != nil }
        let left = column("Allowed Apps", allowed, #selector(addAllowed(_:)), removeAllowed, #selector(removeAllowedApp))
        let right = column("Blocked Apps", blocked, #selector(addBlocked(_:)), removeBlocked, #selector(removeBlockedApp))
        let pair = NSStackView(views: [left, right])
        pair.distribution = .fillEqually
        pair.spacing = 16
        pair.alignment = .top
        pair.identifier = NSUserInterfaceItemIdentifier("full")
        add(pair)
        add(note("Blocked apps never appear on stage, even in All Apps mode, unless you allow one of their windows."))
        removeException.title = "Remove"
        removeException.bezelStyle = .rounded
        removeException.target = self
        removeException.action = #selector(removeExceptionClicked)
        add(heading("Window exceptions this session"))
        add(exceptions)
        add(row(removeException, button("Restore Default Blocks", #selector(restoreDefaults))))
    }

    override func reload() {
        allowList.state = policy.mode == .allowList ? .on : .off
        allApps.state = policy.mode == .anyExceptBlocked ? .on : .off
        menus.state = settings.includeMenus ? .on : .off
        secure.state = policy.passwordCurtain ? .on : .off
        allowed.rows = appRows(policy.allowedApps)
        blocked.rows = appRows(policy.blockedApps)
        exceptions.rows = policy.allowedWindows.values.map { ListTable.Row(id: "\($0.id)", title: "Allowed: " + $0.label) }
            + policy.blockedWindows.values.map { ListTable.Row(id: "\($0.id)", title: "Blocked: " + $0.label) }
    }

    private func appRows(_ bundles: Set<String>) -> [ListTable.Row] {
        bundles.map { b -> ListTable.Row in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b)
            let name = app.appName(b)
            return ListTable.Row(id: b, title: name, detail: url == nil ? "Not installed" : nil,
                                 icon: url.map { NSWorkspace.shared.icon(forFile: $0.path) }
                                     ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil))
        }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    @objc private func modeChosen(_ sender: NSButton) {
        if sender === allApps { app.setModeAnyExceptBlocked() } else { app.setModeAllowList() }
        reload()
    }

    @objc private func menusToggled() {
        if settings.includeMenus != (menus.state == .on) { app.toggleIncludeMenus() }
        reload()
    }

    @objc private func secureToggled() { policy.passwordCurtain = secure.state == .on }

    /// A menu of running apps, plus a file picker.
    private func pickApp(from sender: NSView, _ done: @escaping (String) -> Void) {
        let menu = NSMenu()
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
        for a in running {
            let item = NSMenuItem(title: a.localizedName ?? a.bundleIdentifier!, action: #selector(MenuAction.fire(_:)), keyEquivalent: "")
            let action = MenuAction { done(a.bundleIdentifier!) }
            item.target = action
            item.representedObject = action
            item.image = a.icon.map { icon in icon.size = NSSize(width: 16, height: 16); return icon }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let choose = NSMenuItem(title: "Choose App…", action: #selector(MenuAction.fire(_:)), keyEquivalent: "")
        let chooseAction = MenuAction { [weak self] in
            let panel = NSOpenPanel()
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.allowedContentTypes = [.applicationBundle]
            panel.beginSheetModal(for: self!.view.window!) { response in
                guard response == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
                done(id)
            }
        }
        choose.target = chooseAction
        choose.representedObject = chooseAction
        menu.addItem(choose)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func addAllowed(_ sender: NSButton) {
        pickApp(from: sender) { [weak self] id in
            guard let self else { return }
            let name = self.app.appName(id)
            if Policy.browsers.contains(id) || self.policy.isBlocked(app: id) {
                let why = Policy.browsers.contains(id)
                    ? "Every \(name) window and tab can appear on stage when focused, including private ones."
                    : "\(name) is blocked. Allowing it lets every \(name) window appear on stage when focused."
                guard self.app.confirm(title: "Always allow \(name)?", text: why, button: "Always Allow") else { return }
            }
            self.policy.allowApp(id)
            self.app.reevaluate()
            self.reload()
        }
    }

    @objc private func addBlocked(_ sender: NSButton) {
        pickApp(from: sender) { [weak self] id in
            self?.policy.blockApp(id)
            self?.app.reevaluate()
            self?.reload()
        }
    }

    @objc private func removeAllowedApp() {
        guard let r = allowed.selected else { return }
        policy.removeAllowedApp(r.id)
        app.reevaluate()
        reload()
    }

    @objc private func removeBlockedApp() {
        guard let r = blocked.selected else { return }
        policy.unblockApp(r.id)
        app.reevaluate()
        reload()
    }

    @objc private func removeExceptionClicked() {
        guard let r = exceptions.selected, let id = UInt32(r.id) else { return }
        policy.removeWindowException(CGWindowID(id))
        app.reevaluate()
        reload()
    }

    @objc private func restoreDefaults() {
        app.restoreDefaultBlocks()
        reload()
    }
}

/// A closure as a menu item target.
final class MenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func fire(_ sender: Any?) { run() }
}

// MARK: - Cards

final class CardsPane: SettingsPane, NSTextFieldDelegate {
    private let startingPreview = NSImageView()
    private let hiddenPreview = NSImageView()
    private let startingTitle = NSTextField()
    private let startingSubtitle = NSTextField()
    private let hiddenTitle = NSTextField()
    private let hiddenSubtitle = NSTextField()
    private let background = NSPopUpButton()
    private let colorWell = NSColorWell()
    private let chooseImage = NSButton()
    private let imageName = NSTextField(labelWithString: "")
    private var lastRendered: CardStyle?

    override func build() {
        add(note("Viewers see the Starting card before anything goes live, and the Hidden card whenever the stage is covered (by you, a password field, a locked screen or a blocked window)."))
        func preview(_ image: NSImageView, _ caption: String) -> NSStackView {
            image.imageScaling = .scaleProportionallyUpOrDown
            image.wantsLayer = true
            image.layer?.cornerRadius = 6
            image.layer?.masksToBounds = true
            image.widthAnchor.constraint(equalToConstant: 272).isActive = true
            image.heightAnchor.constraint(equalToConstant: 153).isActive = true
            let label = NSTextField(labelWithString: caption)
            label.font = .systemFont(ofSize: 11, weight: .medium)
            label.textColor = .secondaryLabelColor
            let s = NSStackView(views: [image, label])
            s.orientation = .vertical
            s.spacing = 4
            return s
        }
        add(row(preview(startingPreview, "Starting"), preview(hiddenPreview, "Hidden"), spacing: 28), spacingAfter: 14)

        for f in [startingTitle, startingSubtitle, hiddenTitle, hiddenSubtitle] {
            f.delegate = self
            f.widthAnchor.constraint(equalToConstant: 300).isActive = true
        }
        startingSubtitle.placeholderString = "Optional, e.g. We’ll begin at 10:05"
        hiddenSubtitle.placeholderString = "Optional, e.g. Back after this slide"
        for b in CardStyle.Background.allCases { background.addItem(withTitle: b.title) }
        background.target = self
        background.action = #selector(backgroundChosen)
        colorWell.target = self
        colorWell.action = #selector(colorChosen)
        colorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
        chooseImage.title = "Choose Image…"
        chooseImage.bezelStyle = .rounded
        chooseImage.target = self
        chooseImage.action = #selector(imageClicked)
        imageName.textColor = .secondaryLabelColor
        imageName.lineBreakMode = .byTruncatingMiddle
        add(form([
            ("Starting title:", startingTitle),
            ("Subtitle:", startingSubtitle),
            ("Hidden title:", hiddenTitle),
            ("Subtitle:", hiddenSubtitle),
            ("Background:", row(background, colorWell, chooseImage, imageName)),
        ]))
        add(row(button("Restore Defaults", #selector(restoreDefaults))))
    }

    override func reload() {
        let c = settings.cards
        set(startingTitle, c.startingTitle)
        set(startingSubtitle, c.startingSubtitle)
        set(hiddenTitle, c.hiddenTitle)
        set(hiddenSubtitle, c.hiddenSubtitle)
        background.selectItem(at: CardStyle.Background.allCases.firstIndex(of: c.background) ?? 0)
        colorWell.color = c.nsColor
        colorWell.isHidden = c.background != .color
        chooseImage.isHidden = c.background != .image
        imageName.isHidden = c.background != .image
        imageName.stringValue = c.imagePath.map { ($0 as NSString).lastPathComponent } ?? "No image chosen"
        renderPreviews(c)
    }

    private func renderPreviews(_ c: CardStyle) {
        guard c != lastRendered else { return }
        lastRendered = c
        let size = CGSize(width: 544, height: 306)
        for (view, kind) in [(startingPreview, CardStyle.Kind.starting), (hiddenPreview, .hidden)] {
            if let image = StageView.renderCard(c, kind: kind, size: size) {
                view.image = NSImage(cgImage: image, size: NSSize(width: 272, height: 153))
            }
            view.setAccessibilityLabel("\(kind.title) card preview: \(c.title(kind)). \(c.subtitle(kind))")
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        var c = settings.cards
        c.startingTitle = startingTitle.stringValue
        c.startingSubtitle = startingSubtitle.stringValue
        c.hiddenTitle = hiddenTitle.stringValue
        c.hiddenSubtitle = hiddenSubtitle.stringValue
        app.setCards(c)
        renderPreviews(c)
    }

    @objc private func backgroundChosen() {
        let b = CardStyle.Background.allCases[background.indexOfSelectedItem]
        if b == .image, settings.cards.imagePath == nil {
            imageClicked()
            return
        }
        var c = settings.cards
        c.background = b
        app.setCards(c)
        reload()
    }

    @objc private func colorChosen() {
        var c = settings.cards
        c.color = colorWell.color.hexString
        c.background = .color
        app.setCards(c)
        reload()
    }

    @objc private func imageClicked() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a background for the cards. It fills the stage and is darkened slightly so the text stays readable."
        panel.beginSheetModal(for: view.window!) { [weak self] response in
            guard let self else { return }
            if response == .OK, let url = panel.url {
                do {
                    _ = try self.app.perform("set", ["key": "card.image", "value": url.path])
                } catch {
                    let alert = NSAlert()
                    alert.messageText = "Couldn’t use that image"
                    alert.informativeText = "\(error)"
                    alert.runModal()
                }
            }
            self.reload()
        }
    }

    @objc private func restoreDefaults() {
        app.setCards(CardStyle())
        for f in [startingTitle, startingSubtitle, hiddenTitle, hiddenSubtitle] { f.abortEditing() }
        reload()
    }
}

// MARK: - Shortcuts

final class ShortcutsPane: SettingsPane {
    private var recorders: [ShortcutAction: ShortcutRecorder] = [:]
    private var warnings: [ShortcutAction: NSTextField] = [:]

    override func build() {
        add(note("Click a shortcut, then press the new keys. Delete clears it; Escape cancels. Shortcuts work everywhere and need Control, Option or Command (function keys work alone)."))
        var rows: [(String, NSView)] = []
        for action in ShortcutAction.allCases {
            let recorder = ShortcutRecorder()
            let warning = NSTextField(labelWithString: "")
            warning.font = .systemFont(ofSize: 11)
            warning.textColor = .systemOrange
            warning.lineBreakMode = .byTruncatingTail
            warning.widthAnchor.constraint(lessThanOrEqualToConstant: 220).isActive = true
            recorder.onRecording = { [weak self] on in self?.app.hotKeysSuspended = on }
            recorder.onProblem = { [weak self] problem in
                guard let self else { return }
                if let problem { warning.stringValue = problem } else { self.updateWarning(action) }
            }
            recorder.onChange = { [weak self] shortcut in
                guard let self else { return nil }
                if let shortcut, let other = self.settings.action(using: shortcut, except: action) {
                    return "Already used for “\(other.title)”."
                }
                self.settings.setShortcut(shortcut, for: action)
                self.app.registerHotKeys()
                return nil
            }
            recorders[action] = recorder
            warnings[action] = warning
            rows.append((action.title + ":", row(recorder, warning)))
        }
        let grid = form(rows)
        grid.column(at: 0).width = 210
        add(grid)
        add(row(button("Restore Defaults", #selector(restoreDefaults))))
    }

    override func reload() {
        for action in ShortcutAction.allCases {
            guard let recorder = recorders[action], !recorder.isRecording else { continue }
            recorder.shortcut = settings.shortcut(for: action)
            updateWarning(action)
        }
    }

    private func updateWarning(_ action: ShortcutAction) {
        warnings[action]?.stringValue = app.unavailableShortcuts[action] != nil ? "In use by another app" : ""
    }

    func stopRecording() {
        for r in recorders.values { r.stop() }
    }

    @objc private func restoreDefaults() {
        stopRecording()
        settings.resetShortcuts()
        app.registerHotKeys()
        reload()
    }
}

// MARK: - Automation

final class AutomationPane: SettingsPane {
    private let enabled = NSButton(checkboxWithTitle: "Allow scripts and agents to control Upstager", target: nil, action: nil)
    private let cliState = NSTextField(labelWithString: "")
    private let installButton = NSButton()
    static let linkPath = "/usr/local/bin/upstager"

    private var executable: String { Bundle.main.executableURL?.path ?? "/Applications/Upstager.app/Contents/MacOS/Upstager" }

    private var claudeCommand: String { "claude mcp add upstager -- \"\(executable)\" mcp" }

    private var mcpJSON: String {
        """
        {
          "mcpServers": {
            "upstager": { "command": "\(executable)", "args": ["mcp"] }
          }
        }
        """
    }

    override func build() {
        enabled.target = self
        enabled.action = #selector(enabledToggled)
        add(enabled)
        add(note("Commands arrive through a private socket that only your user account can open. Anything that can run commands as you can then show, hide and change what’s on stage."), spacingAfter: 16)

        add(heading("Command line"))
        installButton.bezelStyle = .rounded
        installButton.target = self
        installButton.action = #selector(installCLI)
        add(row(installButton, cliState))
        add(code("upstager status\nupstager windows --app Safari\nupstager show <window-id> --allow\nupstager hide\nupstager set stage.switchDelay 0.25\nupstager snapshot ~/Desktop/stage.png"))
        add(note("upstager help lists every command; each prints JSON. Without the link, the tool is at \(executable)"), spacingAfter: 16)

        add(heading("AI agents (MCP)"))
        add(note("Upstager is an MCP server: agents get tools to read the state, list windows, put one on stage, hide, change settings and take a snapshot of what viewers see."))
        add(row(code(claudeCommand), copyButton(claudeCommand)))
        add(row(code(mcpJSON), copyButton(mcpJSON)), spacingAfter: 16)

        add(heading("Links"))
        add(note("upstager://hide, upstager://reveal, upstager://show?window=<id>, upstager://set/card.hidden.title/Back%20soon — for Shortcuts, Raycast and Stream Deck. Every command works as a URL."))
        add(row(button("Automation Guide…", #selector(openDocs))))
    }

    private func code(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        field.isSelectable = true
        field.drawsBackground = true
        field.backgroundColor = .textBackgroundColor
        field.isBordered = true
        field.usesSingleLineMode = false
        field.cell?.wraps = true
        field.lineBreakMode = .byCharWrapping
        let width: CGFloat = 496
        let height = field.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10_000)).height ?? 40
        field.widthAnchor.constraint(equalToConstant: width).isActive = true
        field.heightAnchor.constraint(equalToConstant: ceil(height) + 2).isActive = true
        return field
    }

    private func copyButton(_ text: String) -> NSButton {
        let b = NSButton(title: "Copy", target: self, action: #selector(copyText(_:)))
        b.bezelStyle = .rounded
        b.toolTip = text
        return b
    }

    override func reload() {
        enabled.state = settings.automationEnabled ? .on : .off
        let target = try? FileManager.default.destinationOfSymbolicLink(atPath: Self.linkPath)
        let installed = target.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path == URL(fileURLWithPath: executable).resolvingSymlinksInPath().path } ?? false
        installButton.title = installed ? "Reinstall Command-Line Tool…" : "Install Command-Line Tool…"
        cliState.stringValue = installed ? "Installed at \(Self.linkPath)" : (target != nil ? "\(Self.linkPath) points elsewhere" : "Not installed")
        cliState.textColor = installed ? .secondaryLabelColor : .systemOrange
    }

    @objc private func enabledToggled() {
        _ = try? app.perform("set", ["key": "automation.enabled", "value": enabled.state == .on])
        reload()
    }

    @objc private func copyText(_ sender: NSButton) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(sender.toolTip ?? "", forType: .string)
        app.toast.show("Copied", symbol: "doc.on.doc")
    }

    /// A link in /usr/local/bin, made with an administrator prompt.
    @objc private func installCLI() {
        let quoted = executable.replacingOccurrences(of: "'", with: "'\\''")
        let shell = "mkdir -p /usr/local/bin && ln -sf '\(quoted)' \(Self.linkPath)"
        let script = "do shell script \"\(shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&error)
        if let error, (error[NSAppleScript.errorNumber] as? Int) != -128 {
            let alert = NSAlert()
            alert.messageText = "Couldn’t install the command"
            alert.informativeText = (error[NSAppleScript.errorMessage] as? String ?? "") + "\n\nYou can make the link yourself:\nsudo ln -sf \"\(executable)\" \(Self.linkPath)"
            alert.beginSheetModal(for: view.window!)
        }
        reload()
    }

    @objc private func openDocs() {
        NSWorkspace.shared.open(URL(string: "https://github.com/jhammond045/upstager/blob/main/docs/AUTOMATION.md")!)
    }
}
