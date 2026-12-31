# CLI Event Stream Deduplication & `plume audit` Batch Security RPC Upgrade

## Problem & Motivation

Two high-priority cleanup items accumulated in `crates/plume-cli` during recent feature waves:

1. **Event-stream duplication near the 800-line redline**: `crates/plume-cli/src/watch.rs` (787 lines) and `crates/plume-cli/src/otp_cmd.rs` (756 lines) maintain near-identical copies of Unix socket `events.subscribe` streaming, HTTP `/events` SSE transport, `SseDecoder`, and `check_subscribe_ack`. Both files sit dangerously close to the 800-line repository redline and duplicate non-trivial protocol framing logic.
2. **`plume audit` lacks live daemon SPF/DKIM/DMARC findings**: `crates/plume-cli/src/audit.rs` (785 lines) currently calls `messages.list`, which returns `MessageSummary` without embedded per-message `MessageSecurityReport`. Meanwhile, `plume-daemon` already exposes the batch `security.audit_inbox` RPC (`crates/plume-daemon/src/rpc/storage_security.rs`), which returns rich per-message findings (SPF/DKIM/DMARC auth failures, display-name spoofing, suspicious links, punycode hosts, and domain policy hits) in a single round-trip.

## Goals

- Extract a single `#![forbid(unsafe_code)]` shared module `crates/plume-cli/src/event_stream.rs` used by both `watch.rs` and `otp_cmd.rs`, reducing both files to ~550–600 lines with zero behavioral regressions.
- Upgrade `plume audit` to invoke `security.audit_inbox` first via a dedicated `crates/plume-cli/src/audit_rpc.rs` adapter, merging rich daemon-computed findings into `SecurityAuditReport`, with automatic fallback to `messages.list` when connected to an older daemon or mock server that does not implement `security.audit_inbox`.
- Keep every touched production file comfortably below 800 lines and test files below 1,000 lines.

## Design

### 1. Shared `crates/plume-cli/src/event_stream.rs`

Provide:
- `pub(crate) struct SseDecoder`: incremental SSE byte-chunk decoder enforcing `max_frame_bytes` (`MAX_UNIX_RPC_RESPONSE_BYTES`), supporting LF and CRLF delimiters, multi-line `data:` concatenation, and comment/non-data line skipping.
- `pub(crate) enum EventStream`:
  - `Unix { reader, _writer, sub_id }` connecting to `args.socket` (or `default_socket_path()`) and sending `events.subscribe`.
  - `Sse { stream, decoder, pending }` connecting to `{url}/events` with optional bearer token from `args.token_file`, preserving `ExitCode::Auth` on 401/403 and `ExitCode::DaemonUnreachable` / `ExitCode::RemoteError` error mapping.
  - Methods: `connect(args: &CliArgs)`, `sub_id(&self) -> Option<&str>`, `next_frame(&mut self) -> Result<Option<String>, (i32, String)>`.
- `pub(crate) fn check_subscribe_ack(sub_id: &str, val: &Value) -> Option<Result<(), (i32, String)>>`.

In `watch.rs` and `otp_cmd.rs`:
- Replace `FrameSource` / `OtpEventStream` and their private `SseDecoder` / `check_subscribe_ack` copies with imports from `crate::event_stream`.
- Keep any `pub(crate)` or `pub` symbols referenced by `watch_tests.rs` or `otp_cmd_tests.rs` intact (re-exporting `SseDecoder` in `watch.rs` if `watch_tests.rs` imports it).

### 2. `plume audit` Batch RPC Upgrade (`audit_rpc.rs` + `audit.rs`)

Add `crates/plume-cli/src/audit_rpc.rs`:
- Call `security.audit_inbox` with `SecurityAuditInboxParams { account_id, limit: Some(clamped_limit), max_findings: Some(100) }` (using the existing `plume_protocol::SecurityAuditInboxParams` type).
- Parse the daemon response into `AuditFinding` entries (mapping `severity`, `category`, `message_id`, `sender_addr` -> `sender`, `subject`, `detail`) plus `messages_audited` (`messages_scanned`).
- Merge daemon findings with `security.privacy_stats` and `security.list_policies` into the existing `SecurityAuditReport` JSON/Text/Markdown schema so downstream CLI consumers see zero breaking schema changes while gaining real SPF/DKIM/DMARC, spoofing, and suspicious-link findings.
- Fallback rule: if `security.audit_inbox` returns an RPC error indicating unknown/unsupported method (e.g., error message containing `"method not found"` / `"unknown method"` / `"not implemented"`), transparently fall back to the existing `messages.list` + `build_audit_report` path. Network/auth failures still surface immediately without silent swallowing.

## Verification & Acceptance Criteria

- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with zero warnings.
- `cargo test -p plume-cli` passes, including:
  - Existing `watch_tests.rs` and `otp_cmd_tests.rs` (unmodified behavior).
  - New unit tests for `event_stream` (`SseDecoder` chunking, CRLF/LF, oversize frame rejection, `check_subscribe_ack`).
  - New unit tests in `audit_tests.rs` covering `security.audit_inbox` rich-findings merging (SPF/DKIM/DMARC + spoofing) and fallback to `messages.list` when `security.audit_inbox` is unavailable.
- `bash scripts/check-file-lines.sh` passes, with `watch.rs`, `otp_cmd.rs`, `audit.rs`, `event_stream.rs`, and `audit_rpc.rs` all ≤ 800 lines.
