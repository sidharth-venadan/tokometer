# 0008: Refresh usage by running `claude -p /usage`, outside the sandbox

- **Status:** Accepted
- **Date:** 2026-12-16

## Context

Claude Code 2.1.348 saves `cachedUsageUtilization` to `~/.claude.json` only when `/usage` runs, not during ordinary sessions. The rest of the file is rewritten all the time, so the file looked fresh while the usage in it was two days old. Re-reading the file, which is all Refresh did, could never bring newer numbers.

Running `claude -p /usage` makes Claude Code fetch and save the numbers. It takes about 1.5 seconds and doesn't call the model. Options considered:

1. **Keep reading only.** Tell the user to run `/usage` when numbers are old. Keeps the sandbox, but Tokometer stops being a meter you can glance at.
2. **Run `claude` from a sandboxed app.** A child process inherits the sandbox, and `claude` needs the network, the user's keychain login and write access to `~/.claude/`. Granting all that leaves little of the sandbox.
3. **Leave the sandbox and run `claude -p /usage`.** Credentials stay with Claude Code; Tokometer still never reads a token or opens a connection itself.

## Decision

Option 3. Remove the App Sandbox and run:

```
claude -p /usage --no-session-persistence --strict-mcp-config --settings '{"disableAllHooks":true}'
```

from the home folder, with stdin, stdout and stderr closed and a 30-second timeout, after which it gets SIGTERM and, 2 seconds later, SIGKILL. The flags keep the run out of the transcript history, and stop it from starting the user's MCP servers or hooks.

- It runs at launch, when the Usage tab opens, 10 seconds after a wake so the network is back, and on each live update ([0012](0012-hide-live-updates.md)), but only when the saved numbers are over 5 minutes old and the last attempt was also over 5 minutes ago. Refresh always runs it. Opening the panel on Sessions only re-reads the file: a run takes about half a second of CPU time and 165 MB of memory, too much for a look at the sessions.
- The run still writes a session file for about a second (seen on 2.1.352), named after the home folder. The Sessions tab skips any session whose process descends from Tokometer, so the user's own `claude -p` runs stay listed.
- `claude` is looked for in `~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin` and `/usr/local/bin`, then with `command -v claude` in the user's login shell. The path found is kept until it stops being executable, so the shell isn't started on every refresh.

## Consequences

- Supersedes [0002](0002-app-sandbox.md) and the "no network access" consequence of [0001](0001-read-local-cache.md). Tokometer still only reads the cache and the session files; Claude Code makes the request.
- Nothing enforces the file limits any more: the code alone keeps Tokometer away from the `.key` files and everything else in `~/.claude`.
- Whatever `claude` Tokometer finds, and the login shell it asks, runs with Tokometer's Automation permission for iTerm2 and Terminal, since macOS counts a child process as its parent app. A program that can replace `claude` in a folder the user owns, such as `~/.local/bin`, could use that permission. It could already change the shell startup files a terminal runs, so this adds little; the README says it plainly.
- The Apple Events exception for iTerm2 and Terminal ([0007](0007-jump-to-session.md)) goes with the sandbox. Only `com.apple.security.automation.apple-events` remains, which the hardened runtime needs; macOS still asks per app.
- A symlinked `~/.claude.json` is now followed, so the "Can't Follow a Symlink" error is gone.
- Each run counts as a Claude Code start: it may show in Claude Code's own stats, and `~/.claude/projects/-Users-<name>` may appear for the home folder.
- If Claude Code changes the flags or stops saving on `/usage`, refreshing fails and the panel says so.
