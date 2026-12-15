<p align="center">
  <img src="docs/images/logo.png" alt="Upstager" width="520">
</p>

<p align="center">
  <strong>Share one stage. Show only what you choose.</strong><br>
  A macOS menu-bar app that makes screen sharing on video calls calm, private and seamless.
</p>

<p align="center">
  <a href="https://github.com/jhammond045/upstager/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/jhammond045/upstager?label=download&sort=semver"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple">
  <img alt="Apple silicon and Intel" src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-blue">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/jhammond045/upstager"></a>
</p>

---

## Screen sharing is clunkier than it should be

You're presenting. You need to check a message, grab a link or switch to another window, and suddenly everyone on the call sees your app switcher, your Dock, a notification preview or a private tab. So you stop sharing, rearrange things and share again while people wait.

Sharing a single window avoids some of that, but every switch means stopping and re-picking in your call app. Sharing the whole screen shows everything.

## Upstager gives your call a stage

Upstager adds a virtual display called **Upstager Stage**. You share it once at the start of the call, in Zoom, Google Meet, Microsoft Teams or anything else that can share a display. Then you just work.

- **Only the windows you allow go on stage.** Focus an allowed window and it appears on the stage, after a short, configurable delay and with a soft crossfade.
- **Everything else stays private.** Switch to Slack, mail or the app switcher and the stage holds the last allowed picture. Viewers never see the switch.
- **Exactly one window, nothing around it.** By default Upstager captures a single window: no Dock, menu bar, notifications or app switcher, not even the same app's other windows.
- **Hides itself when it matters.** The stage covers itself automatically while you type a password in a secure field, while the screen is locked and while the display sleeps.
- **Never stop sharing again.** Hide the stage in an instant, show a "Back in a moment" card, then reveal it with a keystroke. The call keeps sharing the stage throughout.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-welcome-dark.png">
    <img src="docs/images/walkthrough-welcome-light.png" alt="The Upstager welcome screen: one chosen window shown alone on the stage" width="640">
  </picture>
</p>

## How it works

1. **Share Upstager Stage** in your video call, once. It appears in the sharing picker like any other display.
2. **Allow a window.** Click a window you're happy to show and press <kbd>⌃⌥⌘W</kbd>, or choose it from the menu bar.
3. **Work normally.** Your windows stay where they are. Upstager follows your focus and puts allowed windows on the stage; everything else stays off it.

A red outline shows which window is live, and a small floating preview shows exactly what viewers see. Neither is meant to be captured.

## A guided first run

The first time you open Upstager, a short walkthrough explains what it does, asks for screen recording permission, and lets you rehearse. You watch a real window appear on a miniature stage, switch away, and see the stage hold steady. Then it shows you exactly what to pick in your call's sharing picker.

| | |
|---|---|
| ![Welcome](docs/images/walkthrough-welcome-light.png) | ![Allow screen recording](docs/images/walkthrough-permission-light.png) |
| ![Put a window on stage](docs/images/walkthrough-rehearsal-light.png) | ![Share Upstager Stage](docs/images/walkthrough-share-light.png) |

You can reopen it any time from **How to Share…** in the menu.

## Features

**Presenting**
- Follows your focus: allowed windows go live, anything else freezes the last allowed frame.
- **Window switch delay** (default 0.5 s) so a quick glance at another window doesn't flash onto the stage.
- **Crossfades** between windows (Quick by default, or off). Fades are off while Reduce Motion is on.
- **Pin** the live window to keep it on stage while you work elsewhere.
- **Hide** instantly with a viewer-friendly card: "Starting soon" before you begin, "Back in a moment" while hidden.
- A **preview** panel and a **live outline** so you always know what's on stage.

**Privacy by default**
- Only windows and apps you allow can appear. Messaging and mail apps, password managers, System Settings and call apps are blocked by default.
- Allow a single window for this session, or always allow an app. Browsers and blocked apps ask before being allowed wholesale.
- Blocking something that's on stage covers the stage immediately and discards every picture of it, even when pinned.
- Automatic curtain during secure input, screen lock and display sleep.
- Confirmations that would widen what can appear on stage default to **Cancel**.

**Fits your setup**
- Stage sizes: 720p, 1080p (default), 1440p, 4K, 16:10, 4:3, ultrawide 21:9, or your own named custom sizes. Changing size keeps the same display, so the call keeps sharing it.
- Leaves your real monitors alone: plugging displays in and out keeps your saved resolution and arrangement.
- Global hotkeys, and `upstager://` URLs for Stream Deck, Raycast, Shortcuts and scripts.
- Universal app for Apple silicon and Intel. It lives in the menu bar, with no Dock icon.

## Install

