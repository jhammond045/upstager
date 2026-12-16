import AppKit

signal(SIGPIPE, SIG_IGN)

// `Upstager <command>` is the command-line tool; with no command (or the flags macOS adds
// when launching apps) it's the app.
let arguments = CommandLine.arguments
if arguments.count > 1, !arguments[1].hasPrefix("-") || arguments[1].hasPrefix("--") || arguments[1] == "-h" {
    exit(CLI.main(arguments))
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
