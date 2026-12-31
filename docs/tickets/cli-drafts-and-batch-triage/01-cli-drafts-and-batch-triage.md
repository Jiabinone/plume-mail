# Ticket: cli-drafts-and-batch-triage-01

- **Spec**: `docs/specs/cli-drafts-and-batch-triage.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **UI QA Views**: `[]`

## Owned Paths (Strictly Isolated)
- `crates/plume-cli/src/batch_and_drafts.rs` (new)
- `crates/plume-cli/src/batch_and_drafts_tests.rs` (new)
- `crates/plume-cli/src/commands.rs` (add subcommands/flags, stays ≤ 750 lines)
- `crates/plume-cli/src/lib.rs` (wire module & dispatch, stays ≤ 310 lines)

## Implementation Steps
1. **Time Spec Parser & Command Types (`batch_and_drafts.rs`)**
   - Implement pure deterministic `parse_time_spec(raw: &str, now_ts: i64) -> Result<i64, String>` supporting relative durations (`30m`, `2h`, `1h30m`, `3d`, `1w`), RFC 3339 / ISO-8601 timestamps, and natural presets (`tonight`, `tomorrow`, `tomorrow 9am`, `next week`, `今晚`, `明天`, `下周`).
   - Define `DraftsAction` (`List`, `Save`), `BatchAction` (`Archive`, `MarkRead`, `MarkUnread`, `Star`, `Unstar`, `Delete`, `Move`, `Label`), and `BatchArgs`.
2. **RPC Execution & Safety Guards (`batch_and_drafts.rs`)**
   - Implement `run_drafts` calling `messages.list` (`SmartFolder::Drafts`) and `drafts.save` (never `send.enqueue`).
   - Implement `run_batch` with mutually exclusive target validation (`--query` / `--smart` / `--ids`), hard limit cap (`<= 200`), `--dry-run` preview, mandatory `--yes` guard for `delete`, and both `--json` and concise human output.
3. **CLI Wiring (`commands.rs`, `lib.rs`)**
   - Wire `CliCommand::Drafts`, `CliCommand::Batch`, and optional `--in` / `--until` (for `Snooze`) and `--in` / `--at` (for `Followup`) while preserving 100% backward compatibility with `--until-ts` and `--at-ts`.
4. **Tests (`batch_and_drafts_tests.rs`)**
   - Write comprehensive unit tests and mock-RPC integration tests covering time parsing edge cases, drafts list/save, batch dry-run, delete `--yes` guard, limit capping, and CLI argument parsing.
5. **Verification**
   - Run `bash scripts/check-file-lines.sh`.
   - Run `cargo clippy --workspace --all-targets -- -D warnings`.
   - Run `cargo test -p plume-cli`.
