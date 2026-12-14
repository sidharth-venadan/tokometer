# Milestones

## M1: Usage meter — Done

Menu bar gauge and panel for the 5-hour session limit and weekly limits, read from `~/.claude.json`. Live updates setting, stale-data warning.

## M2: Pace and spending — Done (PR #1, #2)

- Pace tick on each usage bar ([ADR 0003](adr/0003-pace-marker.md))
- Per-model limits named by model, such as "Weekly · Fable"
- Credit allowance and Extra usage rows
- Usage alerts were built and then dropped ([ADR 0004](adr/0004-no-usage-alerts.md))

Open: the spending fields haven't been checked against an account that has them ([FORMATS.md](FORMATS.md#spending)).

## M3: Sessions tab — In review (PR #3)

- Sessions tab, first and open by default, listing running Claude Code sessions ([ADR 0005](adr/0005-session-status-from-files.md))
- Waiting sessions in orange, working in green, idle in gray
- Badge on the menu bar icon and a count on the tab while any session is waiting
- Live updates via FSEvents, with a 30-second check for ended sessions ([ADR 0006](adr/0006-session-liveness.md))

Open: confirm FSEvents updates arrive inside the sandbox on a real install.

## M4: Jump to a session — In progress

Click a session row to bring its terminal tab to the front ([ADR 0007](adr/0007-jump-to-session.md)).

- Find the terminal by walking the process's parents, and the tab by its TTY (`/dev/ttysNNN`).
- iTerm2 and Terminal.app select the exact tab through AppleScript, after a one-time macOS permission prompt.
- Other terminals (Ghostty, Warp, VS Code, Cursor) are only brought to the front.
- Rows show an open button, with the name on its own line above the folder and the status, so long names aren't cut off.
- The list scrolls past six sessions, so the panel stays on screen.
- Answering a prompt from Tokometer is out of scope: it would need Claude Code's private peer channel and the `.key` tokens.

Open: confirm on a real install that the parent walk and `devname` work inside the sandbox, and that the prompt appears.
