# 0002: Run in the App Sandbox with no network access

- **Status:** Superseded by [0008](0008-refresh-with-claude.md)
- **Date:** 2026-12-14

## Context

Tokometer reads files that sit next to sensitive ones in `~/.claude`. Users should be able to trust it without reading the code.

## Decision

Sandbox the app with no network entitlement and read-only access to two paths only:

- `~/.claude.json`, for usage
- `~/.claude/sessions/`, for running sessions (added in M3)

## Consequences

- The sandbox, not the code, guarantees nothing is sent anywhere.
- macOS can't narrow a folder exception to some file types, so `~/.claude/sessions/` also exposes the `.key` token files there. The code never opens them, and the README says so.
- `FileManager.homeDirectoryForCurrentUser` returns the app's container, so the real home folder comes from `getpwuid`.
- The sandbox won't follow a symlinked `~/.claude.json`; the app reports that case.
- Jumping to a terminal tab (M4) adds an Apple Events exception for iTerm2 and Terminal only; see [0007](0007-jump-to-session.md).
