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
- **Your own cards:** write the title and a subtitle for each card ("Back at 2:15"), and pick a background: the stage, a solid colour or your own image.
- A **preview** panel and a **live outline** so you always know what's on stage.
- **Presentation looks:** frame the window with a margin, rounded corners and a drop shadow, over a colour, a gradient or your own image, like a slide.

  <img alt="A window on stage with a margin, rounded corners and a shadow, over a gradient" src="docs/images/look-example.png" width="560">


**Privacy by default**
- Only windows and apps you allow can appear. Messaging and mail apps, password managers, System Settings and call apps are blocked by default.
- Allow a single window for this session, or always allow an app. Browsers and blocked apps ask before being allowed wholesale.
- Blocking something that's on stage covers the stage immediately and discards every picture of it, even when pinned.
- Automatic curtain during secure input, screen lock and display sleep.
- Confirmations that would widen what can appear on stage default to **Cancel**.

**Fits your setup**
- Stage sizes: 720p, 1080p (default), 1440p, 4K, 16:10, 4:3, ultrawide 21:9, or your own named custom sizes. Changing size keeps the same display, so the call keeps sharing it.
- Leaves your real monitors alone: plugging displays in and out keeps your saved resolution and arrangement.
- Global shortcuts you can change to any keys, and a Settings window for everything else.
- Built to be automated: a command-line tool, an **MCP server for AI agents**, and `upstager://` links for Stream Deck, Raycast and Shortcuts.
- Universal app for Apple silicon and Intel. It lives in the menu bar, with no Dock icon.

## Install

**Homebrew** (this also installs the `upstager` command):

```sh
brew install --cask jhammond045/tap/upstager
```

**Or download** it:
1. Get **Upstager-&lt;version&gt;.dmg** (or the .zip) from the [latest release](https://github.com/jhammond045/upstager/releases/latest).
2. Drag **Upstager** to your Applications folder and open it.

**Or let an agent install it:** `npx -y upstager install-app` installs the app into `~/Applications`, and `npx -y upstager mcp` does the same on first use.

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
| ◐ purple | Hidden | The Hidden card ("Back in a moment") |
| ▲ yellow | Capture problem | The Hidden card (retry from the menu) |
| no mark | Ready | The Starting card ("Starting soon") |

### Keyboard shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌃⌥⌘C</kbd> | Hide or reveal the stage (hiding is instant) |
| <kbd>⌃⌥⌘H</kbd> | Hide only. Pressing it again never reveals |
| <kbd>⌃⌥⌘P</kbd> | Pin the live window, or unpin |
| <kbd>⌃⌥⌘W</kbd> | Allow or block the focused window for this session |
| <kbd>⌃⌥⌘A</kbd> | Always allow the focused app, or remove it from Allowed Apps |
| <kbd>⌃⌥⌘V</kbd> | Show or hide the preview |

Change any of them, or add shortcuts for turning the stage on and off and for opening Settings, in **Settings › Shortcuts**. If another app already uses a shortcut, both Settings and the menu tell you, and every action is also in the menu.

### Settings

**Settings…** in the menu (<kbd>⌘,</kbd> while it's open) has seven tabs:
- **General:** stage on or off, open at login, switch delay, transition, preview and outline.
- **Stage Size:** built-in sizes, plus custom sizes with the pixel size worked out as you type.
- **Presentation:** margin, corner radius, shadow and background (black, a colour, a gradient or an image), previewed as you change them.
- **Sharing Rules:** what can go on stage, plus allowed and blocked apps and this session's window exceptions.
- **Cards:** what viewers see between windows, previewed as you type.
- **Shortcuts:** click and press new keys.
- **Automation:** turn control by scripts and agents on or off, install the command-line tool, and copy the MCP setup.

<table>
<tr>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-presentation-dark.png"><img alt="Settings: Presentation" src="docs/images/settings-presentation-light.png"></picture></td>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-cards-dark.png"><img alt="Settings: Cards" src="docs/images/settings-cards-light.png"></picture></td>
</tr>
<tr>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-shortcuts-dark.png"><img alt="Settings: Shortcuts" src="docs/images/settings-shortcuts-light.png"></picture></td>
<td><picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-automation-dark.png"><img alt="Settings: Automation" src="docs/images/settings-automation-light.png"></picture></td>
</tr>
</table>

### Automation and AI agents

Upstager can be driven entirely by scripts and agents. Anything you can do in the menu or Settings, they can do: put a particular window on stage, hide, change the cards, change any setting, or take a snapshot of exactly what viewers see.

```sh
upstager windows --app Keynote     # find the window
upstager show 4821 --allow         # put it on stage, pinned
upstager card hidden "Back at 2:15"
upstager hide
upstager snapshot ~/Desktop/stage.png
```

- **AI agents:** Upstager is an MCP server. To add it to Claude Code, run `claude mcp add upstager -- npx -y upstager mcp`, or install the plugin (MCP server and skill) with `/plugin marketplace add jhammond045/upstager` and then `/plugin install upstager@upstager`. Then you can ask, for example, "put my Keynote window on stage on a gradient with a shadow, and show me what viewers see". It's also listed in the MCP Registry as `io.github.jhammond045/upstager`. Agents can start from [llms.txt](llms.txt).
- **Command line:** the `upstager` tool prints JSON, and starts Upstager if it isn't running. To install it, use **Settings › Automation**.
- **Links:** for Stream Deck, Raycast and Shortcuts, every command also works as a link, such as `open -g "upstager://hide"`. The older `upstager://curtain`, `pin`, `preset/<name>`, `delay/<s>` and `fade/<s>` links still work.

[**The automation guide**](docs/AUTOMATION.md) lists every command and setting, and documents the socket for your own programs.

## Privacy and safety, precisely

Upstager is built so that the stage only ever shows what you meant to show. Here is exactly what that means.

- **Share the stage, not your whole screen.** Only Upstager Stage is protected. If you share your whole display instead, everything on it is visible as usual.
- **One window by default.** The capture contains a single window and nothing over it. **Include Menus and Dialogs** (in Sharing Rules) widens it to the app's menus, popovers and sheets. It asks first, because other windows that app opens over the shared one can then appear too.
- **Presenter-only extras.** Upstager's preview, outline and on-screen messages ask macOS not to be captured, but macOS doesn't guarantee it. That's another reason to share only the stage.
- **Rules you can see.** A window you allow or block for this session overrides app rules. For apps, block beats allow. The looser **All Apps Mode** puts everything not blocked on stage. It asks first, and stays labelled in the menu and preview while it's on.
- **Automation stays on your Mac.** Scripts and agents reach Upstager through a socket that only your user account can open, never over the network. They still have to allow a window before showing it, and blocked apps need an explicit `force`. To turn it off, use **Settings › Automation**.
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
