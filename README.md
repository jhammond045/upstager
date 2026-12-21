<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/icon.png">
    <img src="docs/images/logo.png" alt="Upstager" height="120">
  </picture>
</p>

<p align="center">
  <strong>Share one stage. Switch windows without interrupting the call.</strong>
</p>

<p align="center">
  <a href="https://github.com/jhammond045/upstager/releases/latest"><img alt="Download the latest release" src="https://img.shields.io/github/v/release/jhammond045/upstager?label=download&amp;sort=semver"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/github/license/jhammond045/upstager"></a>
</p>

You're presenting slides and the link to your demo is in a private message. Share your whole screen and everyone can see your app switcher, Dock, notifications and private windows. Share just the slides and you may have to stop sharing and start again to show the demo.

**Upstager** is a macOS menu-bar app that adds a virtual display called **Upstager Stage**. Share it once per call. As you switch windows, only the ones you allow go live. While you check that message, the audience still sees your last slide. Switch to an allowed demo window and it takes its place.

By default, Upstager also covers the stage during secure password entry and when you lock your Mac. Display sleep turns the stage off.

[**Download Upstager for Mac**](https://github.com/jhammond045/upstager/releases/latest) · [Install instructions](#install) · [Privacy and safety](#privacy-and-safety) · [Send feedback](https://jhammond045.github.io/upstager/#feedback) · [Report an issue](https://github.com/jhammond045/upstager/issues/new)

## What you can do during a call

- **See what you're sharing.** A floating preview shows the stage, and an outline marks the live window on your desktop.
- **Keep a demo running.** Pin a window so it keeps updating while you read your notes.
- **Skip the quick detours.** A half-second delay gives you time to pass over another allowed window. Adjust the delay and crossfade in Settings. Reduce Motion turns fades off.
- **Take a break.** Hide the stage with one shortcut. Customize the “Back in a moment” card with a return time or your own image.
- **Frame your presentation.** Add a margin, rounded corners and a shadow over a color, gradient or image.

<p align="center">
  <img src="docs/images/look-example.png" width="600" alt="Sample stage with a window framed by a blue gradient and a soft shadow">
</p>

[![Illustrated demo of an allowed slide staying visible while the presenter checks a private message](docs/demo/upstager.gif)](https://jhammond045.github.io/upstager/)

[Watch with playback controls](https://jhammond045.github.io/upstager/)

## How it works

1. **Choose your windows.** Choose **Turn Stage On** in the Upstager menu. Focus your slides and press <kbd>⌃⌥⌘W</kbd> (Control–Option–Command–W). Do the same for your demo window. Both stay where they are on your Mac.
2. **Share the stage.** In Zoom, Google Meet, Microsoft Teams or another call app, open the screen sharing picker and select the **Upstager Stage** display.
3. **Switch as usual.** Focus either window to put it on stage. Switch to an unapproved window and the stage freezes until you return to an allowed one.

## Screenshots

The first-run walkthrough takes you from granting permission to rehearsing with a real window. You can try the switch before anyone joins the call.

<table>
<tr>
<td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-welcome-dark.png"><img src="docs/images/walkthrough-welcome-light.png" alt="Welcome page showing how a chosen window appears on stage"></picture></td>
<td width="50%"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-permission-dark.png"><img src="docs/images/walkthrough-permission-light.png" alt="Screen Recording permission request and System Settings controls"></picture></td>
</tr>
<tr>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-rehearsal-dark.png"><img src="docs/images/walkthrough-rehearsal-light.png" alt="Rehearsal with the shortcut to allow a window and a miniature stage"></picture></td>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-share-dark.png"><img src="docs/images/walkthrough-share-light.png" alt="Sharing instructions showing which display to select in the call"></picture></td>
</tr>
</table>

## Install

With [Homebrew](https://brew.sh), which also installs the `upstager` command:

```sh
brew install --cask jhammond045/tap/upstager
```

Or install it by hand:

1. Download `Upstager-<version>.dmg` or `Upstager-<version>.zip` from [GitHub Releases](https://github.com/jhammond045/upstager/releases/latest). Both contain the same universal app for Apple silicon and Intel.
2. Open the disk image or unzip the archive. Drag `Upstager.app` to `/Applications`.
3. Open Upstager from Applications. macOS will block the first launch because releases are signed ad hoc, without an Apple Developer ID or Apple notarization.

Only continue if you trust the download. [Apple explains the warning and how to open the app](https://support.apple.com/en-us/102445).

- **macOS 15 and later** — Go to **System Settings → Privacy & Security**. Find the Upstager message, click **Open Anyway**, then **Open**.
- **macOS 14** — You can also Control-click Upstager in Applications, choose **Open**, then click **Open** again.

<details>
<summary>Terminal alternative for a trusted download</summary>

This removes the quarantine flag from the installed app. Open Upstager again afterward.

```sh
xattr -dr com.apple.quarantine /Applications/Upstager.app
```

</details>

For an agent setup, `npx -y upstager install-app` installs the app in your user Applications folder. The MCP server can also install it on first use.

## First run

1. Choose **Allow Screen Recording…** in the walkthrough. Enable Upstager in [Screen & System Audio Recording](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac), then quit and reopen the app when prompted.
2. Choose **Turn Stage On** and rehearse with a window you're comfortable sharing. Click it and press <kbd>⌃⌥⌘W</kbd>, or choose **Allow This Window for This Session** in the menu bar. Check the miniature stage, then switch to another window to see the frame hold.
3. Select **Upstager Stage** in your call app and check its sharing preview. You can revisit the instructions from **How to Share…** in the Upstager menu.

**After an update**, macOS may request Screen Recording permission again because the app lacks a stable Developer ID signature. If an allowed window stays blank, turn Upstager off and back on in **System Settings → Privacy & Security → Screen & System Audio Recording**, then reopen Upstager.

## Everyday use

Upstager starts with the stage off. Choose **Turn Stage On** before sharing and **Turn Stage Off** when you finish. Upstager cannot tell when your call ends. Hiding the stage keeps the display connected.

Upstager lives in the menu bar and has no Dock icon. The symbol beside the spotlights tells you what's happening.

| Menu bar | What viewers see |
| --- | --- |
| ● Red | A live window, or a transition to the next one |
| ◆ Blue | A pinned window that keeps updating as you work elsewhere |
| ■ Orange | A frozen copy of the last allowed frame |
| ◐ Purple | The Hidden card, “Back in a moment” by default |
| ▲ Yellow | The Hidden card after a capture error. Choose **Retry Capture** in the menu. |
| No mark | The “Starting soon” card when ready, or no output if the stage is off |

### Keyboard shortcuts

These defaults work across apps. Each starts with Control, Option and Command.

| Shortcut | Action |
| --- | --- |
| <kbd>⌃⌥⌘W</kbd> | Allow or block the focused window until you quit Upstager |
| <kbd>⌃⌥⌘A</kbd> | Always allow the focused app, or remove it from Allowed Apps |
| <kbd>⌃⌥⌘P</kbd> | Pin the live window or return to following focus |
| <kbd>⌃⌥⌘H</kbd> | Hide immediately. Pressing it again keeps the stage hidden. |
| <kbd>⌃⌥⌘C</kbd> | Toggle between hiding and revealing the stage |
| <kbd>⌃⌥⌘V</kbd> | Show or hide your preview |

Change these in **Settings → Shortcuts**. You can also assign keys to open Settings or turn the stage on and off. For a break during a call, use **Hide Stage** so your call stays connected to the display.

### Settings

Choose **Settings…** in the menu. It has seven tabs:

- **General:** stage on or off, open at login, switch delay, crossfade, preview and outline.
- **Stage Size:** built-in sizes, plus named custom sizes.
- **Presentation:** margin, corner radius, shadow and background (black, a color, a gradient or an image).
- **Sharing Rules:** what can go on stage, allowed and blocked apps, and this session's window exceptions.
- **Cards:** the title, subtitle and background of the “Starting soon” and “Back in a moment” cards.
- **Shortcuts:** click a shortcut and press new keys.
- **Automation:** control by scripts and agents, the command-line tool and the MCP setup.

<details>
<summary>Explore presentation, card, shortcut and automation settings</summary>

<table>
<tr>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-presentation-dark.png"><img alt="Settings for Presentation" src="docs/images/settings-presentation-light.png"></picture></td>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-cards-dark.png"><img alt="Settings for Cards" src="docs/images/settings-cards-light.png"></picture></td>
</tr>
<tr>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-shortcuts-dark.png"><img alt="Settings for Shortcuts" src="docs/images/settings-shortcuts-light.png"></picture></td>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-automation-dark.png"><img alt="Settings for Automation" src="docs/images/settings-automation-light.png"></picture></td>
</tr>
</table>

</details>

## Privacy and safety

> [!IMPORTANT]
> **Share only Upstager Stage.** Sharing your physical display exposes everything on it. The preview, outline and brief on-screen messages (toasts) ask macOS to exclude them from capture. macOS doesn't guarantee that other apps will honor the request.

**Upstager captures exactly one window by default.** The Dock, app switcher, system notification banners and other windows stay out of that capture. Anything drawn *inside* the allowed window can appear, including in-app messages and any tab you open there. For browser demos, put the tabs you plan to show in a separate window.

**Freezing leaves the last frame visible.** If you want that picture gone, press <kbd>⌃⌥⌘H</kbd> before switching away. When you hide manually, your preview stays slightly transparent so you can check what's underneath. Viewers see an opaque card. Blocking the window on stage covers it and discards its stored frames, even if it's pinned.

**Automatic hiding depends on macOS signals.** The password safeguard uses Secure Input. A field that doesn't activate Secure Input won't trigger it. A manual reveal leaves automatic protection in place during secure input and screen lock.

### Sharing rules

Review **Settings → Sharing Rules** before widening access.

- Window rules last until Upstager quits and take priority over saved app rules. Among app rules, blocking wins. The default blocks include Messages, Slack, Mail, 1Password, System Settings and several call apps.
- **Always Allow** makes an app's other windows eligible too. Upstager asks for confirmation before you allow a recognized browser or a blocked app. In **All Apps Mode**, any unblocked window can go live when focused.
- **Include Menus and Dialogs** captures the app within the shared window's rectangle. That can include sheets, popovers and new windows from the same app that overlap it.

**Feedback is optional.** Choose **Send Feedback…** in the menu bar to send your subject and message privately through Formspree. Upstager attaches no logs or screenshots. To post publicly instead, choose **Public GitHub issue** and review the draft on GitHub before submitting.

Upstager draws the stage locally. Your call app sends it to the meeting. The [local diagnostic log](docs/DEVELOPMENT.md#logs) can include window titles. Automation tools can change sharing rules, list windows and save stage snapshots, so give access only to tools you trust.

## Stage sizes

Choose **Settings → Stage Size** to switch sizes without replacing the virtual display. The default is **1080p HD**. The dimensions below are in points. At 2×, each dimension uses twice as many pixels.

| Preset | Size in points | Scale | URL preset ID |
| --- | ---: | ---: | --- |
| 720p | 1280 × 720 | 1× | `720p` |
| 1080p HD | 1920 × 1080 | 1× | `1080p` |
| 1440p QHD | 2560 × 1440 | 2× | `1440p` |
| 4K UHD | 3840 × 2160 | 1× | `4k` |
| 16:10 | 1920 × 1200 | 2× | `16x10` |
| 4:3 | 1600 × 1200 | 2× | `4x3` |
| Ultrawide 21:9 | 2560 × 1080 | 2× | `ultrawide` |

You can save named custom sizes from 640 × 360 points up to 7680 × 4320 pixels. Settings shows the resulting pixel size as you type.

## URL automation

Use `upstager://` links in Shortcuts, Raycast or Stream Deck. For example, assign `upstager://hide` to a break button. You can press it twice without accidentally revealing the stage.

| URL | Action |
| --- | --- |
| `upstager://hide` | Cover the stage |
| `upstager://reveal` | Remove the manual cover |
| `upstager://toggle-hidden` | Toggle the manual cover |
| `upstager://pin` | Toggle pinning the live window |
| `upstager://follow` | Resume following focus |
| `upstager://preview` | Toggle the floating preview |
| `upstager://preset/1080p` | Select a size by ID or name |
| `upstager://delay/0.5` | Wait half a second before switching windows |
| `upstager://fade/0.2` | Set a 0.2-second crossfade. Use `0` to disable fades. |

From Terminal, use `open -g "upstager://hide"` to keep your current app in focus. Only open links you trust. **Settings → Automation** controls access to the local socket used by the command-line tool and MCP server. The app handles URL commands separately, even when the socket is off.

### Command line and AI agents

Scripts and agents can do anything you can do in the menu or Settings: put a particular window on stage, hide and reveal, change sharing rules, cards, looks, shortcuts and stage sizes, and save a snapshot of exactly what viewers see.

```sh
upstager status                # what's live, and why
upstager windows               # windows that could go on stage
upstager show 1234 --allow     # put window 1234 on stage
upstager hide                  # cover the stage
upstager set look.margin 6     # frame the window with a 6% margin
upstager snapshot stage.png    # save what viewers see
```

Install the `upstager` command with Homebrew or from **Settings → Automation**, or run it as `npx -y upstager`.

For AI agents, Upstager is also an MCP server:

- **Claude Code:** `claude mcp add upstager -- npx -y upstager mcp`, or install the plugin with `/plugin marketplace add jhammond045/upstager`, then `/plugin install upstager@upstager`.
- **Other MCP clients:** run `npx -y upstager mcp` over stdio. It's listed in the MCP Registry as `io.github.jhammond045/upstager`.

The [automation guide](docs/AUTOMATION.md) lists every command and setting. Agents can start from [llms.txt](llms.txt).

## Requirements

- macOS 14 Sonoma or later on Apple silicon or Intel
- Screen Recording permission for Upstager
- A call app that can share a display, or a window for the fallback mode

Upstager uses the private macOS API `CGVirtualDisplay`, the same approach as DeskPad and BetterDisplay. That's why it isn't on the Mac App Store. If macOS can't create a virtual display, Upstager opens a window named **Upstager Stage**. Choose that window in your call's sharing picker.

## FAQ

### Do I need a second monitor?

No. Upstager creates the extra display in software. You can keep your slides, notes and call on the same laptop screen.

### Can viewers see my cursor?

Yes, while it's over the window on stage.

### Can I show two windows side by side?

The stage shows one window at a time. Allow both windows and switch between them, or pin one while you work in the other.

### Why is my demo frozen while I read my notes?

When you focus a window you haven't allowed, Upstager holds the last frame. To keep a video or animation playing for viewers, return to the demo and press <kbd>⌃⌥⌘P</kbd> before switching away.

### Why can't I find Upstager Stage?

Check the menu for **Turn Stage On** or a notice about the fallback window. If Upstager switches from the window back to a virtual display, select the display in your call app.

## Known limitations

- Minimizing a window or moving it to another Space can freeze the stage until the window is visible again.
- With **Include Menus and Dialogs** on, anything extending beyond the window's edges is cropped.
- Connecting or disconnecting a monitor, sleeping the Mac or its displays, or detecting another app’s ordinary window on the stage turns the stage off. Choose **Turn Stage On** and select the display again in your call.

## Build from source

On macOS 14 or later, install Apple's Command Line Tools and run the following in Terminal.

```sh
git clone https://github.com/jhammond045/upstager.git
cd upstager
scripts/run.sh
```

The [developer guide](docs/DEVELOPMENT.md) covers local signing, builds, design snapshots, display handling and releases.

## License

[MIT](LICENSE) © Jacob Hammond
