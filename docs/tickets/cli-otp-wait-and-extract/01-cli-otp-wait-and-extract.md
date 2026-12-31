# Ticket: `cli-otp-wait-and-extract-01` — CLI OTP 2.0 Extraction, Filtering & Live Wait

## Goal
Upgrade `plume otp` from a bare `otp.list` dump into a script-friendly, real-time OTP extraction and wait command per [docs/specs/cli-otp-wait-and-extract.md](file:///docs/specs/cli-otp-wait-and-extract.md).

## Owned Paths (Strict)
- `crates/plume-cli/src/otp_cmd.rs` (new)
- `crates/plume-cli/src/otp_cmd_tests.rs` (new)
- `crates/plume-cli/src/commands.rs` (edit, minimal <= 10 lines)
- `crates/plume-cli/src/lib.rs` (edit, minimal <= 12 lines)
- `docs/specs/cli-otp-wait-and-extract.md` (already planned)
- `docs/tickets/cli-otp-wait-and-extract/01-cli-otp-wait-and-extract.md` (this ticket)

## Implementation Checklist
1. **CLI Args & Dispatch (`commands.rs`, `lib.rs`)**:
   - Define `OtpCommandArgs` in `otp_cmd.rs` and wire `CliCommand::Otp(OtpCommandArgs)` in `commands.rs` (keeping `commands.rs` < 770 lines).
   - Register `pub mod otp_cmd;`, `#[cfg(test)] mod otp_cmd_tests;`, `pub use otp_cmd::OtpCommandArgs;`, and dispatch `CliCommand::Otp(opts) => return otp_cmd::run_otp(&args, opts).await;` in `lib.rs`.
2. **Core OTP Logic (`otp_cmd.rs`)**:
   - Parse `otp.list` RPC response records (`code`, `service`, `sender`, `subject`, `message_id`, `received_at_ts` / `date_ts`).
   - Implement case-insensitive `--service` matching, `--max-age` filtering, newest-first sorting, `--limit`, `--latest`, and `--raw` output.
   - Implement safe clipboard writing (`pbcopy` on macOS without shell invocation) behind a testable helper.
   - Implement `--wait` / `--fresh-only` / `--timeout` mode listening for daemon `otp_detected` events and returning exit code `124` on timeout.
3. **Unit Tests (`otp_cmd_tests.rs`)**:
   - Cover Clap argument parsing, service/age filtering, newest sorting, `--raw` & `--json` formatting, `otp_detected` event extraction, NotFound / Timeout codes, and mock clipboard injection.

## Acceptance Criteria
- `bash scripts/check-file-lines.sh` passes with 0 violations.
- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with 0 warnings.
- `cargo test -p plume-cli` passes 100% (including all new `otp_cmd_tests` and existing `plume-cli` tests).
- Zero modifications to `crates/plume-cli/src/mcp/*`.
