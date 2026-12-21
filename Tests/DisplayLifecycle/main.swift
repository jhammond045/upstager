import AppKit

// Run in a logged-in macOS session. This deliberately creates a real stage.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    if CommandLine.arguments.contains("-helper") {
        guard let screen = NSScreen.screens.first(where: {
            guard let id = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return StageDisplay.isStage(id)
        }) else { exit(2) }
        let rect = NSRect(x: screen.frame.midX, y: screen.frame.midY, width: 180, height: 100)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.orderFrontRegardless()
        withExtendedLifetime(window) { RunLoop.main.run(until: Date().addingTimeInterval(5)) }
        exit(0)
    }
    let delegate = AppDelegate()
    app.finishLaunching()
    delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    var failures = 0
    func check(_ ok: Bool, _ label: String) {
        print(ok ? "PASS" : "FAIL", label)
        if !ok { failures += 1 }
    }
    check(!delegate.stageOn && delegate.stageDisplay == nil, "idle launch")
    delegate.startStage()
    check(delegate.stageDisplay != nil, "explicit start")
    if CommandLine.arguments.contains("-window-test") {
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        check(delegate.stageOn && delegate.stageWindow != nil, "stage survives its own screen notifications")
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        helper.arguments = ["-helper"]
        try! helper.run()
        let deadline = Date().addingTimeInterval(4)
        while delegate.stageOn && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        check(!delegate.stageOn && delegate.stageDisplay == nil &&
              delegate.stageNotice?.contains("Another app") == true, "unrelated small window releases stage")
        let recoveryDeadline = Date().addingTimeInterval(3)
        func returnedToDesktop() -> Bool {
            let displays = StageDisplay.physicalDisplays()
            return Windows.all().contains { window in
                guard window.pid == helper.processIdentifier, let id = Windows.display(for: window.frame) else { return false }
                return displays.contains(id)
            }
        }
        while !returnedToDesktop() && Date() < recoveryDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        check(returnedToDesktop(), "macOS returns the unrelated window to a physical display")
        if helper.isRunning { helper.terminate() }
        helper.waitUntilExit()
        exit(failures == 0 ? 0 : 1)
    }
    // Simulate the last known configuration including two unplugged monitors.
    delegate.physicalDisplays.formUnion([0xfffffff0, 0xfffffff1])
    delegate.screensChanged()
    RunLoop.main.run(until: Date().addingTimeInterval(3.2))
    check(!delegate.stageOn && delegate.stageDisplay == nil, "stays off after undocking")
    delegate.startStage()
    let center = NSWorkspace.shared.notificationCenter
    center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
    center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
    check(!delegate.stageOn && delegate.stageDisplay == nil, "stays off after wake")
    delegate.stopStage()
    exit(failures == 0 ? 0 : 1)
}
