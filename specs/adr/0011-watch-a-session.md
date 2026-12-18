# 0011: Watch a session with a bell, until turned off

- **Status:** Accepted
- **Date:** 2026-12-18

## Context

The setting from [0009](0009-waiting-notifications.md) covers every session, and only when a session starts waiting. A long task that ends without a prompt says nothing, so you have to keep checking the panel. Notifying every time any session finishes would be too much, so the choice belongs on the session.

## Decision

Each row in the Sessions tab gets a bell button. While it's on, `SessionNotifier` posts a notification when that session goes from `working` to `idle` ("Finished"), or starts waiting.

- The bell stays on through later tasks and goes away with the session. Watched IDs are kept in memory only, since a session ID doesn't outlive its process.
- Waiting notifications go out for a watched session even with the global setting off. A session that's both watched and covered by the setting gets one notification, not two.
- It uses the same identifier and content as [0009](0009-waiting-notifications.md), so a finish replaces an earlier prompt, and clicking it jumps to the session.
- A "Finished" notification is removed when that session starts working again.
- Turning on the first bell asks for notification permission if the setting hasn't already. If it's denied, a watched bell shows `bell.slash.fill`, and its tooltip says how to allow notifications.
- The bell sits over the row instead of inside its button, in a space set aside next to the open icon, so clicking it doesn't also jump to the terminal.

## Consequences

- No new reads or timers: it uses the same comparison between reads as 0009.
- Only `working` → `idle` counts as finished. A session that ends while working, or moves from waiting to idle (a prompt turned down), sends nothing.
- Bells reset when Tokometer quits.
- Turning off the global setting doesn't clear delivered notifications while any bell is on.
