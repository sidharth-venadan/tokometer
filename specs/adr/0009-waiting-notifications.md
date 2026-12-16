# 0009: Notify when a session starts waiting, opt-in

- **Status:** Accepted
- **Date:** 2026-12-16

## Context

The menu bar badge shows when a session is waiting for you, but only if you look at it. A notification would tell you straight away. Usage alerts were dropped in [0004](0004-no-usage-alerts.md) because they needed notification permission and a check every minute. Session status doesn't need the extra check: FSEvents already reports changes as they happen, whether or not the panel is open ([0005](0005-session-status-from-files.md)).

## Decision

Post a notification through `UNUserNotificationCenter` when a session changes to `waiting`, behind a setting that is off by default.

- Compare each read with the one before it. Only a session that wasn't waiting before sends a notification, and the first read after launch sends none.
- The title is the session's name (or its folder when it has no name), the subtitle its folder, and the body why it's waiting.
- Each notification is keyed by session ID, so a new prompt replaces the last one, and it's removed once the session stops waiting or ends.
- Clicking it calls `TerminalFocus.focus`, the same as clicking the row ([0007](0007-jump-to-session.md)).
- Banners show even while the panel is open.

## Consequences

- Notification permission is asked for only when the setting is turned on. If it's denied, the panel says so under the setting; this is checked again each time the panel opens.
- No new reads or timers.
- The session name, folder and waiting reason come from files any local process can write, so control characters and text-direction overrides are dropped when they're read, and each is cut to 100 characters in a notification.
- There's no check for whether you're already looking at that tab, so a prompt in the tab you're using still sends a notification.
- The notification center needs an app bundle, so the notifier leaves it alone when there is none, as in `swift test`.
- Confirmed on a real install (signed ad hoc by `make install`): the permission prompt appears when the setting is turned on, notifications arrive, and clicking one selects the session's tab.
