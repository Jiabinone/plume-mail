# RAG Window Parity (`1..=8760`) & Midnight-Safe Demo Seed Timestamps

## Problem & Motivation

Three concrete backend/CLI technical-debt items accumulated in `CLOSING_CLEANUP_QUEUE`:

1. **CLI/MCP vs. daemon `window_hours` clamp mismatch**: `plume-daemon`'s `handle_ai_ask_inbox` (`crates/plume-daemon/src/rpc/ai_briefing.rs`) accepts and clamps `window_hours` to `1..=8760` (1 year), whereas `plume ask` (`crates/plume-cli/src/agent_cmds.rs`) and MCP `plume_ask_inbox` (`crates/plume-cli/src/mcp/inbox_ops.rs`) still clamp `window_hours` to `1..=720` (30 days), silently truncating multi-month or annual RAG queries from CLI and AI agents.
2. **Late-night demo timestamp drift for `--view follow_up`**: `work:INBOX:211` in `crates/plume-daemon/src/demo/messages_extra.rs` uses `now + 3 * 3600`, which crosses local midnight whenever the demo daemon is seeded after 21:00 local time and shifts the item from "Due Today" into "Upcoming".
3. **Late-night demo timestamp drift for `--view snoozed`**: `gmail:INBOX:113` (`now + 2 * 3600`) and the "Tomorrow" snoozed item (`now + 26 * 3600`) in `crates/plume-daemon/src/demo/messages_extra.rs` shift buckets when seeded between 22:00 and 23:59 local time, breaking deterministic demo & visual QA runs at night.

## Goals

- Align `plume ask` and MCP `plume_ask_inbox` `window_hours` clamping and schema metadata with `plume-daemon`'s `1..=8760` range (while leaving `daily_briefing`'s `1..=720` untouched).
- Introduce a pure, `#![forbid(unsafe_code)]`, `time`-crate-based calendar-day helper module `crates/plume-daemon/src/demo/clock.rs` so `--demo` "Today" and "Tomorrow" follow-up and snooze timestamps stay deterministically inside their intended local-day buckets at any hour of the day (00:00–23:59).
- Add targeted unit tests covering both `window_hours` clamping (`1..=8760`) and midnight-boundary demo timestamp calculation.

## Design

### 1. CLI & MCP `window_hours` Parity (`crates/plume-cli`)

- `crates/plume-cli/src/agent_cmds.rs`:
  - Update `const MAX_ASK_WINDOW_HOURS: u32 = 8760;` (was `720`).
- `crates/plume-cli/src/mcp/inbox_ops.rs`:
  - Update `const MAX_ASK_WINDOW_HOURS: u64 = 8760;` (was `720`).
  - Update the `plume_ask_inbox` tool JSON schema `"maximum": 8760` and description `"Optional lookback window in hours (clamped to 1..=8760)."`
- Update unit tests in `crates/plume-cli/src/agent_cmds_tests.rs` and `crates/plume-cli/src/mcp/inbox_ops_tests.rs`:
  - Verify values within `721..=8760` (e.g. `2000`) pass through unchanged.
  - Verify values above `8760` (e.g. `10_000` / `20_000`) clamp to `8760`, and `0` clamps to `1`.

### 2. Midnight-Safe Demo Seed Clock Helpers (`crates/plume-daemon`)

- Add `crates/plume-daemon/src/demo/clock.rs` (registered via `mod clock;` in `crates/plume-daemon/src/demo/mod.rs`), using the workspace `time` crate (`time::OffsetDateTime`, `time::UtcOffset`, `time::Time`, `time::Duration`) with `#![forbid(unsafe_code)]`:
  - `pub(super) fn local_offset_or_utc() -> UtcOffset`: resolves `UtcOffset::current_local_offset().unwrap_or(UtcOffset::UTC)`.
  - `pub(super) fn same_day_future_ts(now: i64, offset: UtcOffset, desired_offset_secs: i64) -> i64`:
    - Computes the local calendar date of `now` at `offset`, and `end_of_today_ts` (`23:59:59` local time on that date).
    - Returns `(now + desired_offset_secs).min(end_of_today_ts).max(now.min(end_of_today_ts))` so that:
      - Earlier in the day, `now + desired_offset_secs` is preserved exactly.
      - Late at night (e.g. 21:30 or 23:45), the timestamp is clamped before local midnight (`23:59:59`), staying strictly on the same local calendar day as `now` and `>= now`.
  - `pub(super) fn next_day_at_hour_ts(now: i64, offset: UtcOffset, hour: u8) -> i64`:
    - Computes `(local_date + 1 day)` at `hour:00:00` in `offset` (fallback `now + 24 * 3600` if date arithmetic fails), guaranteeing the timestamp always falls on the next local calendar day ("Tomorrow") regardless of seeding time.
- Update `crates/plume-daemon/src/demo/messages_extra.rs`:
  - Resolve `let offset = super::clock::local_offset_or_utc();` once at the top of `build_secondary_demo_messages(now)`.
  - `work:INBOX:211`: `follow_up_at_ts: Some(super::clock::same_day_future_ts(now, offset, 3 * 3600))`.
  - `gmail:INBOX:113`: `snooze_until_ts: Some(super::clock::same_day_future_ts(now, offset, 2 * 3600))`.
  - Tomorrow snoozed message (currently `now + 26 * 3600`): `snooze_until_ts: Some(super::clock::next_day_at_hour_ts(now, offset, 10))`.
- Add `#[cfg(test)] mod tests` in `crates/plume-daemon/src/demo/clock.rs`:
  - Test `same_day_future_ts` at 09:00, 21:30, 22:30, and 23:59:30 local time (with both UTC and `+08:00` offsets), asserting the resulting timestamp has the exact same local calendar date as `now` and is `>= now`.
  - Test `next_day_at_hour_ts` at 00:05, 12:00, and 23:55 local time, asserting the resulting timestamp is strictly on `local_date + 1 day` at 10:00 local time.

## Verification & Acceptance Criteria

- `cargo clippy -p plume-cli -p plume-daemon --all-targets -- -D warnings` passes with zero warnings.
- `cargo test -p plume-cli agent_cmds_tests` and `cargo test -p plume-cli inbox_ops_tests` pass.
- `cargo test -p plume-daemon demo::clock` passes.
- `bash scripts/check-file-lines.sh` passes with all modified/added files well under 800 lines.
