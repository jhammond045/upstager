# upstager

The command-line tool and MCP server for [Upstager](https://github.com/jhammond045/upstager), a macOS app (macOS 14 or later) for screen sharing in video calls. It mirrors only the windows you allow onto a virtual display named "Upstager Stage", which you share instead of your screen.

This package runs the tool that's built into the Upstager app. It looks for the app in `/Applications`, then `~/Applications`. If it doesn't find it, it downloads the matching release from GitHub, checks it against the release's SHA-256 checksums, and installs it into `~/Applications`.

```sh
npx -y upstager status                  # what's on stage, as JSON
npx -y upstager windows --app Keynote   # windows, with ids
npx -y upstager show 4821 --allow       # put a window on stage
npx -y upstager hide
npx -y upstager snapshot ~/Desktop/stage.png
npx -y upstager help
```

## MCP server for AI agents

```sh
claude mcp add upstager -- npx -y upstager mcp
```

Other clients use this config:

```json
{ "mcpServers": { "upstager": { "command": "npx", "args": ["-y", "upstager", "mcp"] } } }
```

The tools cover reading the state, listing windows, putting one on stage, hiding and revealing, the cards, the look, stage size, sharing rules and shortcuts. `snapshot` returns an image of exactly what viewers see.

## Extra commands

| Command | Does |
|---|---|
| `install-app` | Installs or reinstalls the app version that matches this package into `~/Applications` |
| `where` | Prints the path of the app being used |

To use a particular copy of the app, set `UPSTAGER_APP=/path/to/Upstager.app`.

[Every command and setting](https://github.com/jhammond045/upstager/blob/main/docs/AUTOMATION.md) · MIT licence
