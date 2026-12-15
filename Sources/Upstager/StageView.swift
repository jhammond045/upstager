import AppKit
import CoreImage
import QuartzCore

enum CurtainReason: Equatable {
    case manual, secureInput, locked
    /// A window or app on stage was just blocked: covered until something allowed is live.
    case revoked
}

/// What the stage is doing, as the presenter should understand it.
enum StageMode: Equatable {
    case off
    /// Nothing confirmed on stage yet: viewers see "Starting soon".
    case ready
    /// Frames from the target window are arriving.
    case live
    /// A new window was requested; the previous picture stays until its first frame.
    case switching
    /// Focus is on something not allowed: a copy of the last frame stays up.
    case hold
    case curtain(CurtainReason)
    /// Capture failed: viewers see the curtain card.
    case error

    /// Modes in which viewers see a card instead of a window.
    var showsCard: Bool {
        switch self {
        case .off, .ready, .curtain, .error: return true
        case .live, .switching, .hold: return false
        }
    }
}

/// Draws the stage picture. One copy fills the stage display; another is in the preview.
final class StageView: NSView {
    private let root = CALayer()
    private let content = CALayer()
    /// The previous picture, on top, faded out once the new window's first frame arrives.
    private let outgoing = CALayer()
    private let card = CALayer()
    private let cardArt = StageArt(beamStrength: 0.16, floor: false)
    private let cardTitle = CATextLayer()
    /// Only the preview, and only when hidden by hand, shows the card translucent, so the
    /// presenter can see what a reveal would show. Every protective curtain is opaque.
    private let isPreview: Bool

    init(frame: NSRect, isPreview: Bool) {
        self.isPreview = isPreview
        super.init(frame: frame)
        root.backgroundColor = NSColor.black.cgColor
        layer = root
        wantsLayer = true
        layerContentsRedrawPolicy = .never

        for l in [content, outgoing] {
            l.contentsGravity = .resizeAspect
            root.addSublayer(l)
        }
        outgoing.opacity = 0

        card.backgroundColor = NSColor.black.cgColor
        card.addSublayer(cardArt.layer)
        card.opacity = 0
        cardTitle.alignmentMode = .center
        cardTitle.foregroundColor = NSColor(white: 0.92, alpha: 1).cgColor
        cardTitle.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        cardTitle.contentsScale = 2
        card.addSublayer(cardTitle)
        root.addSublayer(card)
        layoutLayers()
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        layoutLayers()
    }

    private func layoutLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let b = bounds
        for l in [content, outgoing, card] { l.frame = b }
        cardArt.layout(in: b)
        // Sized by both dimensions, so narrow (portrait) stages don't overflow.
        let titleSize = max(11, min(b.height * 0.05, b.width * 0.045))
        cardTitle.fontSize = titleSize
        cardTitle.frame = CGRect(x: 0, y: b.midY - titleSize * 0.7, width: b.width, height: titleSize * 1.4)
        CATransaction.commit()
    }

    func setContents(_ contents: Any?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.contents = contents
        CATransaction.commit()
    }

    /// Put a still of the old picture on top, ready to fade (nil removes it at once).
    func holdOutgoing(_ image: CGImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outgoing.removeAllAnimations()
        outgoing.contents = image
        outgoing.opacity = image == nil ? 0 : 1
        CATransaction.commit()
    }

    func fadeOutgoing(duration: Double) {
        guard outgoing.opacity > 0 else { return }
        fade(outgoing, to: 0, duration: duration)
    }

    /// Cards appear instantly (hiding must never lag); they fade away on reveal.
    func setMode(_ mode: StageMode, fadeDuration: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch mode {
        case .ready: cardTitle.string = "Starting soon"
        case .curtain, .error: cardTitle.string = "Back in a moment"
        case .off: cardTitle.string = ""
        case .live, .switching, .hold: break
        }
        CATransaction.commit()
        if mode.showsCard {
            outgoing.removeAllAnimations()
            fade(card, to: isPreview && mode == .curtain(.manual) ? 0.82 : 1, duration: 0)
        } else {
            fade(card, to: 0, duration: fadeDuration)
        }
    }

    private func fade(_ layer: CALayer, to target: Float, duration: Double) {
        let from = layer.presentation()?.opacity ?? layer.opacity
        layer.removeAnimation(forKey: "fade")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = target
        CATransaction.commit()
        guard duration > 0, from != target else { return }
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = from
        anim.toValue = target
        anim.duration = duration * Double(abs(target - from))
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "fade")
    }
}

