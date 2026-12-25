# 0012: Hide Live updates from the panel

- **Status:** Accepted
- **Date:** 2026-12-20

## Context

Live updates re-read the usage every minute and ran `claude -p /usage` every 5 minutes, so the menu bar stayed current with the panel closed: up to 288 runs a day. Tokometer's main use is following sessions and being notified about them, which needs no polling ([0005](0005-session-status-from-files.md), [0009](0009-waiting-notifications.md)). Claude Code's status line gets the same limits as a documented field, but only after each user turns on a status line in their settings, and only one status line can be set, so it was ruled out.

## Decision

Remove the Live updates toggle from the panel. Keep the code: the setting is still read at launch from the `liveUpdates` default, so it can be turned on with:

```sh
defaults write io.pixel.tokometer liveUpdates -bool true
```

## Consequences

- Usage updates when the Usage tab opens, at launch and after a wake, and on Refresh. The menu bar meter can be a few hours old until then.
- Fewer runs of `claude`, and fewer writes to `~/.claude.json` while the user's own sessions are writing it too.
- If users ask for a live meter, bring the toggle back in `UsagePanel`; nothing else needs to change.
- The README no longer mentions it.
