# 0013: One clock for the panel, stopped while it's closed

- **Status:** Accepted
- **Date:** 2026-12-25

## Context

Countdowns and relative times in the panel change every 30 seconds. Each usage row, the session list, the warning and the footer had its own `TimelineView`, started when that view first appeared, so they were due a few milliseconds apart. That cost more than it should:

- `MenuBarExtra` keeps the panel loaded after it closes, so its clocks kept running. In a 5-minute recording of the installed app with the panel closed, redrawing it was 70% of the work.
- When two `TimelineView`s in a window are due about 20 to 150 ms apart, SwiftUI repeats layout in a loop until the second one fires. In an offscreen test, four ticks took anywhere from 8 to 18,741 layout passes, depending on how far apart the clocks had started.

## Decision

`UsagePanel` has the only `TimelineView` and passes `now` down to every view that shows a time. It's paused while the panel is closed. SwiftUI's `appearsActive` says whether it's open, so there's no state to keep: the panel's window is active only while it's on screen.

## Consequences

- Four ticks take four layout passes on either tab, and a closed panel redraws nothing.
- Opening the panel starts the clock with the current time, so no countdown is out of date.
- The same signal replaces the window notifications that reloaded the panel each time it opened.
- A view that shows a time should take `now` instead of adding a `TimelineView`.
- The saving is small in absolute terms: the closed panel used about 0.2 seconds of CPU time every 5 minutes.