/// Fans frames out to every StageView, crossfades between windows, and keeps a stable copy
/// for holds.
final class StageRenderer {
    private(set) var views: [StageView] = []
    private var lastSurface: IOSurface?
    /// A copy of the picture, made on hold, so it can't change underneath.
    private var frozen: CGImage?
    private var fadePending = false
    private var fallbackFade: DispatchWorkItem?
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    /// Already zero when Reduce Motion is on.
    var fadeDuration: Double = 0.2
    private var mode: StageMode = .ready

    func add(_ view: StageView) {
        views.append(view)
        view.setContents(frozen ?? lastSurface)
        view.setMode(mode, fadeDuration: 0)
    }

    func remove(_ view: StageView) {
        views.removeAll { $0 === view }
    }

    func show(surface: IOSurface) {
        lastSurface = surface
        frozen = nil
        for v in views { v.setContents(surface) }
        if fadePending {
            fadePending = false
            fallbackFade?.cancel()
            for v in views { v.fadeOutgoing(duration: fadeDuration) }
        }
    }

    /// Replace the live surface with a copy. Capture recycles its surfaces, so without the
    /// copy a held frame could keep changing underneath.
    func freeze() {
        guard let image = snapshot() else { return }
        frozen = image
        for v in views { v.setContents(image) }
    }

    /// Forget every picture: nothing previously shown can reappear.
    func clear() {
        cancelCrossfade()
        lastSurface = nil
        frozen = nil
        for v in views { v.setContents(nil) }
    }

    func cancelCrossfade() {
        fadePending = false
        fallbackFade?.cancel()
        for v in views { v.holdOutgoing(nil) }
    }

    /// A different window is about to go on stage: keep the current picture on top and fade
    /// it out when the new window's first frame arrives (or after a second, whichever is first).
    func beginCrossfade() {
        guard fadeDuration > 0, !mode.showsCard, let image = frozen ?? snapshot() else { return }
        for v in views { v.holdOutgoing(image) }
        fadePending = true
        fallbackFade?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.fadePending else { return }
            self.fadePending = false
            for v in self.views { v.fadeOutgoing(duration: self.fadeDuration) }
        }
        fallbackFade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    func setMode(_ mode: StageMode) {
        self.mode = mode
        if mode.showsCard { cancelCrossfade() }
        for v in views { v.setMode(mode, fadeDuration: fadeDuration) }
    }

    private func snapshot() -> CGImage? {
        if let frozen { return frozen }
        guard let surface = lastSurface else { return nil }
        let image = CIImage(ioSurface: surface)
        return ciContext.createCGImage(image, from: image.extent)
    }
}

