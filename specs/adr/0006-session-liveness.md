# 0006: Check a session is alive by process start time

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

A crashed session leaves its `<pid>.json` behind, and macOS can reuse its process ID. `kill(pid, 0)` only says whether *some* process has that ID. FSEvents doesn't fire when a process dies.

## Decision

Treat a session as live only if `sysctl(KERN_PROC_PID)` finds the process and its start time is within 2 seconds of the file's `procStart`. `procStart` records whole seconds, hence the tolerance. Re-check every 30 seconds and on wake. If `sysctl` fails, assume the session is alive rather than hide it.

## Consequences

- A probe app with the same entitlements confirmed `sysctl` works inside the sandbox. `kill` returns `EPERM` for live processes there, so it can't be used anyway.
- An ended session can stay listed for up to 30 seconds.
