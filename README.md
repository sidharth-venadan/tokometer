# Tokometer: a session and usage tracker for Claude Code

A tiny macOS menu bar app that keeps track of your Claude Code sessions, tells you when they need you, and shows how much of your Claude plan you've used.

- **Every session in one place.** See all your running Claude Code sessions and whether each is working, idle or waiting for you.
- **Know when a session needs you.** Get a notification when a session is waiting for your input, such as a tool to approve. Click it to go straight to that session.
- **Know when a task is done.** Click the bell on a session to be notified when it finishes its task.
- **Track your Claude usage.** See how much of your 5-hour and weekly limits you've used, when they reset, and whether you're using them faster than they refill.

It's also:

- **One click to the right tab.** Click a session, or its notification, to bring up its window and tab in iTerm2 or Terminal.
- **No login, no tokens.** Tokometer reads what Claude Code saves on your Mac. To get fresh numbers it runs `claude -p /usage`, so Claude Code makes the request with its own login. Tokometer never reads a token or connects to anything itself.
- **Lightweight.** Native SwiftUI, no dependencies. Usage updates when you open the panel; sessions update as they change.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/sessions-dark.png">
    <img src="docs/images/sessions-light.png" width="48%" alt="The Tokometer panel open below its menu bar icon on the Sessions tab, listing four Claude Code sessions, each with its folder, state, a bell and an open button: one needs input, two are working and one is idle">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/usage-dark.png">
    <img src="docs/images/usage-light.png" width="48%" alt="The Tokometer panel open below its menu bar icon on the Usage tab, with bars for the 5-hour session limit, the weekly limit and a per-model weekly limit, and below them the settings for showing the percentage and session notifications">
  </picture>
</p>

## Requirements

