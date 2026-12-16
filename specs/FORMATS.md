# Claude Code file formats

Neither file is a public API. Both were observed on Claude Code 2.1.346 in December 2026. Tokometer decodes each field on its own, so one unexpected field drops only that field.

## `~/.claude.json` → `cachedUsageUtilization`

Since 2.1.348 at least, Claude Code saves this only when `/usage` runs, so Tokometer runs `claude -p /usage` to refresh it ([ADR 0008](adr/0008-refresh-with-claude.md)). The rest of the file changes far more often, so its modification time says nothing about the usage in it.

| Field | Meaning |
|---|---|
| `fetchedAtMs` | When Claude Code fetched the numbers, in milliseconds since 1970 |
| `utilization.limits[]` | Current format. Each entry has `kind` (`session`, `weekly_all`, …), `group` (`session` or `weekly`), `percent`, `percent_precise`, `resets_at`, and `scope` |
| `limits[].scope.model.display_name` | The model a limit applies to, such as `Fable`. `null` for limits covering all models |
| `utilization.five_hour`, `seven_day`, `seven_day_opus`, `seven_day_sonnet` | Older format, used only when `limits` is empty. Each has `utilization`, `utilization_precise`, `resets_at` |
| `utilization.meter` | `warning` and `critical` percentages for bar colors |

`resets_at` is ISO 8601 with a variable number of fractional digits, which Tokometer strips before parsing. Its fraction varies slightly between fetches.

Windows are 5 hours for `session` and 7 days for `weekly`. The start of a window is never reported; see [ADR 0003](adr/0003-pace-marker.md).

### Spending

Not yet seen with real values. The shapes come from ClaudeUsageBar's parser.

| Field | Meaning |
|---|---|
| `utilization.iguana_necktie` | Credit allowance: `limit_dollars`, `used_dollars` in whole dollars, `resets_at` |
| `utilization.extra_usage` | Extra usage: `is_enabled`, `monthly_limit` and `used_credits` in minor units (cents), `currency`, `decimal_places` |

## `~/.claude/sessions/<pid>.json`

One file per running session, kept up to date while it runs. The same folder holds `<pid>.<hash>.key` files with session tokens. Tokometer never opens those.

| Field | Meaning |
|---|---|
| `pid` | The `claude` process. A file without one isn't a session |
| `sessionId`, `name`, `cwd` | Session ID, title, and the folder it was started in |
| `status` | `busy` (working), `waiting` (needs the user), `shell` (idle at the prompt). Other values are shown as written |
| `waitingFor` | Only while `waiting`. Seen: `input needed` |
| `statusUpdatedAt`, `startedAt` | Milliseconds since 1970 |
| `procStart` | The process start time in UTC, as `Mon Dec 14 08:20:30 2026`. Days below 10 may be space-padded |

A crashed session leaves its file behind; see [ADR 0006](adr/0006-session-liveness.md).
