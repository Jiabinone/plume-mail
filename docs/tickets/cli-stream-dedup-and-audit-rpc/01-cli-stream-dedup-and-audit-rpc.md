# Ticket 01: CLI Event Stream Deduplication & `plume audit` Batch Security RPC

## Scope & Owned Paths
- `crates/plume-cli/src/lib.rs`
- `crates/plume-cli/src/event_stream.rs` (new)
- `crates/plume-cli/src/watch.rs`
- `crates/plume-cli/src/otp_cmd.rs`
- `crates/plume-cli/src/audit.rs`
- `crates/plume-cli/src/audit_rpc.rs` (new)
- `crates/plume-cli/src/audit_tests.rs`
- `docs/specs/cli-stream-dedup-and-audit-rpc.md`
- `docs/tickets/cli-stream-dedup-and-audit-rpc/01-cli-stream-dedup-and-audit-rpc.md`

> Strict boundary: do NOT modify `crates/plume-cli/src/mcp/*`, `watch_tests.rs`, or `otp_cmd_tests.rs`.

## Tasks
1. **Create `crates/plume-cli/src/event_stream.rs`** (`#![forbid(unsafe_code)]`):
   - Consolidate `EventStream` (Unix socket `events.subscribe` + HTTP `/events` SSE), `SseDecoder`, and `check_subscribe_ack` from `watch.rs` and `otp_cmd.rs`.
   - Include unit tests inside `event_stream.rs` (or `#[cfg(test)] mod tests`) covering SSE chunk boundaries, CRLF/LF handling, max-size limit errors, and `check_subscribe_ack` success/error/non-matching IDs.
2. **Wire `event_stream` in `lib.rs`, `watch.rs`, and `otp_cmd.rs`**:
   - Declare `pub(crate) mod event_stream;` in `crates/plume-cli/src/lib.rs`.
   - Replace `FrameSource` / duplicate `SseDecoder` / `check_subscribe_ack` in `watch.rs` with `crate::event_stream::{EventStream, SseDecoder, check_subscribe_ack}` (preserve any visibility required by `watch_tests.rs`).
   - Replace `OtpEventStream` / duplicate `SseDecoder` / `check_subscribe_ack` in `otp_cmd.rs` with `crate::event_stream::{EventStream, check_subscribe_ack}`.
   - Confirm both `watch.rs` and `otp_cmd.rs` drop cleanly below 650 lines.
3. **Create `crates/plume-cli/src/audit_rpc.rs` & wire `audit.rs`**:
   - Declare `mod audit_rpc;` in `crates/plume-cli/src/lib.rs` (or submodule under `audit.rs`).
   - In `run_audit_with_io`, call `security.audit_inbox` with `SecurityAuditInboxParams { account_id, limit: Some(clamped_limit), max_findings: Some(100) }`.
   - Map daemon `SecurityAuditReport` findings (including SPF/DKIM/DMARC auth failures, display-name spoofing, suspicious links, punycode, domain policy hits) into CLI `SecurityAuditReport`, preserving existing JSON/Text/Markdown output format and `fail_on_high` exit code semantics.
   - If the daemon replies with a method-not-found / unsupported RPC error, fall back seamlessly to the existing `messages.list` path.
4. **Tests & Verification**:
   - Add tests in `crates/plume-cli/src/audit_tests.rs` for:
     - Parsing/merging `security.audit_inbox` payload with SPF/DKIM/DMARC & spoofing findings into `SecurityAuditReport`.
     - End-to-end mock Unix socket test where `security.audit_inbox` succeeds (no `messages.list` call needed).
     - End-to-end mock Unix socket test where `security.audit_inbox` returns method-not-found and `plume audit` falls back to `messages.list`.
   - Run `cargo clippy -p plume-cli --all-targets -- -D warnings && cargo test -p plume-cli && bash scripts/check-file-lines.sh`.

## Acceptance Criteria
- Zero `unsafe` code, zero clippy warnings, all `plume-cli` tests green.
- `watch.rs` ≤ 650 lines, `otp_cmd.rs` ≤ 600 lines, `audit.rs` ≤ 750 lines, `event_stream.rs` ≤ 350 lines, `audit_rpc.rs` ≤ 250 lines.
- `plume audit` surfaces live daemon SPF/DKIM/DMARC findings via `security.audit_inbox` and gracefully degrades on older daemons.