- A Mac with Apple silicon, running macOS 14 (Sonoma) or later
- [Claude Code](https://code.claude.com), signed in with a Claude subscription (Pro or Max)
- To build from source: Xcode 16+ or the Command Line Tools (`xcode-select --install`)

## Install

### Download

1. Download `Tokometer-<version>.dmg` from the [latest release](https://github.com/sidharth-venadan/tokometer/releases/latest).
2. Open it and drag **Tokometer** to **Applications**.
3. Open Tokometer. Look for the meter icon in your menu bar.

Tokometer isn't notarized by Apple, so macOS blocks it the first time you open it:

- **macOS 15 (Sequoia) or later:** click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the message about Tokometer.
- **macOS 14 (Sonoma):** Control-click Tokometer in Applications, choose **Open**, then click **Open** again.

Or clear the quarantine flag from Terminal: `xattr -dr com.apple.quarantine /Applications/Tokometer.app`

Since you're getting past Gatekeeper, check the download first. Each release is built by the release workflow in this repository, which records where it came from, so you can verify it with the [GitHub CLI](https://cli.github.com):

```sh
gh attestation verify Tokometer-<version>.dmg --repo sidharth-venadan/tokometer
```

Or compare `shasum -a 256 Tokometer-<version>.dmg` with the SHA-256 in the release notes.

### Build from source

```sh
git clone https://github.com/sidharth-venadan/tokometer.git
cd tokometer
make install
```

This builds the app, copies it to `/Applications` and launches it. Look for the meter icon in your menu bar.

To start Tokometer when you log in, add it in **System Settings → General → Login Items**.

### Other commands

| Command          | What it does                                  |
| ---------------- | --------------------------------------------- |
| `make run`       | Build and launch without installing           |
| `make dmg`       | Build a disk image for a release, in `build/` |
| `make test`      | Run the tests                                 |
| `make format`    | Format the code with swift-format             |
| `make lint`      | Check formatting and style                    |
| `make uninstall` | Quit Tokometer, remove it from Applications and delete its settings |
| `make clean`     | Delete build output                           |

## Usage

Click the icon to open the panel on **Sessions**, the first tab. **Usage** is next to it.

### Sessions

Every running Claude Code session, with its name, folder and state:

- **Input needed** (orange): Claude is waiting for you, for example to approve a tool or answer a question. These are listed first.
- **Working** (green): Claude is busy.
- **Idle** (gray): at the prompt, waiting for your next message.

Each session shows its folder (relative to your home folder) and how long it's been in that state. Past six sessions, the list scrolls. While any session is waiting, the menu bar icon shows a dot and the Sessions tab shows the count in an orange badge. The list updates within about a second of a change, whether or not the panel is open.

#### Jump to a session

Click anywhere on a session's row to jump to it; the button at the end of each row shows it can be clicked. In iTerm2 and Terminal, Tokometer selects the session's own window and tab; macOS asks once for permission to control each app. Other terminals and editors (Ghostty, Warp, VS Code, …) are brought to the front, but you pick the tab yourself. Sessions inside tmux or over SSH can't be reached.

#### Notifications

Turn on **Notify when a session needs you** and Tokometer shows a macOS notification when a session starts waiting for you, with the session's name and folder. Click the notification to jump to the session, the same as clicking its row. The notification goes away once the session is no longer waiting. Sessions already waiting when Tokometer starts don't send one.

To hear about one session only, click the bell on its row. Tokometer then notifies you when that session finishes its task (goes from working to idle) or starts waiting, even with the setting off. The bell stays on until you click it again or the session ends.

### Usage

Your plan's limits:

- **Current session**: the 5-hour rolling limit
- **Weekly**: all models, plus per-model limits when your plan has them, named by model (for example, "Weekly · Fable")
- **Credit allowance** and **Extra usage**: dollar amounts spent against their caps, shown only when your plan has them

Each limit shows the percentage used and when it resets. The tick on each bar marks where you'd be at an even pace: the share of the window that has passed. A fill past the tick means you're using the limit faster than it refills. Bars are green, turn orange at 75% and red at 90%, or at the levels Claude Code reports. A window that resets is shown as unused right away, even before the next update. The menu bar meter points at whichever limit is fullest, including per-model limits. With no data, the meter shows an empty dial and "–".

### Settings

Settings in the panel:

- **Show percentage**: show the number next to the menu bar icon. Off by default.
- **Notify when a session needs you**: show a notification when a session starts waiting for you. macOS asks for permission the first time. Off by default.

## How it works

Claude Code stores your plan usage in `~/.claude.json` (the `cachedUsageUtilization` key), but updates it only when you run `/usage`. So when the saved numbers are more than 5 minutes old, Tokometer runs `claude -p /usage` in the background to update them, then reads the file. It does this when you open the panel and shortly after your Mac wakes; **Refresh** always does it. The run takes a second or two, uses no model tokens, and doesn't save a session, start your MCP servers or run your hooks. Tokometer skips parsing when the file hasn't changed, and keeps the last good numbers if it catches Claude Code mid-write.

For sessions, Claude Code writes a small file for each running session to `~/.claude/sessions/` and updates its status as it works. Tokometer watches that folder, and every 30 seconds drops sessions whose process has ended without removing its file. It opens only the `.json` files there, never the `.key` files beside them, which hold session tokens. To jump to a session, it follows the session's process up to the app it runs in, and asks iTerm2 or Terminal for the tab with the session's TTY.

The footer shows when Claude Code saved the numbers and when Tokometer last checked, and warns in orange if they're more than 10 minutes old or Claude Code couldn't update them. Neither format is a public API, so a Claude Code update could change them. If that happens, please open an issue.

### Privacy and security

Tokometer makes no network connections and sends nothing anywhere. It reads `~/.claude.json` whole, which also holds your account's name and email, but uses only the `cachedUsageUtilization` key. In `~/.claude/sessions/` it opens only the `.json` files.

It isn't sandboxed, because the App Sandbox can't run `claude` ([ADR 0008](specs/adr/0008-refresh-with-claude.md)). It runs the first `claude` it finds in the folders listed under [Troubleshooting](#troubleshooting), or else asks your login shell, which runs your shell startup files. The `claude` it runs gets your environment and, as far as macOS is concerned, Tokometer's permission to control iTerm2 and Terminal. So a program that replaced your `claude` could use that permission. Such a program could already change your shell startup files, so this adds little, but it's worth knowing.

To report a security issue, see [SECURITY.md](SECURITY.md).

> [!NOTE]
> **Vibecoded, lightly tested.** Code, notes and docs were written by an AI (Claude) in conversation with the author. Read what you run. No warranty, no support.

## Troubleshooting

**"Claude Code Not Found"**: install Claude Code and sign in with `claude`.

**"No Usage Yet"**: sign in to Claude Code with `claude`, then click Refresh. Usage is only available for Claude subscription plans, not API keys.

**"Can't Read Claude Code's Settings"**: `~/.claude.json` is there but Tokometer can't open it. Check that it's a file you can read, such as with `ls -l ~/.claude.json`.

**"Can't find Claude Code to update usage"**: Tokometer looks for `claude` in `~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin` and `/usr/local/bin`, then asks your login shell. If yours is elsewhere, link it into `~/.local/bin`.

**"Claude Code couldn't update usage"**: run `claude -p /usage` in a terminal to see why; usually Claude Code needs you to sign in again.

**No sessions listed while Claude Code is running**: update Claude Code. Tokometer needs a version that writes `~/.claude/sessions/`.

**Clicking a session doesn't select its tab**: allow Tokometer under **System Settings → Privacy & Security → Automation**. After rebuilding with `make install`, macOS may ask again.

**The icon doesn't appear**: your menu bar may be full. Quit some menu bar apps, or use a menu bar manager.

**`make` fails with an Xcode error**: if your Xcode install is broken, `make` itself may not start. Point it at the Command Line Tools instead:

```sh
DEVELOPER_DIR=/Library/Developer/CommandLineTools make install
```

## Project structure

```
Sources/Tokometer/
  TokometerApp.swift     App entry point and menu bar item
  UsageStore.swift       Loads and refreshes usage
  SessionStore.swift     Watches the running sessions
  SessionNotifier.swift  Notifies when a session starts waiting or a watched one finishes
  TerminalFocus.swift    Brings a session's terminal tab to the front
  ProcessRunner.swift    Runs claude and osascript off the main thread, with a timeout
  Model/                 Reads Claude Code's usage cache and session files, and runs claude -p /usage
  Views/                 SwiftUI views, formatting and the menu bar icon
Tests/TokometerTests/    Unit tests (Swift Testing)
.github/workflows/       CI: lint, tests and the app build
docs/images/             README screenshots
specs/                   Decisions (ADRs), milestones and the file formats Tokometer reads
Support/                 Info.plist, entitlements and the app icon
Makefile                 Build, sign, install and test
```

## Contributing

Issues and pull requests are welcome. The code follows the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/) and is formatted with [swift-format](https://github.com/swiftlang/swift-format) (see `.swift-format`). Before opening a PR, run `make format`, `make lint` and `make test`. CI runs the lint, the tests and the app build on every pull request.

## License

[MIT](LICENSE)
