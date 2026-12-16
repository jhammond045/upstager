# Agent notes

## Using Upstager

To use Upstager, rather than change its code, read [llms.txt](llms.txt) and [plugin/skills/upstager/SKILL.md](plugin/skills/upstager/SKILL.md).

## Working on this repository

- It's a Swift package for macOS 14 or later, and builds with the Command Line Tools: `scripts/build.sh` installs the app to `~/Applications`. For the layout, see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
- Commands, settings keys and their help all live in `Sources/Upstager/ControlSpec.swift`. That one table drives the CLI, the MCP tools and URL parsing. To add a command, add it there and handle it in `Control.swift` (`perform`). To add a setting, also add it to `settingValue` and `setSetting`.
- Keep these in step with any command or setting change: `docs/AUTOMATION.md` and the skill. The plugin and npm versions have to match the release.
- Releases come from pushing a tag `vX.Y.Z`. `.github/workflows/release.yml` then builds the app, publishes the GitHub release, and, if the secrets exist, updates the Homebrew tap and publishes `npm/` to npm.
- Upstager must never widen what can appear on stage unless someone asks. Confirmations default to Cancel, and agents need `allow` or `force` to do it.
