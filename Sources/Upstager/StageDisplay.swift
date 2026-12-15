import AppKit
import CGVirtualDisplayBridge

/// The invisible display that video-call apps share. It lives as long as this object.
/// Its size can change without it going away, so a call that is sharing it keeps sharing.
final class StageDisplay {
    let displayID: CGDirectDisplayID
    private let handle: AnyObject
    private(set) var preset: StagePreset

    /// The real displays' positions and modes just before the stage appeared.
    private let before: [CGDirectDisplayID: (origin: CGPoint, mode: CGDisplayMode?)]

    init?(preset: StagePreset) {
        // macOS keeps a separate saved arrangement for "these displays plus the stage", and
        // applies it when the stage appears. Record the real displays first, so anything it
        // changes can be put back: adding the stage must never move or resize a real display.
        var snapshot: [CGDirectDisplayID: (origin: CGPoint, mode: CGDisplayMode?)] = [:]
        for d in Self.physicalDisplays() {
            snapshot[d] = (CGDisplayBounds(d).origin, CGDisplayCopyDisplayMode(d))
        }
        before = snapshot
        var id: CGDirectDisplayID = 0
        guard let handle = UPCreateVirtualDisplay(
            "Upstager Stage",
            UInt32(StagePreset.maxPixels.width),
            UInt32(StagePreset.maxPixels.height),
            &id
        ) else {
            log("virtual display: private API unavailable or refused")
            return nil
        }
        self.handle = handle as AnyObject
        self.displayID = id
        self.preset = preset
        log("virtual display created: id \(id)")
        guard apply(preset) else { return nil }
        tuckIntoCorner()
        // macOS applies its saved arrangement a moment later; check twice.
        for delay in [0.5, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.restoreRealDisplays() }
        }
    }

    /// Put back any real display whose position or mode changed when the stage appeared.
    private func restoreRealDisplays() {
        var config: CGDisplayConfigRef?
        var changed: [String] = []
        CGBeginDisplayConfiguration(&config)
        for (d, saved) in before where CGDisplayIsOnline(d) != 0 {
            if let mode = saved.mode, let now = CGDisplayCopyDisplayMode(d),
               now.width != mode.width || now.pixelWidth != mode.pixelWidth || now.refreshRate != mode.refreshRate {
                CGConfigureDisplayWithDisplayMode(config, d, mode, nil)
                changed.append("\(d) mode \(now.width)→\(mode.width)")
            }
            if CGDisplayBounds(d).origin != saved.origin {
                CGConfigureDisplayOrigin(config, d, Int32(saved.origin.x), Int32(saved.origin.y))
                changed.append("\(d) origin \(CGDisplayBounds(d).origin)→\(saved.origin)")
            }
        }
        guard !changed.isEmpty else {
            CGCancelDisplayConfiguration(config)
            return
        }
        CGCompleteDisplayConfiguration(config, .forSession)
        log("restored real displays: \(changed.joined(separator: ", "))")
        tuckIntoCorner()
    }

    /// Switch the display to this size. Returns false if macOS refused.
    @discardableResult
    func apply(_ preset: StagePreset) -> Bool {
        guard UPSetVirtualDisplayMode(handle, UInt32(preset.width), UInt32(preset.height), preset.hiDPI) else {
            log("virtual display: mode \(preset.label) refused")
            return false
        }
        self.preset = preset
        selectMode(preset)
        log("virtual display: now \(preset.label) (\(preset.pixelWidth) × \(preset.pixelHeight) px)")
        return true
    }

    /// macOS picks a mode of its own choosing, and publishes the new modes a moment after
    /// they are set. Keep insisting on the one asked for until it sticks.
    private func selectMode(_ preset: StagePreset, attempt: Int = 0) {
        guard self.preset == preset else { return }  // superseded by a newer choice
        if let current = CGDisplayCopyDisplayMode(displayID),
           current.width == preset.width, current.pixelWidth == preset.pixelWidth {
            if attempt > 0 { log("virtual display: mode settled after \(attempt) retries") }
            return
        }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        if let modes = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode],
           let mode = modes.first(where: { $0.width == preset.width && $0.pixelWidth == preset.pixelWidth }) {
            var config: CGDisplayConfigRef?
            CGBeginDisplayConfiguration(&config)
            CGConfigureDisplayWithDisplayMode(config, displayID, mode, nil)
            CGCompleteDisplayConfiguration(config, .forSession)
        }
        guard attempt < 20 else {
            log("virtual display: could not select \(preset.label)")
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.selectMode(preset, attempt: attempt + 1)
        }
    }

    /// Place the stage diagonally off the bottom-right corner of the whole desktop, touching
    /// the other displays at most at a corner. That keeps the mouse (and dragged windows) off
    /// it, and never overlaps a real display, which would make macOS rearrange them.
    private func tuckIntoCorner() {
        let screens = Self.physicalDisplays().map { CGDisplayBounds($0) }
        guard !screens.isEmpty else { return }
        // The display furthest down and right; its corner, unless another display covers it.
        let corner = screens.max { ($0.maxX + $0.maxY) < ($1.maxX + $1.maxY) }!
        var origin = CGPoint(x: corner.maxX, y: corner.maxY)
        if screens.contains(where: { $0.contains(origin) && $0 != corner }) {
            let union = screens.reduce(CGRect.null) { $0.union($1) }
            origin = CGPoint(x: union.maxX, y: union.maxY)
        }
        var config: CGDisplayConfigRef?
        CGBeginDisplayConfiguration(&config)
        CGConfigureDisplayOrigin(config, displayID, Int32(origin.x), Int32(origin.y))
        CGCompleteDisplayConfiguration(config, .forSession)
        log("virtual display placed at \(Int(origin.x)), \(Int(origin.y))")
    }

    /// Online displays other than Upstager's own.
    static func physicalDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.prefix(Int(count)).filter { !isStage($0) }
    }

    static func isStage(_ id: CGDirectDisplayID) -> Bool {
        CGDisplayVendorNumber(id) == 0x5550 && CGDisplayModelNumber(id) == 0x5354
    }

    /// The AppKit screen for this display, once macOS has noticed it.
    var screen: NSScreen? {
        NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
    }
}

/// Logs to stderr and to ~/Library/Logs/upstager.log, however the app was launched.
func log(_ message: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) upstager: \(message)\n"
    let data = Data(line.utf8)
    FileHandle.standardError.write(data)
    LogFile.write(data)
}

private enum LogFile {
    static let handle: FileHandle? = {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/upstager.log")
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let h = try? FileHandle(forWritingTo: url)
        _ = try? h?.seekToEnd()
        return h
    }()
    static let lock = NSLock()
    static func write(_ data: Data) {
        lock.lock(); defer { lock.unlock() }
        handle?.write(data)
    }
}
