# Ticket 01: RAG Window Parity (`1..=8760`) & Midnight-Safe Demo Seed Timestamps

- **ID**: `rag-window-parity-and-demo-clock-hardening-01`
- **Spec**: `docs/specs/rag-window-parity-and-demo-clock-hardening.md`
- **Complexity**: `standard`
- **Cleanup Targets**: `CLOSING_CLEANUP_QUEUE` items `[7]`, `[10]`, `[18]`
- **Owned Paths**:
  - `crates/plume-cli/src/agent_cmds.rs`
  - `crates/plume-cli/src/agent_cmds_tests.rs`
  - `crates/plume-cli/src/mcp/inbox_ops.rs`
  - `crates/plume-cli/src/mcp/inbox_ops_tests.rs`
  - `crates/plume-daemon/src/demo/clock.rs`
  - `crates/plume-daemon/src/demo/messages_extra.rs`
  - `crates/plume-daemon/src/demo/mod.rs`
  - `docs/specs/rag-window-parity-and-demo-clock-hardening.md`
  - `docs/tickets/rag-window-parity-and-demo-clock-hardening/01-rag-window-parity-and-demo-clock-hardening.md`

## Implementation Checklist

1. **CLI & MCP `window_hours` parity (`1..=8760`)**:
   - In `crates/plume-cli/src/agent_cmds.rs`, raise `MAX_ASK_WINDOW_HOURS` from `720` to `8760`.
   - In `crates/plume-cli/src/mcp/inbox_ops.rs`, raise `MAX_ASK_WINDOW_HOURS` from `720` to `8760` and update `plume_ask_inbox` schema `maximum` and description to `1..=8760`.
   - Update clamping tests in `crates/plume-cli/src/agent_cmds_tests.rs` and `crates/plume-cli/src/mcp/inbox_ops_tests.rs` to verify passthrough for `2000`, upper clamp at `8760` (e.g. `10_000 -> 8760`), and lower clamp at `1` (`0 -> 1`).
   - Do **not** modify `crates/plume-cli/src/mcp/workflows.rs` (`daily_briefing` intentionally remains `1..=720`) or `crates/plume-cli/src/lib.rs`.
2. **Midnight-safe demo timestamps**:
   - Create `crates/plume-daemon/src/demo/clock.rs` with `local_offset_or_utc()`, `same_day_future_ts(now, offset, desired_offset_secs)`, and `next_day_at_hour_ts(now, offset, hour)` using the existing `time` crate (`#![forbid(unsafe_code)]`).
   - Register `mod clock;` in `crates/plume-daemon/src/demo/mod.rs`.
   - Update `work:INBOX:211` (`follow_up_at_ts`), `gmail:INBOX:113` (`snooze_until_ts`), and the Tomorrow snoozed fixture (`now + 26 * 3600`) in `crates/plume-daemon/src/demo/messages_extra.rs` to use `clock::same_day_future_ts` and `clock::next_day_at_hour_ts`.
   - Add unit tests in `crates/plume-daemon/src/demo/clock.rs` verifying morning, late-evening (21:30 / 22:30), and near-midnight (23:55 / 23:59:30) determinism across UTC and non-UTC (`+08:00`) offsets.

## Verification

- `cargo clippy -p plume-cli -p plume-daemon --all-targets -- -D warnings`
- `cargo test -p plume-cli agent_cmds_tests && cargo test -p plume-cli inbox_ops_tests`
- `cargo test -p plume-daemon demo::clock`
- `bash scripts/check-file-lines.sh`
