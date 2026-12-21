# Developing Upstager

Upstager is a Swift package for macOS 14 Sonoma and later. The [README](../README.md) covers installation and everyday use. This guide covers the local build, capture and display behavior, design snapshots and release process.

## Build and run

Apple's Command Line Tools with Swift 5.10 or later are enough. You don't need the full Xcode app. Run `xcode-select --install` if the tools are missing.

From the repository root, run the following commands.

```sh
scripts/make-signing-identity.sh  # Optional, once per development Mac
scripts/run.sh
```

- [`scripts/make-signing-identity.sh`](../scripts/make-signing-identity.sh) creates a self-signed identity named `Upstager Local Signing` in a separate keychain. A stable signature helps macOS recognize the app across rebuilds and retain Screen Recording permission. Without it the build uses ad hoc signing, so macOS may ask again.
- [`scripts/build.sh`](../scripts/build.sh) compiles a release build, assembles the app bundle, signs it and installs it at `~/Applications/Upstager.app` by default. Use it on its own to build without launching.
- [`scripts/run.sh`](../scripts/run.sh) calls the build script, stops a running copy of Upstager and launches the new one. Restarting removes the stage from any call that's sharing it.

On first launch, grant Screen Recording permission in the walkthrough, then quit and reopen Upstager. See [first run](../README.md#first-run) for permission troubleshooting.

### Build options

| Environment variable | Effect |
| --- | --- |
| `UPSTAGER_APP` | Set the destination path, including the `.app` bundle name. |
| `UPSTAGER_SCRATCH` | Change the base build directory from `~/.cache/upstager/build`. |
| `UPSTAGER_UNIVERSAL=1` | Build `arm64` and `x86_64` separately, then combine them with `lipo`. |
| `UPSTAGER_VERSION` | Set the app version. The build number drops any suffix beginning with a hyphen. |
| `UPSTAGER_SIGN_ID` | Select a signing identity in the local Upstager keychain. |
| `UPSTAGER_ADHOC=1` | Force ad hoc signing even when a local identity exists. |

### Logs

The app writes to standard error and appends to `~/Library/Logs/upstager.log`. Watch the log while switching between windows to compare capture requests with confirmed frames.

```sh
tail -f ~/Library/Logs/upstager.log
```

Log entries can contain app names, window titles and URL paths. Review and redact them before posting an issue.

## How it works

The app watches focus, checks the sharing rules, then asks ScreenCaptureKit for the chosen window. The renderer draws the result onto a virtual display and into the presenter's preview. The call app handles transmission.

The Swift files below live in [`Sources/Upstager`](../Sources/Upstager).

| File | Responsibility |
| --- | --- |
| [`main.swift`](../Sources/Upstager/main.swift) | Starts the menu-bar app or dispatches a command to the CLI. |
| [`AppDelegate.swift`](../Sources/Upstager/AppDelegate.swift) | Coordinates focus, capture requests, confirmed frames, hiding, menu actions and display changes. |
| [`Windows.swift`](../Sources/Upstager/Windows.swift) | Finds the topmost ordinary window of the frontmost app and tracks its bounds. |
| [`Policy.swift`](../Sources/Upstager/Policy.swift) | Resolves session window exceptions, saved app rules and sharing mode. |
| [`StageCapture.swift`](../Sources/Upstager/StageCapture.swift) | Configures the ScreenCaptureKit stream and tags frames with a window ID. |
| [`StageView.swift`](../Sources/Upstager/StageView.swift) | Renders the stage, crossfades, frozen frames, preview and live outline. |
| [`StageDisplay.swift`](../Sources/Upstager/StageDisplay.swift) | Creates and positions the stage, selects its display mode and restores physical displays. |
| [`Sources/CGVirtualDisplayBridge`](../Sources/CGVirtualDisplayBridge) | Looks up the private CoreGraphics virtual display API at runtime through Objective-C. |
| [`StageSettings.swift`](../Sources/Upstager/StageSettings.swift) | Defines size presets and persists timing, shortcuts, appearance and setup preferences. |
| [`StageArt.swift`](../Sources/Upstager/StageArt.swift), [`Cards.swift`](../Sources/Upstager/Cards.swift), [`Look.swift`](../Sources/Upstager/Look.swift) | Draw the stage artwork, define the Starting and Hidden cards, and style the live window. |
| [`SetupWindow.swift`](../Sources/Upstager/SetupWindow.swift), [`SettingsWindow.swift`](../Sources/Upstager/SettingsWindow.swift) | Implement the four-page walkthrough, seven Settings tabs and design snapshot modes. |
| [`Shortcuts.swift`](../Sources/Upstager/Shortcuts.swift), [`HotKeys.swift`](../Sources/Upstager/HotKeys.swift) | Parse shortcut specifications, record key combinations and register global Carbon hotkeys. |
| [`ControlSpec.swift`](../Sources/Upstager/ControlSpec.swift), [`Control.swift`](../Sources/Upstager/Control.swift) | Define commands, parameters and settings, then dispatch commands through `perform`. |
| [`ControlServer.swift`](../Sources/Upstager/ControlServer.swift), [`CLI.swift`](../Sources/Upstager/CLI.swift) | Serve newline-delimited JSON over a user-only Unix socket and expose the CLI and MCP server. |

### Capture and privacy

- **Follow focus.** Upstager checks focus every 0.1 seconds. An allowed window must keep focus for the switch delay (0.5 seconds by default). For an unapproved window, the hold delay is 0.15 seconds. Pinning suspends focus following.
- **Confirm the frame.** The requested window (`target`) and the last confirmed window (`shownWindow`) can differ. Upstager drops frames that don't match the current request and marks a new window live only after a matching frame arrives.
- **Choose the capture boundary.** The default filter captures one desktop-independent window. With **Include Menus and Dialogs**, the filter selects the owning app on the source display, excludes other identified windows and crops to the window's display region. New overlapping windows from that app can appear.
- **Freeze or hide.** A freeze copies the last frame because ScreenCaptureKit reuses buffers. Hiding draws an opaque card immediately. Capture can continue behind the card. Revealing removes the manual cover while preserving any automatic cover.
- **Revoke access.** When a rule disallows the requested or confirmed window, Upstager resets the presentation, discards stored frames and covers the stage until another allowed frame arrives. This also applies to pinned windows.

The Automation switch starts or stops the local socket. macOS delivers `upstager://` links separately to the app delegate, which calls `handleURL` directly. When changing commands, keep [the automation guide](AUTOMATION.md) and [the agent skill](../plugin/skills/upstager/SKILL.md) in sync with `ControlSpec.swift`.

## Private feedback

Set the recipient and verify the inbox in Formspree. Put only the eight-character public form ID from the integration URL in [feedback-id.txt](feedback-id.txt). Leave it empty to disable private delivery. Keep the recipient address, dashboard credentials and API keys out of the repository.

GitHub Pages reads this file from the site. The app build copies the same file into the signed bundle. Changing the ID requires rebuilding the app, while changing the recipient on Formspree takes effect without a new build. Keep the form accessible to native clients as well as browsers.

Both clients send the subject and message only on explicit submission. Failed requests retain the draft. Opening a public GitHub issue is a separate choice.

## Your other displays

macOS saves display arrangements for each combination of connected monitors. Adding a virtual display changes that combination, so macOS can apply a different saved arrangement.

1. **Before creating the stage**, Upstager records each physical display's origin and mode. It checks again after 0.5 and 1.5 seconds and restores changes for the current session.
2. **While the stage is active**, Upstager places it diagonally beyond the bottom-right corner of the desktop. The displays touch at most at a corner, keeping the pointer and dragged windows on the physical screens. Resizing the stage changes the mode of the existing display.
3. **When a monitor connects or disconnects**, Upstager ends the stage and cancels display retries. Sleep does the same. Launch and wake leave the stage off until explicitly requested. The focus timer also checks whether another app’s on-screen, normal-layer window is centered on the stage. If so, Upstager removes the display so macOS can relocate the window.

Run `scripts/test-display.sh` in a logged-in Mac session with Upstager closed. It creates real virtual displays, simulates monitor removal and sleep notifications, and puts a small test window on the stage from a second process.

If macOS can't create the virtual display, Upstager opens a shareable **Upstager Stage** window. It retries display creation every three seconds at first, then every 30 seconds, and also on wake and unlock. If the display returns, Upstager replaces the fallback window.

## Design snapshots

Build the app and quit any running copy first so the snapshot process can use the control socket. Create the output directory before launching the executable. For the default install path, run both passes as follows.

```sh
app="$HOME/Applications/Upstager.app/Contents/MacOS/Upstager"
out="$(mktemp -d)"
UPSTAGER_SNAPSHOT_DIR="$out" "$app"
UPSTAGER_SETTINGS_SNAPSHOT_DIR="$out" "$app"
open "$out"
```

Each run renders light and dark PNGs and exits. The walkthrough writes `page1-light.png` through `page4-dark.png` in welcome, permission, rehearsal and share order. Settings writes `settings-<tab>-<appearance>.png`. The views render directly, so the Mac can be locked.

Review the images for private content before copying them to [`docs/images`](images). Rename walkthrough files to match the existing `walkthrough-<page>-<appearance>.png` names. The [branding guide](../Resources/Branding/README.md) covers the logo, icon and menu-bar graphics.

## Releases

### Package locally

Run [`scripts/package.sh`](../scripts/package.sh) with a version to reproduce the release artifacts without publishing. The script **replaces the output directory** (`dist/` by default), so use a dedicated directory if setting `UPSTAGER_DIST`.

```sh
scripts/package.sh 0.2.0
(cd dist && shasum -a 256 -c SHA256SUMS.txt)
```

The script builds a universal app, stamps the version, signs it ad hoc, reports the architectures and verifies the signature and Info.plist. It packages the same app as a ZIP and a disk image. Releases have no Apple Developer ID signature or notarization.

### Publish on GitHub

Pushing a tag like `v0.2.0` triggers [`.github/workflows/release.yml`](../.github/workflows/release.yml). Use a new version for each release. GitHub Actions runs the packaging script on macOS and attaches three files to the [GitHub release](https://github.com/jhammond045/upstager/releases).

- `Upstager-<version>.zip`
- `Upstager-<version>.dmg`
- `SHA256SUMS.txt`

A version with a hyphen, such as `v0.2.0-beta.1`, creates a prerelease. For a manual run, choose **Actions → Release → Run workflow** and supply the version and optional macOS runner. For an existing release the workflow replaces assets with matching names.

The separate [CI workflow](../.github/workflows/ci.yml) builds and packages pushes to `main` and pull requests, retaining the artifact for seven days.

### Other distribution channels

| Channel | Release process |
| --- | --- |
| Homebrew | For stable releases, the workflow updates `jhammond045/homebrew-tap` if `HOMEBREW_TAP_TOKEN` is available. The manual equivalent is `scripts/update-tap.sh <version>`. |
| npm | With `NPM_TOKEN`, the workflow publishes the [npm wrapper](../npm) under `latest` for stable releases or `next` for prereleases. |
| MCP Registry | [`server.json`](../server.json) points to the npm package. Run `mcp-publisher publish` after npm publication. |
| Claude Code | The [marketplace manifest](../.claude-plugin/marketplace.json) points to the [plugin](../plugin) in this repository. |

Keep versions in `npm/package.json`, `server.json`, `plugin/.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` aligned with the release.
