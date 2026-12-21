import AppKit
import CoreGraphics

/// A window on a real display, as seen by the window server.
struct WindowInfo: Equatable {
    let id: CGWindowID
    let pid: pid_t
    let bundleID: String?
    let appName: String
    let title: String
    /// Global coordinates in points, origin at the top left of the primary display
    /// (the window server's convention, not AppKit's).
    let frame: CGRect

    var label: String {
        title.isEmpty ? appName : "\(appName) — \(title)"
    }
}

enum Frontmost {
    /// Upstager itself is frontmost (its menu or preview): ignore and keep the current stage.
    case ownApp
    /// The frontmost app has no usable window (the bare desktop, a menu-bar-only app).
    case none
    case window(WindowInfo)
}

enum Windows {
    private static let ownPID = ProcessInfo.processInfo.processIdentifier

    static func onScreen() -> [[String: Any]] {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
    }

    // Check even unfocused windows behind the stage, without looking up their titles
    // or app identities. A small window can be stranded just as easily as a large one.
    static func hasOtherWindow(in bounds: CGRect, windows: [[String: Any]]) -> Bool {
        guard !bounds.isEmpty else { return false }
        return windows.contains { entry in
            guard let pid = entry[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                  (entry[kCGWindowLayer as String] as? Int) == 0,
                  ((entry[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
                  let dict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: dict), !frame.isEmpty else { return false }
            return bounds.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
    }

    /// The focused window: the topmost ordinary window of the frontmost app.
    static func frontmost(in list: [[String: Any]] = onScreen()) -> Frontmost {
        guard let app = NSWorkspace.shared.frontmostApplication else { return .none }
        if app.processIdentifier == ownPID { return .ownApp }
        for entry in list {
            guard let info = parse(entry), info.pid == app.processIdentifier else { continue }
            return .window(info)
        }
        return .none
    }

    /// Every ordinary on-screen window of other apps, front to back.
    static func all() -> [WindowInfo] {
        return onScreen().compactMap(parse).filter { $0.pid != ownPID }
    }

    /// Fresh information for one window, or nil once it has closed or left the screen.
    static func lookup(_ id: CGWindowID) -> WindowInfo? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]] ?? []
        guard let entry = list.first,
              (entry[kCGWindowIsOnscreen as String] as? Bool) ?? false else { return nil }
        return parse(entry)
    }

    private static func parse(_ entry: [String: Any]) -> WindowInfo? {
        guard let id = entry[kCGWindowNumber as String] as? CGWindowID,
              let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
              (entry[kCGWindowLayer as String] as? Int) == 0,
              ((entry[kCGWindowAlpha as String] as? Double) ?? 1) > 0.01,
              let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: boundsDict),
              frame.width >= 40, frame.height >= 40
        else { return nil }
        let app = NSRunningApplication(processIdentifier: pid)
        return WindowInfo(
            id: id,
            pid: pid,
            bundleID: app?.bundleIdentifier,
            appName: (entry[kCGWindowOwnerName as String] as? String) ?? app?.localizedName ?? "?",
            title: (entry[kCGWindowName as String] as? String) ?? "",
            frame: frame
        )
    }

    /// The display holding most of the window (by its centre point).
    static func display(for frame: CGRect) -> CGDirectDisplayID? {
        var id: CGDirectDisplayID = 0
        var count: UInt32 = 0
        let centre = CGPoint(x: frame.midX, y: frame.midY)
        guard CGGetDisplaysWithPoint(centre, 1, &id, &count) == .success, count > 0 else {
            var fallback: CGDirectDisplayID = 0
            guard CGGetDisplaysWithRect(frame, 1, &fallback, &count) == .success, count > 0 else { return nil }
            return fallback
        }
        return id
    }

    /// Window-server rect (top-left origin) to AppKit screen rect (bottom-left origin).
    static func appKitRect(_ r: CGRect) -> NSRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? CGDisplayBounds(CGMainDisplayID()).height
        return NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }
}
