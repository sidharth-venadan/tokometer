# 0003: Derive the pace marker from the reset time and a fixed window

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

A tick showing where usage would be at an even pace tells you whether you're using a limit faster than it refills. Claude Code reports when a window resets, but not when it started.

## Decision

Window lengths are fixed: 5 hours for `session` and 7 days for `weekly`. So the start is `resetsAt − window`, and the pace is the share of the window elapsed. Windows are flat seconds, not calendar days, because `resetsAt` is an absolute instant, which keeps the result right across daylight saving changes.

Draw no tick when the result would mislead: no reset time or window length, a reset already due, or a clock before the window's start.

## Consequences

- Exact, not estimated, as long as the window lengths hold.
- Limits whose window length isn't known get no tick.
- Idea credited to ClaudeUsageBar (MIT) in the README. The code is Tokometer's own.
