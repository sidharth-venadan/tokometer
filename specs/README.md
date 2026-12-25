# Specs

Design records for Tokometer. The code says *what* it does; these files say *why*.

- [MILESTONES.md](MILESTONES.md): what has shipped and what's planned
- [FORMATS.md](FORMATS.md): the undocumented Claude Code files Tokometer reads
- [adr/](adr/): Architecture Decision Records, one per decision

## ADRs

| # | Decision | Status |
|---|---|---|
| [0001](adr/0001-read-local-cache.md) | Read Claude Code's local cache instead of the claude.ai API | Accepted |
| [0002](adr/0002-app-sandbox.md) | Run in the App Sandbox with no network access | Superseded by 0008 |
| [0003](adr/0003-pace-marker.md) | Derive the pace marker from the reset time and a fixed window | Accepted |
| [0004](adr/0004-no-usage-alerts.md) | No usage alerts | Accepted |
| [0005](adr/0005-session-status-from-files.md) | Read session status from `~/.claude/sessions/`, not hooks | Accepted |
| [0006](adr/0006-session-liveness.md) | Check a session is alive by process start time | Accepted |
| [0007](adr/0007-jump-to-session.md) | Jump to a session's tab with Apple Events | Accepted; sandbox exception superseded by 0008 |
| [0008](adr/0008-refresh-with-claude.md) | Refresh usage by running `claude -p /usage`, outside the sandbox | Accepted |
| [0009](adr/0009-waiting-notifications.md) | Notify when a session starts waiting, opt-in | Accepted |
| [0010](adr/0010-unnotarized-releases.md) | Release an ad-hoc signed disk image, not notarized | Accepted |
| [0011](adr/0011-watch-a-session.md) | Watch a session with a bell, until turned off | Accepted |
| [0012](adr/0012-hide-live-updates.md) | Hide Live updates from the panel | Accepted |
| [0013](adr/0013-load-panel-while-open.md) | Load the panel only while it's open, with one clock | Accepted |

To add one, copy the shape of an existing ADR, take the next number and add it to this table. An ADR that's replaced stays, marked *Superseded by NNNN*.