/// Full-screen window on the stage display. If there is no stage display it is an ordinary
/// window instead, which a call app can share as a single window.
final class StageWindow: NSWindow {
    init(view: StageView, screen: NSScreen?, aspect: NSSize) {
        if let screen {
            super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            setFrame(screen.frame, display: true)
            // Above the stage display's own menu bar and Dock.
            level = .screenSaver
            ignoresMouseEvents = true
            collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        } else {
            let width: CGFloat = 960
            let rect = NSRect(x: 120, y: 120, width: width, height: width * aspect.height / aspect.width)
            super.init(contentRect: rect, styleMask: [.titled, .resizable, .miniaturizable], backing: .buffered, defer: false)
            title = "Upstager Stage"
            contentAspectRatio = aspect
            collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
        isReleasedWhenClosed = false
        backgroundColor = .black
        contentView = view
        orderFrontRegardless()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Floating presenter-only preview: the stage picture plus a status strip that says
/// what is happening and why.
final class PreviewPanel: NSPanel {
    var onClose: (() -> Void)?
    static let stripHeight: CGFloat = 26

    private let icon = NSImageView()
    private let label = NSTextField(labelWithString: "")
    /// A persistent warning (e.g. All Apps Mode), ahead of the title so truncation can't hide it.
    private let badge = NSTextField(labelWithString: "")

    init(view: StageView, aspect: NSSize) {
        let width: CGFloat = 340
        let size = NSSize(width: width, height: width * aspect.height / aspect.width + Self.stripHeight)
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: visible.maxX - size.width - 16, y: visible.minY + 16)
        super.init(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        title = "Upstager — Stage Preview"
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        // Not a guarantee (macOS may ignore it), so the README says to share only the stage.
        sharingType = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = NSSize(width: 220, height: 160)

        let container = NSView()
        badge.font = .systemFont(ofSize: 10, weight: .bold)
        badge.textColor = .black
        badge.drawsBackground = true
        badge.backgroundColor = .systemOrange
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 4
        badge.isHidden = true
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        let strip = NSStackView(views: [badge, icon, label])
        strip.orientation = .horizontal
        strip.spacing = 6
        strip.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        icon.symbolConfiguration = .init(pointSize: 12, weight: .semibold)
        strip.setAccessibilityElement(true)
        strip.setAccessibilityRole(.staticText)

        for v in [view, strip] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(v)
        }
        NSLayoutConstraint.activate([
            strip.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            strip.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            strip.heightAnchor.constraint(equalToConstant: Self.stripHeight),
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: strip.topAnchor),
        ])
        contentView = container
        setFrameAutosaveName("UpstagerPreview")
    }

    /// symbol: an SF Symbol name.
    func setStatus(symbol: String, text: String, tint: NSColor, badge warning: String? = nil) {
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.contentTintColor = tint
        label.stringValue = text
        badge.stringValue = warning.map { " \($0.uppercased()) " } ?? ""
        badge.isHidden = warning == nil
        let prefix = warning.map { "\($0) mode. " } ?? ""
        icon.superview?.setAccessibilityLabel("Stage status: \(prefix)\(text)")
    }

    func fitAspect(_ aspect: NSSize) {
        var frame = self.frame
        let content = contentRect(forFrameRect: frame)
        let chrome = frame.height - content.height
        frame.size.height = content.width * aspect.height / aspect.width + Self.stripHeight + chrome
        setFrame(frame, display: true)
    }

    override func close() {
        super.close()
        onClose?()
    }
}

/// Outline around the real window that is on stage, so you always know what's live.
/// Solid red when following focus, dashed blue when pinned. Kept inside the display, so it
/// stays visible around maximised and full-screen windows.
final class OnAirBorder {
    private let window: NSWindow
    private let ring = CAShapeLayer()
    /// A soft dark line under the colour, so it shows against bright red or white windows.
    private let under = CAShapeLayer()
    private static let outset: CGFloat = 4
    private static let lineWidth: CGFloat = 3

    init() {
        window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .statusBar
        window.sharingType = .none
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary, .transient]
        let view = NSView()
        view.wantsLayer = true
        ring.fillColor = nil
        ring.lineWidth = Self.lineWidth
        under.fillColor = nil
        under.lineWidth = Self.lineWidth + 2
        under.strokeColor = NSColor(white: 0, alpha: 0.35).cgColor
        view.layer?.addSublayer(under)
        view.layer?.addSublayer(ring)
        window.contentView = view
    }

    private var lastShown: (CGRect, Bool)?

    func show(around frame: CGRect, pinned: Bool) {
        // Called every tick: touch the window only when something changed.
        if window.isVisible, let last = lastShown, last.0 == frame, last.1 == pinned { return }
        lastShown = (frame, pinned)
        var rect = Windows.appKitRect(frame).insetBy(dx: -Self.outset, dy: -Self.outset)
        let centre = NSPoint(x: rect.midX, y: rect.midY)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(centre) }) {
            rect = rect.intersection(screen.frame)
        }
        guard !rect.isEmpty else { hide(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        window.setFrame(rect, display: false)
        let inner = CGRect(origin: .zero, size: rect.size).insetBy(dx: Self.lineWidth / 2, dy: Self.lineWidth / 2)
        ring.frame = CGRect(origin: .zero, size: rect.size)
        ring.path = CGPath(roundedRect: inner, cornerWidth: 11, cornerHeight: 11, transform: nil)
        under.frame = ring.frame
        under.path = ring.path
        under.lineDashPattern = pinned ? [10, 6] : nil
        ring.strokeColor = (pinned ? NSColor.systemBlue : NSColor.systemRed).cgColor
        ring.lineDashPattern = pinned ? [10, 6] : nil
        CATransaction.commit()
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func hide() {
        guard window.isVisible else { return }
        window.orderOut(nil)
    }
}
