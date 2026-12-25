# 0013: Load the panel only while it's open, with one clock

- **Status:** Accepted
- **Date:** 2026-12-25

## Context

`MenuBarExtra` keeps the panel loaded after it closes. Countdowns and relative times in it change every 30 seconds, and each usage row, the session list, the warning and the footer had its own `TimelineView`. That cost more than it should:

- The closed panel's clocks kept running. In a 5-minute recording of the installed app with the panel closed, redrawing it was 70% of the work.
- The closed panel also redrew itself each time a session changed. Pausing its clocks doesn't stop that.
- The clocks started when their views first appeared, so they were due a few milliseconds apart. When two `TimelineView`s in a window are due about 20 to 150 ms apart, SwiftUI repeats layout in a loop until the second one fires. In an offscreen test, four ticks took anywhere from 8 to 18,741 layout passes.

## Decision

`UsagePanel` loads its contents only while it's open. It has the only `TimelineView`, and passes `now` down to every view that shows a time.

Either of two signals means it's open: SwiftUI's `appearsActive`, or `onAppear` without an `onDisappear` since. `appearsActive` alone isn't enough: a panel that's still on screen stops being active when another window takes the keyboard, and it would go blank.

## Consequences

- A closed panel draws nothing. In a side-by-side test, a session change with the panel closed took 3.5 ms of CPU time instead of 10.1.
- Four ticks take four layout passes on either tab.
- Opening the panel starts the clock with the current time, so no countdown is out of date.
- Opening it takes about 15 to 20 ms longer, because its contents are built again.
- Views in the panel lose their `@State` when it closes. State that should last belongs in `UsagePanel` or a store.
- `appearsActive` also replaces the window notifications that reloaded the panel each time it opened. On the first open after launch, they came before the panel was listening, so it didn't reload.
- A view that shows a time should take `now` instead of adding a `TimelineView`.
- The saving is small in absolute terms: the closed panel used about 0.2 seconds of CPU time every 5 minutes.
