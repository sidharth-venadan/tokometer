# 0007: Jump to a session's tab with Apple Events

- **Status:** Accepted. The sandbox exception it adds went with the sandbox in [0008](0008-refresh-with-claude.md).
- **Date:** 2026-12-14

## Context

Clicking a session in the Sessions tab should bring you to it. The session file has the `claude` process ID but nothing about the terminal. Two levels were considered:

1. **Bring the terminal app to the front.** Walk the process's parents with `sysctl(KERN_PROC_PID)` to the first regular app and activate it. Needs no new permission, but lands on whichever window of that app was last used.
2. **Select the exact tab.** Also read the process's TTY (`kp_eproc.e_tdev`) and ask the terminal over AppleScript for the tab with that TTY. iTerm2 and Terminal both expose `tty` on their sessions and tabs.

## Decision

Do both: select the tab in iTerm2 and Terminal, and only bring other terminals to the front. Add to the sandbox:

- `com.apple.security.temporary-exception.apple-events` for `com.googlecode.iterm2` and `com.apple.Terminal` only
- `com.apple.security.automation.apple-events`, which the hardened runtime needs to send any Apple Event
- `NSAppleEventsUsageDescription` in Info.plist for the permission prompt

## Consequences

- macOS asks once per terminal app the first time you click a session in it. If you deny it, the app still comes to the front.
- Apps signed ad hoc (`make install`) are tracked by their code hash, so the prompt may come back after a rebuild.
- The script runs in `/usr/bin/osascript` off the main thread, not in `NSAppleScript`, which only runs on the main thread and froze the menu while a busy terminal answered. macOS still asks on Tokometer's behalf, as the app that started it. The terminal comes to the front once the script finishes, or after 60 seconds.
- Only the kernel's own TTY path goes into the script, and it is checked against `/dev/tty[a-z0-9]+` first.
- If the TTY can't be named with `devname` inside the sandbox, `/dev/ttysNNN` is built from the device number.
- Sessions with no app above them, such as those inside tmux or over SSH, can't be reached. The click just beeps.
- Supersedes the last consequence of [0002](0002-app-sandbox.md).
