# 0001: Read Claude Code's local cache instead of the claude.ai API

- **Status:** Accepted; its network consequence is superseded by [0008](0008-refresh-with-claude.md)
- **Date:** 2026-12-14

## Context

Plan usage is available from claude.ai's private usage endpoint, which needs a browser session cookie. Claude Code also caches the same payload in `~/.claude.json` while it runs. ClaudeUsageBar, a similar app, uses the endpoint with a cookie the user pastes in from DevTools.

## Decision

Read only the local cache. Never ask for a login, cookie or token.

## Consequences

- No credentials to store and no network access, which lets the app run in a strict sandbox ([0002](0002-app-sandbox.md)).
- Numbers are only as fresh as Claude Code's last save. The panel shows when that was and warns after 10 minutes.
- Nothing shows until Claude Code has run once with a subscription.
- The cache format isn't public and may change ([FORMATS.md](../FORMATS.md)).
