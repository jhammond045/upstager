---
name: upstager
description: Control Upstager, the macOS menu-bar app that mirrors only allowed windows onto a virtual "Upstager Stage" display shared in video calls. Use when the user wants to show, switch, hide or reveal what's being screen-shared, change the stage's cards, look, size, rules or shortcuts, or check what call viewers currently see.
---

# Upstager

Upstager gives a video call a **stage**: a virtual display named "Upstager Stage" that the presenter shares instead of their screen. Only windows they allow appear on it. At other times viewers see a card: **Starting** before anything is live, **Hidden** while the stage is covered.

Launching Upstager leaves the stage off. An explicit `stage true` or `show` starts it. Sleep, monitor connections or disconnections, and detection of another app’s window on the stage turn it off. Check `status` before resuming. Use `stage false` when finished sharing.

## Tools

Use the `upstager` MCP tools if they're available. Otherwise use the command line: `upstager <command>`. If that isn't on the PATH, use `npx -y upstager <command>` or `/Applications/Upstager.app/Contents/MacOS/Upstager <command>`. Every command prints JSON, and the tool starts the app if it isn't running.

1. **Start with `status`.** Its `state` is one of `off`, `ready`, `live`, `switching`, `frozen`, `hidden` or `error`, and `viewersSee` says what's on the stage right now.
   - If `screenRecordingPermission` is false, nothing can go live. Ask the user to grant it. `open` with `what: setup` shows them how.
2. **To put a window on stage,** find it with `windows` (optionally by `app`), then call `show` with its `window` id. `show` pins the window there. `follow` goes back to following the user's focus.
   - A window must be allowed first. Pass `allow: true` only when the user asked to show that window. Blocked apps (messaging, mail, password managers) also need `force: true`. Never add `force` on your own.
3. **To hide,** call `hide`. It's instant and always safe. `reveal` removes only the manual cover. The stage stays covered while a password field, a locked screen or a blocked window still requires it.
4. **To check your work,** call `snapshot`. It returns an image of exactly what viewers see. With `sample: true`, it shows the current look applied to a stand-in window.
5. **For settings,** `settings` lists every key with its meaning, and `set` changes one. Common ones:
   - Cards: `card` with `kind` set to `starting` or `hidden`, plus `title` and `subtitle`.
   - Look: `look.margin` (percent, 0–30), `look.cornerRadius`, `look.shadow`, `look.background` (`black`, `color`, `gradient` or `image`), `look.color`, `look.gradientStart`, `look.gradientEnd`, `look.image`.
   - Timing: `stage.switchDelay` and `stage.fade`.
   - Size: `presets`, then `preset`.
   - Shortcuts: `shortcut.<action>`, with a value like `ctrl+opt+cmd+h`.

## Care

People in a live call may be watching. Don't put windows on stage, allow apps or reveal the stage unless the user asked. When unsure, `hide` first and confirm. If they need to find you on stage, `toast` shows a brief message that only the presenter sees.

## Install, if it's missing

- Homebrew: `brew install --cask jhammond045/tap/upstager`. This also links the `upstager` command.
- npm: `npx -y upstager install-app` installs the app into `~/Applications`.
- Full reference: https://github.com/jhammond045/upstager/blob/main/docs/AUTOMATION.md
