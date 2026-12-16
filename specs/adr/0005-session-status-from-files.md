# 0005: Read session status from `~/.claude/sessions/`, not hooks

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

The Sessions tab needs every running Claude Code session and whether it needs the user. Two sources were considered:

1. **Hooks** (`PermissionRequest`, `Notification`, `Stop`, …) running a script that writes state for Tokometer. Documented, but needs an edit to the user's `settings.json`, which the sandbox can't make.
2. **Claude Code's own session files**, one `<pid>.json` per session with a `status` field.

Triggering an approval prompt in a live session showed `status` changing to `waiting` with `waitingFor: "input needed"`.

## Decision

Read the session files. No hooks and no setup.

## Consequences

- Works as soon as the app is installed.
- Needs read access to `~/.claude/sessions/`. That was a sandbox exception in [0002](0002-app-sandbox.md); since [0008](0008-refresh-with-claude.md) left the sandbox, only the code keeps the reads to `.json` files.
- Any `waiting` status counts as needing the user, whatever the reason, because only `input needed` has been seen.
- The format isn't public ([FORMATS.md](../FORMATS.md)). If it changes, hooks are the fallback.
- Changes are picked up with FSEvents, using per-file events, so files rewritten in place are caught.
