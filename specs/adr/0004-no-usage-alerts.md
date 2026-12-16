# 0004: No usage alerts

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

During M2, notifications were built for when a limit passed 25%, 50%, 75% and 90%, once per level per window. They needed notification permission and a check of the cache every minute.

## Decision

Remove them. They weren't kept.

## Consequences

- No notification permission, and no background reads unless Live updates is on. Session notifications later brought the permission back, only when that setting is turned on ([0009](0009-waiting-notifications.md)).
- If alerts come back, start from the design above: track the highest level announced per limit, reset it when the reset time moves by more than an hour, and record the levels already passed when alerts are first turned on, so no backlog of alerts fires at once.
