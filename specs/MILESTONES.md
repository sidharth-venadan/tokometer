# Milestones

## M1: Usage meter — Done

Menu bar gauge and panel for the 5-hour session limit and weekly limits, read from `~/.claude.json`. Live updates setting, stale-data warning.

## M2: Pace and spending — Done (PR #1, #2)

- Pace tick on each usage bar ([ADR 0003](adr/0003-pace-marker.md))
- Per-model limits named by model, such as "Weekly · Fable"
- Credit allowance and Extra usage rows
- Usage alerts were built and then dropped ([ADR 0004](adr/0004-no-usage-alerts.md))

Open: the spending fields haven't been checked against an account that has them ([FORMATS.md](FORMATS.md#spending)).

## M3: Sessions tab — Done (PR #3)

- Sessions tab, first and open by default, listing running Claude Code sessions ([ADR 0005](adr/0005-session-status-from-files.md))
- Waiting sessions in orange, working in green, idle in gray
- Badge on the menu bar icon and a count on the tab while any session is waiting
- Live updates via FSEvents, with a 30-second check for ended sessions ([ADR 0006](adr/0006-session-liveness.md))

Confirmed on a real install: the list follows sessions as they start, change status and end.

## M4: Jump to a session — Done

Click a session row to bring its terminal tab to the front ([ADR 0007](adr/0007-jump-to-session.md)).

- Find the terminal by walking the process's parents, and the tab by its TTY (`/dev/ttysNNN`).
- iTerm2 and Terminal.app select the exact tab through AppleScript, after a one-time macOS permission prompt.
- Other terminals (Ghostty, Warp, VS Code, Cursor) are only brought to the front.
- Rows show an open button, with the name on its own line above the folder and the status, so long names aren't cut off.
- The list scrolls past six sessions, so the panel stays on screen.
- Answering a prompt from Tokometer is out of scope: it would need Claude Code's private peer channel and the `.key` tokens.

Confirmed on a real install: selecting the tab works with iTerm2, first inside the sandbox and again after [ADR 0008](adr/0008-refresh-with-claude.md) left it.

## M5: Fresh usage — Done (PR #9)

Claude Code stopped saving usage outside `/usage`, so the panel showed numbers days old ([ADR 0008](adr/0008-refresh-with-claude.md)).

- Run `claude -p /usage` when the panel opens and the numbers are over 5 minutes old, and on every Refresh
- Leave the App Sandbox, which can't run `claude`
- Show "Updating…" while it runs, and why it failed when it does

Confirmed on a real install: `claude` is found, and Live updates keep the menu bar current.

## M6: Waiting notifications — Done

A macOS notification when a session starts waiting for you ([ADR 0009](adr/0009-waiting-notifications.md)).

- **Notify when a session needs you** setting, off by default
- Names the session, with its folder and why it's waiting
- Clicking it jumps to the session, like clicking its row
- Removed once the session stops waiting; nothing for sessions already waiting at launch

Confirmed on a real install: the permission prompt appears, notifications arrive, and clicking one selects the session's tab.

## M7: Review fixes — Done (PR #11, #12, #13)

A code review by five reviewers, each covering security, design patterns, architecture, performance or maintainability.

- File reads, refreshes and jumping to a session run off the main thread, so a large `~/.claude.json` or a busy terminal can't freeze the menu ([ADR 0007](adr/0007-jump-to-session.md))
- Session files are checked after opening and read up to a limit, so a pipe or a growing file can't hang the app
- A refresh that outlives its timeout gets SIGTERM, then SIGKILL, and the path to `claude` is kept ([ADR 0008](adr/0008-refresh-with-claude.md))
- Notification text drops control characters and direction overrides, and is cut to 100 characters ([ADR 0009](adr/0009-waiting-notifications.md))
- Separate errors for an unreadable `~/.claude.json` and for a `claude` that can't be started
- Fewer menu bar redraws, and shared code moved into its own files
- CI runs lint, tests and the app build on every pull request

Skipped: checking that a session's process is `claude`. Process names vary (`claude`, or the version such as `2.1.348`), and anyone who can forge a session file can also copy its start time.

## M8: Watch a session — Done (PR #19)

A bell on each session row for a notification when that session finishes or needs you ([ADR 0011](adr/0011-watch-a-session.md)).

- Off by default, per session; stays on until turned off or the session ends
- "Finished" when a watched session goes from working to idle; waiting prompts too, even with the global setting off
- Clicking it jumps to the session; it's removed when the session starts working again

Confirmed on a real install: the bell shows on each row, and a "Finished" notification arrives when a watched session goes idle.

## M9: Public release — In progress

A review before making the repository public.

- Releases carry a build provenance attestation and their SHA-256, and the README says how to check them; workflow actions are pinned to commits and kept current by Dependabot
- GitHub's free plan only allows attestations in public repositories, so 1.1.2 has none: make a new release after going public
- `SECURITY.md`, and a README section on what Tokometer reads and runs
- Live updates hidden from the panel ([ADR 0012](adr/0012-hide-live-updates.md))
- A simpler process runner, file decoding and terminal lookup
- A refresh waits 10 seconds after a wake, so it doesn't fail before the network is back
- A timed-out `claude` run's SIGKILL goes to its whole process group, like the SIGTERM before it
- An unknown session status is cleaned like the other strings read from session files
- The panel loads only while it's open, with one clock ([ADR 0013](adr/0013-load-panel-while-open.md))
- `claude -p /usage` runs when the Usage tab opens, not every time the panel does ([ADR 0008](adr/0008-refresh-with-claude.md))
- The menu bar shows the same percentage as the panel; rounding twice could show 1% less
