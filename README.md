# Tokometer

A tiny macOS menu bar app that shows how much of your Claude plan you've used: the 5-hour session limit and the weekly limit, with reset times.

- **No login, no tokens, no network.** Tokometer reads the usage that Claude Code already caches on your Mac. The App Sandbox enforces this: the app can read only `~/.claude.json` and has no network access.
- **Lightweight.** Native SwiftUI, no dependencies. By default it reads the cache only when you open the panel; turn on **Live updates** to refresh every minute.

> Tokometer is an independent project and is not affiliated with or endorsed by Anthropic.

## Requirements

- A Mac with Apple silicon, running macOS 14 (Sonoma) or later
- [Claude Code](https://code.claude.com), signed in with a Claude subscription (Pro or Max)
- Xcode 16+ or the Command Line Tools (`xcode-select --install`)

## Install

```sh
git clone https://github.com/<your-username>/tokometer.git
cd tokometer
make install
```

This builds the app, copies it to `/Applications` and launches it. Look for the meter icon in your menu bar.

To start Tokometer when you log in, add it in **System Settings → General → Login Items**.

### Other commands

| Command          | What it does                                  |
| ---------------- | --------------------------------------------- |
| `make run`       | Build and launch without installing           |
| `make test`      | Run the tests                                 |
| `make format`    | Format the code with swift-format             |
| `make lint`      | Check formatting and style                    |
| `make uninstall` | Quit Tokometer, remove it from Applications and delete its settings |
| `make clean`     | Delete build output                           |

## Usage

Click the icon to see:

- **Current session**: the 5-hour rolling limit
- **Weekly**: all models, plus per-model limits when your plan has them, named by model (for example, "Weekly · Fable")
- **Credit allowance** and **Extra usage**: dollar amounts spent against their caps, shown only when your plan has them

Each limit shows the percentage used and when it resets. The tick on each bar marks where you'd be at an even pace: the share of the window that has passed. A fill past the tick means you're using the limit faster than it refills. Bars are green, turn orange at 75% and red at 90%, or at the levels Claude Code reports. A window that resets is shown as unused right away, even before Claude Code refreshes the cache. The menu bar meter points at whichever limit is fullest, including per-model limits. With no data, the meter shows an empty dial and "–".

Settings in the panel:

- **Show percentage**: show the number next to the menu bar icon. Off by default.
- **Live updates**: re-read the cache every minute, so the menu bar stays current without opening the panel. Off by default.

## How it works

Claude Code stores your plan usage in `~/.claude.json` (the `cachedUsageUtilization` key) and refreshes it while it runs. Tokometer reads that file each time you open the panel, when your Mac wakes, and every minute if **Live updates** is on. It skips parsing when the file hasn't changed, and keeps the last good numbers if it catches Claude Code mid-write. Nothing is sent anywhere.

Because the numbers come from Claude Code, they're only as fresh as Claude Code's last save, which can lag behind `/usage`. The footer shows when Claude Code saved them and when Tokometer last checked, and warns in orange once they're more than 10 minutes old. The cache format isn't a public API, so a Claude Code update could change it. If that happens, please open an issue.

## Troubleshooting

**"Claude Code Not Found"**: install Claude Code and sign in with `claude`.

**"Can't Follow a Symlink"**: `~/.claude.json` is a symlink (for example, from a dotfiles manager), and the sandbox lets Tokometer read only the real file at that path.

**"No Usage Yet"**: send a message in Claude Code, then reopen the panel. Usage is only available for Claude subscription plans, not API keys.

**The icon doesn't appear**: your menu bar may be full. Quit some menu bar apps, or use a menu bar manager.

**`make` fails with an Xcode error**: if your Xcode install is broken, `make` itself may not start. Point it at the Command Line Tools instead:

```sh
DEVELOPER_DIR=/Library/Developer/CommandLineTools make install
```

## Project structure

```
Sources/Tokometer/
  TokometerApp.swift   App entry point and menu bar item
  UsageStore.swift     Loads usage and runs live updates
  Model/               Reads and parses Claude Code's usage cache
  Views/               SwiftUI views, formatting and the menu bar icon
Tests/TokometerTests/  Parser tests (Swift Testing)
Support/               Info.plist and sandbox entitlements
Makefile               Build, sign, install and test
```

## Contributing

Issues and pull requests are welcome. The code follows the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/) and is formatted with [swift-format](https://github.com/swiftlang/swift-format) (see `.swift-format`). Before opening a PR, run `make format`, `make lint` and `make test`.

## Acknowledgements

The pace marker and the credit fields follow ideas from [ClaudeUsageBar](https://github.com/Artzainnn/ClaudeUsageBar) (MIT).

## License

[MIT](LICENSE)
