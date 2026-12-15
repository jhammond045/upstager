# Developing Upstager

## Build and run

You need macOS 14 or later and the Swift toolchain. The Command Line Tools are enough; you don't need Xcode.

```sh
scripts/make-signing-identity.sh   # once per Mac: a stable local signature, so permission survives rebuilds
scripts/run.sh                      # build, install to ~/Applications/Upstager.app, (re)start
```

- `scripts/build.sh` builds and installs without launching. Build products go to `~/.cache/upstager/build`.
- The build script reads these environment variables:

  | Variable | Effect |
  |---|---|
  | `UPSTAGER_APP` | Where to put the app |
  | `UPSTAGER_UNIVERSAL=1` | Build for Apple silicon and Intel, as one binary |
  | `UPSTAGER_VERSION` | The version stamped into the app |
  | `UPSTAGER_ADHOC=1` | Sign ad hoc even if the local signing identity exists |
- Without the local signing identity the app is signed ad hoc. macOS then asks for Screen Recording permission again after every build.
- The log is at `~/Library/Logs/upstager.log`.
- Screen Recording permission is requested from the walkthrough. After granting it, quit and reopen Upstager.

### Design snapshots

```sh
UPSTAGER_SNAPSHOT_DIR=/tmp/snap ~/Applications/Upstager.app/Contents/MacOS/Upstager
```

This writes every walkthrough page, in light and dark, as PNGs, then quits. It works even when the screen is locked. The images in `docs/images` come from it.

## Releases

Push a version tag:

```sh
git tag v0.2.0
git push origin v0.2.0
```

[`.github/workflows/release.yml`](../.github/workflows/release.yml) then runs on a macOS runner. It:

1. Builds a universal app.
2. Stamps the version into it and signs it ad hoc.
3. Publishes a GitHub release with `Upstager-<version>.zip`, `Upstager-<version>.dmg` and `SHA256SUMS.txt`.

A version with a hyphen, such as `v0.2.0-beta.1`, is published as a pre-release. You can also start a release from the Actions tab with **Run workflow**.

`scripts/package.sh 0.2.0` does the same build and packaging locally, into `dist/`.

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) builds and packages every push to `main` and every pull request, and keeps the result as a workflow artifact for 7 days.

Releases aren't signed with an Apple Developer ID or notarized. Doing that needs an Apple Developer Program membership and a "Developer ID Application" certificate. The release workflow would then sign with the hardened runtime and run `xcrun notarytool submit --wait` and `xcrun stapler staple`.

## Your other displays

Upstager must never change the user's real displays. macOS keeps a separate saved arrangement for each combination of connected displays. Adding the stage creates a new combination, so macOS may apply an old or default arrangement.

To prevent that:

- **Before adding the stage**, Upstager records each real display's position and mode. It checks again 0.5 s and 1.5 s after adding the stage, and puts back anything macOS changed. These changes last for the session and aren't saved.
- **When a monitor is plugged in or out**, the stage steps aside for about 2.5 seconds, and the menu says "Stage Paused — Displays Changing…". That lets macOS restore its saved setup for the real displays before the stage comes back.
- **The stage sits diagonally off the bottom-right corner of the whole desktop.** It touches at most a corner, so the mouse and dragged windows don't wander onto it, and it never overlaps a real display.

## How it works

| File | Role |
|---|---|
| `Sources/CGVirtualDisplayBridge` | Creates the virtual display through CoreGraphics' private `CGVirtualDisplay` API, as DeskPad and BetterDisplay do. The API is looked up at run time, so if it's missing Upstager fails softly. |
| `StageDisplay.swift` | Owns the display, sets and enforces its mode, places it clear of real displays and restores their setup |
| `StageSettings.swift` | Stage size presets, switch delay, fade |
| `Windows.swift` | Finds the focused window: the topmost ordinary window of the frontmost app |
| `Policy.swift` | Allow and block rules, session window exceptions |
| `StageCapture.swift` | The ScreenCaptureKit stream: one window by default; with menus, the window's region of its display, with only its app included. Frames are tagged with their window so stale ones are dropped. |
| `StageView.swift` | Stage window, preview, renderer (crossfades, copies the frame on hold), on-air outline |
| `StageArt.swift` | The spotlight-and-footlight scene, drawn with layers, behind the viewer cards and the walkthrough header |
| `SetupWindow.swift` | The four-page walkthrough, its illustrations, and How to Share… |
| `AppDelegate.swift` | State machine (requested vs confirmed window, freeze, hide, revoke), focus following, menu, hotkeys, URL commands |

### State model, briefly

- **Requested and confirmed windows are separate.** Upstager asks capture for a window, and treats it as live only once one of that window's frames has arrived. Status, the outline and the preview describe the confirmed window.
- **Freezing keeps a copy.** When focus moves to something that isn't allowed, the stage keeps a copy of the last frame, because capture reuses its buffers.
- **Hiding is instant; revealing may fade.** Every protective curtain is opaque, even in the preview: secure input, screen lock, a blocked window and capture errors.
- **Blocking revokes.** Blocking whatever is on stage covers the stage and discards every stored picture of it.

## Ideas

These are possible directions, not commitments:

- Scenes: two windows side by side, saved presets.
- Zoom on the cursor and click highlights.
- Cropping to part of a window.
- A camera output.
- A Settings window and rebindable shortcuts.
