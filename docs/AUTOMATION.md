# Automating Upstager

Everything you can do from Upstager's menu and Settings window, scripts and AI agents can do too. One set of commands is reachable four ways:

| Way | Best for | Gets answers back |
|---|---|---|
| [`upstager` command-line tool](#command-line) | Scripts, Terminal, Shortcuts ("Run Shell Script") | Yes, as JSON |
| [MCP server](#ai-agents-mcp) | Claude Code, Claude Desktop, Cursor and other MCP clients | Yes, including a picture of the stage |
| [`upstager://` links](#links) | Stream Deck, Raycast, Alfred, keyboard launchers | No |
| [The socket](#the-socket) | Your own programs | Yes, and it can stream changes |

Commands only work while **Settings › Automation › Allow scripts and agents to control Upstager** is on. It's on by default. The command-line tool and MCP server start Upstager if it isn't running.

Launching Upstager leaves the stage off. An explicit `stage true` or `show` starts it. Sleep, monitor connections or disconnections, and detection of another app’s window on the stage turn it off. Check `status` before resuming. Use `stage false` when finished sharing.

> **Viewers may be watching.** Anything that can run commands as you can put an allowed window on stage, or allow a new one. `hide` is always safe. Before `show` puts a window on stage, it must be allowed, or the command must say `allow`. Blocked apps also need `force`.

## Command line

The tool is the app itself: `/Applications/Upstager.app/Contents/MacOS/Upstager`. Installing with Homebrew (`brew install --cask jhammond045/tap/upstager`) links it as `upstager`. Without Homebrew, `npx -y upstager …` runs it through npm and installs the app on first use. Or click **Install Command-Line Tool…** in Settings › Automation, which links it into `/usr/local/bin`. You can also make the link yourself:

```sh
sudo ln -sf /Applications/Upstager.app/Contents/MacOS/Upstager /usr/local/bin/upstager
```

Every command prints JSON on stdout. Errors go to stderr with exit status 1, and usage errors exit with 2.

```sh
upstager status                         # what's on stage, and why
upstager windows --app Safari           # on-screen windows, with ids
upstager show 4821 --allow              # put window 4821 on stage, allowing it for this session
upstager show --app Keynote --title Q3  # or find it by app and title
upstager follow                         # unpin: follow your focus again
upstager hide                           # cover the stage now
upstager reveal
upstager card hidden "Back in 5" "Grabbing coffee"
upstager set stage.switchDelay 0.25
upstager set shortcut.hide ctrl+opt+cmd+h
upstager preset 1440p
upstager snapshot ~/Desktop/stage.png   # exactly what viewers see
upstager watch                          # one JSON line now and on every change
```

Global options are `--compact` (one-line JSON) and `--no-launch` (fail instead of starting Upstager). For details, run `upstager help <command>`. For every command and setting as JSON, run `upstager schema`.

### Commands

| Command | Does |
|---|---|
| `status` | State (`off`, `ready`, `live`, `switching`, `frozen`, `hidden`, `error`), reason, what viewers see, live/requested/focused window, size, output, problems |
| `windows [--app A]` | On-screen windows with `id`, app, title, frame, `allowed`, `onStage` |
| `show <id> \| --app A [--title T] [--allow] [--force]` | Put a window on stage and pin it, whatever has focus. Turns the stage on. Doesn't reveal a hidden stage |
| `follow` / `pin` | Follow focus again / pin the live window |
| `hide` / `reveal` / `toggle-hidden` | Cover or uncover. `reveal` leaves the stage covered if secure input, a locked screen or a blocked window still requires it |
| `stage [true\|false]` | Turn the virtual display on or off (toggle without a value) |
| `preview [true\|false]` | The presenter-only preview panel |
| `allow <id\|app> [--force]` | Allow a window (this session) or app (saved) |
| `block <id\|app>` | Block a window or app. Anything blocked that's on stage is covered at once |
| `unallow <id\|app>` / `unblock <id\|app>` | Undo either |
| `rules` / `restore-default-blocks` | Show the rules / block the default list again |
| `settings` / `get <key>` / `set <key> <value>` | All settings with meanings; read or change one |
| `presets` / `preset <id>` | Stage sizes / switch size |
| `add-preset <name> <w> <h> [--hidpi] [--use]` / `remove-preset <id>` | Custom sizes, in points |
| `card <starting\|hidden> [title] [subtitle]` | Card text in one go |
| `snapshot [path] [--sample]` | PNG of what viewers see now, at the stage's pixel size. `--sample` previews the current look with a stand-in window |
| `toast <text>` | A brief message only the presenter sees |
| `open <settings\|setup\|preview> [tab]` | Open a window for the presenter |
| `retry` / `version` / `quit` | |

### Settings keys

| Key | Value |
|---|---|
| `stage.preset` | Preset id (see `presets`) |
| `stage.switchDelay` | Seconds, 0–10 |
| `stage.fade` | Seconds, 0–3 |
| `stage.highlightLiveWindow`, `stage.preview` | `true` / `false` |
| `look.margin` | Space around the window, in percent of the stage's shorter side (0–30) |
| `look.cornerRadius` | Window corner radius in stage points (0–40) |
| `look.shadow` | `true` / `false` |
| `look.background` | `black`, `color`, `gradient` or `image` |
| `look.color`, `look.gradientStart`, `look.gradientEnd` | `#RRGGBB`. Setting one also switches the background to that kind |
| `look.gradientAngle` | Degrees: 0 runs left to right, 90 bottom to top |
| `look.image` | Path to an image, which Upstager copies; empty removes it |
| `rules.mode` | `allowList` or `allApps` |
| `rules.includeMenus`, `rules.hideDuringSecureInput` | `true` / `false` |
| `card.starting.title`, `card.starting.subtitle`, `card.hidden.title`, `card.hidden.subtitle` | Text; an empty subtitle removes it |
| `card.background` | `stage`, `color` or `image` |
| `card.color` | `#RRGGBB` |
| `card.image` | Path to an image, which Upstager copies; empty removes it |
| `general.launchAtLogin`, `automation.enabled` | `true` / `false` |
| `shortcut.<action>` | Like `ctrl+opt+cmd+h`, or `none` or `default`. Actions: `toggleHidden`, `hide`, `pin`, `toggleWindow`, `toggleApp`, `preview`, `stage`, `settings` |

Shortcut keys are `a`–`z`, `0`–`9`, `f1`–`f20`, `space`, `return`, `tab`, `delete`, `escape`, arrows (`left`, `right`, `up`, `down`), `home`, `end`, `pageup`, `pagedown` and the punctuation keys. A shortcut needs `ctrl`, `opt` or `cmd`. Function keys work alone.

## AI agents (MCP)

`Upstager mcp` is a [Model Context Protocol](https://modelcontextprotocol.io) server on stdin and stdout. Each command above, except `watch`, is a tool with the same name, with `_` in place of `-`. Read-only tools are marked as such. `snapshot` returns the image itself, so an agent can check what viewers see.

**Claude Code:**

```sh
claude mcp add upstager -- npx -y upstager mcp
```

Or install the plugin, which bundles the MCP server with a skill that teaches Claude how to use it:

```
/plugin marketplace add jhammond045/upstager
/plugin install upstager@upstager
```

**Claude Desktop, Cursor and others** (`mcpServers` in the client's config):

```json
{
  "mcpServers": {
    "upstager": { "command": "npx", "args": ["-y", "upstager", "mcp"] }
  }
}
```

`npx` installs the app into `~/Applications` the first time if it isn't already in `/Applications`. If you'd rather not go through npm, give the app's own path, `/Applications/Upstager.app/Contents/MacOS/Upstager`, with the argument `mcp`. Upstager is also in the [MCP Registry](https://registry.modelcontextprotocol.io) as `io.github.jhammond045/upstager`.

Settings › Automation shows both snippets with your app's actual path, each with a **Copy** button.

Things to ask an agent:
- "Put my Keynote window on stage and hide everything else."
- "Hide the stage, set the hidden card to 'Back at 2:15', and show me what viewers see."
- "Make ⌃⌥⌘B hide the stage, and set the switch delay to a quarter second."
- "Which windows could go on stage right now?"

## Links

Each command also works as a link: `upstager://<command>/<positional>/…?<option>=<value>`. Links give no answer back. If one fails, Upstager shows a brief message to the presenter.

```sh
open -g "upstager://hide"
open -g "upstager://show?app=Keynote&allow=true"
open -g "upstager://set/card.hidden.title/Back%20soon"
open -g "upstager://preset/1440p"
```

Older links still work: `upstager://curtain[/on|off]`, `upstager://pin` (which toggles), `upstager://delay/<s>` and `upstager://fade/<s>`.

## The socket

Upstager listens on `~/Library/Application Support/Upstager/control.sock`. Only your user account can open it: the socket file is mode 600, and Upstager checks the connecting process's user id. Send one JSON object per line:

```json
{"cmd": "show", "args": {"window": 4821, "allow": true}}
```

Each answer comes back as one line: `{"ok": true, "result": …}` or `{"ok": false, "error": "…"}`. After `{"cmd": "watch"}` the connection stays open. Upstager answers with the current status, then sends `{"event": "status", "status": …}` whenever it changes.

```sh
echo '{"cmd":"status"}' | nc -U ~/Library/Application\ Support/Upstager/control.sock
```
