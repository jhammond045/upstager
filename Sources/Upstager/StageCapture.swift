import AppKit
@preconcurrency import IOSurface
@preconcurrency import ScreenCaptureKit

/// Captures one window for the stage.
///
/// By default it captures exactly one window (ScreenCaptureKit's desktop-independent window
/// filter): nothing else can appear, not even the same app's other windows, dialogs or menus.
///
/// With `includeMenus`, it captures the window's region of its real display with only the
/// window's own app included, so the app's menus, popovers and sheets come along. The app's
/// other ordinary windows are excluded when the capture starts, but anything that app opens
/// later inside that region can appear.
@MainActor
final class StageCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    /// Each frame with the id of the window it was captured for.
    var onFrame: ((IOSurface, CGWindowID) -> Void)?
    var onError: ((String) -> Void)?

    var includeMenus = false {
        didSet { if oldValue != includeMenus { applied = nil; setTarget(desired) } }
    }

    /// The stage's size in pixels: no point capturing more than it can show.
    var maxPixels = CGSize(width: 1920, height: 1080) {
        didSet { if oldValue != maxPixels { applied = nil; setTarget(desired) } }
    }

    private struct Applied: Equatable {
        var windowID: CGWindowID
        var displayID: CGDirectDisplayID
        var source: CGRect
        var size: CGSize
        var includeMenus: Bool
    }

    private var stream: SCStream?
    private var desired: WindowInfo?
    private var applied: Applied?
    private var busy = false
    private var dirty = false
    private let sampleQueue = DispatchQueue(label: "upstager.capture", qos: .userInteractive)
    /// Which window the running stream is capturing; read on the sample queue.
    private nonisolated let tag = WindowTag()

    /// Capture this window (or stop, for nil). Cheap to call every tick: only changes are applied.
    func setTarget(_ window: WindowInfo?) {
        desired = window
        if window == nil { tag.set(0) }
        if busy { dirty = true; return }
        busy = true
        Task { @MainActor in
            repeat {
                dirty = false
                await applyOnce()
            } while dirty
            busy = false
        }
    }

    func retry() {
        applied = nil
        setTarget(desired)
    }

    private func applyOnce() async {
        guard let w = desired else {
            await stop()
            return
        }
        guard let displayID = Windows.display(for: w.frame) else {
            fail("Couldn't find the display \(w.appName) is on.")
            return
        }
        let displayBounds = CGDisplayBounds(displayID)
        let scale = max(1, CGFloat(CGDisplayPixelsWide(displayID)) / max(1, displayBounds.width))

        var source = CGRect.zero
        if includeMenus {
            source = w.frame.intersection(displayBounds)
            guard !source.isNull, source.width >= 8, source.height >= 8 else { return }
            source.origin.x -= displayBounds.minX
            source.origin.y -= displayBounds.minY
            source = source.integral
        }
        let size = includeMenus ? source.size : w.frame.size
        let next = Applied(windowID: w.id, displayID: displayID, source: source, size: size, includeMenus: includeMenus)
        if applied == next { return }
        let filterChanged = applied?.windowID != w.id || applied?.displayID != displayID
            || applied?.includeMenus != includeMenus
        let config = Self.configuration(size: size, source: includeMenus ? source : nil, scale: scale, maxPixels: maxPixels)

        do {
            if filterChanged {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                let filter: SCContentFilter
                if includeMenus {
                    guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }),
                          let scApp = content.applications.first(where: { $0.processID == w.pid })
                    else {
                        fail("\(w.appName) isn't available to capture.")
                        return
                    }
                    let others = content.windows.filter {
                        $0.owningApplication?.processID == w.pid
                            && $0.windowID != w.id
                            && $0.windowLayer == 0
                            && !w.frame.insetBy(dx: -2, dy: -2).contains($0.frame)
                    }
                    filter = SCContentFilter(display: scDisplay, including: [scApp], exceptingWindows: others)
                } else {
                    guard let scWindow = content.windows.first(where: { $0.windowID == w.id }) else {
                        fail("That \(w.appName) window isn't available to capture.")
                        return
                    }
                    filter = SCContentFilter(desktopIndependentWindow: scWindow)
                }
                if let stream {
                    try await stream.updateContentFilter(filter)
                    try await stream.updateConfiguration(config)
                } else {
                    let s = SCStream(filter: filter, configuration: config, delegate: self)
                    try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
                    try await s.startCapture()
                    stream = s
                }
                tag.set(w.id)
                log("capture: now \(w.label) [\(w.id)]\(includeMenus ? " with menus" : "")")
            } else {
                try await stream?.updateConfiguration(config)
            }
            applied = next
        } catch {
            fail(error.localizedDescription)
            await stop()
        }
    }

    private func fail(_ message: String) {
        log("capture error: \(message)")
        onError?(message)
    }

    private func stop() async {
        tag.set(0)
        applied = nil
        guard let s = stream else { return }
        stream = nil
        try? await s.stopCapture()
        log("capture: stopped")
    }

    private static func configuration(size: CGSize, source: CGRect?, scale: CGFloat, maxPixels: CGSize) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        if let source { config.sourceRect = source }
        // Native resolution, but never more pixels than the stage can show.
        var width = size.width * scale
        var height = size.height * scale
        let fit = min(1, maxPixels.width / max(1, width), maxPixels.height / max(1, height))
        width *= fit
        height *= fit
        config.width = max(2, Int(width))
        config.height = max(2, Int(height))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.queueDepth = 6
        // No backgroundColor: SCStreamConfiguration doesn't retain it on macOS 14, so a
        // temporary CGColor is freed under it and crashes the next config copy. Black is the default.
        return config
    }

    // MARK: SCStreamOutput / SCStreamDelegate (called off the main thread)

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        let windowID = tag.get()
        guard type == .screen, windowID != 0,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: statusRaw) == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let surfaceRef = CVPixelBufferGetIOSurface(pixelBuffer)
        else { return }
        let surface = surfaceRef.takeUnretainedValue()
        DispatchQueue.main.async { [weak self] in
            self?.onFrame?(surface, windowID)
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let message = error.localizedDescription
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            log("capture stopped by system: \(message)")
            self.tag.set(0)
            self.stream = nil
            self.applied = nil
            self.onError?(message)
        }
    }
}

/// The window id of the running stream, shared with the capture queue.
final class WindowTag: @unchecked Sendable {
    private let lock = NSLock()
    private var value: CGWindowID = 0
    func set(_ v: CGWindowID) { lock.lock(); value = v; lock.unlock() }
    func get() -> CGWindowID { lock.lock(); defer { lock.unlock() }; return value }
}