1. Download **Upstager-&lt;version&gt;.dmg** (or the .zip) from the [latest release](https://github.com/jhammond045/upstager/releases/latest).
2. Drag **Upstager** to your Applications folder and open it.

**Opening it the first time.** Upstager isn't signed with an Apple Developer ID or notarized yet, so macOS blocks it on first open.

- **macOS 15 and later:** open **System Settings → Privacy & Security**, scroll down to the message about Upstager and click **Open Anyway**, then **Open**.
- **macOS 14:** Control-click Upstager in Applications, choose **Open**, then **Open** again.
- **Or, in Terminal:** `xattr -dr com.apple.quarantine /Applications/Upstager.app`

**Screen recording permission.** Upstager needs permission to show your chosen windows on the stage, and the walkthrough asks for it. Because releases aren't Developer ID signed, macOS may ask again after an update. If the stage stays empty, turn Upstager off and on in **System Settings → Privacy & Security → Screen & System Audio Recording**, then reopen it.

## Everyday use

Upstager lives in the menu bar. Its icon shows the stage state at a glance, with a different shape for each state, so you don't have to rely on colour:

| Menu bar | Meaning | Viewers see |
|---|---|---|
| ● red | Live | The allowed window |
| ◆ blue | Pinned | The pinned window, whatever you focus |
| ■ orange | Frozen | The last allowed frame, held still |
| ◐ purple | Hidden | "Back in a moment" |
| ▲ yellow | Capture problem | "Back in a moment" (retry from the menu) |
| no mark | Ready | "Starting soon" |

### Keyboard shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌃⌥⌘C</kbd> | Hide or reveal the stage (hiding is instant) |
| <kbd>⌃⌥⌘H</kbd> | Hide only. Pressing it again never reveals |
| <kbd>⌃⌥⌘P</kbd> | Pin the live window, or unpin |
| <kbd>⌃⌥⌘W</kbd> | Allow or block the focused window for this session |
| <kbd>⌃⌥⌘A</kbd> | Always allow the focused app, or remove it from Allowed Apps |
| <kbd>⌃⌥⌘V</kbd> | Show or hide the preview |

If another app already uses one of these shortcuts, the menu tells you, and every action is also in the menu.

### Automation

Every key action is also a URL, for Stream Deck, Raycast, Shortcuts or scripts. For example: `open -g "upstager://hide"`.

| URL | Does |
|---|---|
| `upstager://hide`, `upstager://reveal` | Hide or reveal the stage |
| `upstager://curtain`, `/on`, `/off` | Toggle, hide or reveal |
| `upstager://pin` | Toggle pin |
| `upstager://preview` | Toggle the preview |
| `upstager://stage` | Turn the stage display on or off |
| `upstager://preset/<name>` | Stage size: `720p`, `1080p`, `1440p`, `4k`, `16x10`, `4x3`, `ultrawide`, or a custom size's name |
| `upstager://delay/<seconds>` | Window switch delay |
| `upstager://fade/<seconds>` | Transition length |

## Privacy and safety, precisely

Upstager is built so that the stage only ever shows what you meant to show. Here is exactly what that means.

- **Share the stage, not your whole screen.** Only Upstager Stage is protected. If you share your whole display instead, everything on it is visible as usual.
- **One window by default.** The capture contains a single window and nothing over it. **Include Menus and Dialogs** (in Sharing Rules) widens it to the app's menus, popovers and sheets. It asks first, because other windows that app opens over the shared one can then appear too.
- **Presenter-only extras.** Upstager's preview, outline and on-screen messages ask macOS not to be captured, but macOS doesn't guarantee it. That's another reason to share only the stage.
- **Rules you can see.** A window you allow or block for this session overrides app rules. For apps, block beats allow. The looser **All Apps Mode** puts everything not blocked on stage. It asks first, and stays labelled in the menu and preview while it's on.
- **Local only.** Upstager doesn't connect to the network. Your windows are captured and drawn on your Mac and go nowhere else.

## Requirements and limitations

- macOS 14 Sonoma or later, on Apple silicon or Intel.
- The stage uses a private macOS API (CGVirtualDisplay), the same approach as DeskPad and BetterDisplay. That's why Upstager isn't on the Mac App Store. If a macOS update makes the API unavailable, Upstager falls back to a stage window you can share as a window.
- Minimised windows and windows on another Space can't be captured. The stage holds instead.
- With Include Menus and Dialogs on, menus and popovers that extend outside the window are cropped.
- Plugging a monitor in or out briefly pauses the stage while macOS restores your display setup. A call sharing the stage at that moment needs to share it again.
- Not yet available: a Settings window, custom shortcuts and customisable cards.

## FAQ

**Does it work with Zoom, Meet, Teams, Slack huddles, Webex…?**
Anything that can share a display can share Upstager Stage. If the stage display isn't available, share the window called Upstager Stage instead.

**Will my viewers see my cursor?**
The cursor is included in the capture while it's over the window on stage.

**Can I share two windows at once?**
Not yet. The stage shows one window at a time and follows your focus. Pin a window to keep it up.

**Why does the stage freeze instead of going blank when I switch away?**
A frozen frame keeps the meeting calm and makes the switch invisible to viewers. If you'd rather show a card, hide the stage with <kbd>⌃⌥⌘C</kbd>.

**Does it change my monitor setup?**
No. Upstager records your real displays' positions and resolutions before adding the stage, and puts back anything macOS changes.

## Build from source

You need macOS 14 or later and the Swift toolchain. The Command Line Tools are enough; you don't need Xcode.

```sh
git clone https://github.com/jhammond045/upstager.git
cd upstager
scripts/run.sh        # build, install to ~/Applications/Upstager.app and launch
```

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for signing, packaging, releases and how the code fits together.

## License

[MIT](LICENSE) © Jacob Hammond
