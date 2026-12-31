# Ticket 01: MCP Security, Privacy & TempMail Live Daemon E2E Hardening

- **ID**: `mcp-security-daemon-e2e-hardening-01`
- **Spec**: [mcp-security-daemon-e2e-hardening.md](../../specs/mcp-security-daemon-e2e-hardening.md)
- **Type**: Cleanup / Reliability Hardening (`is_cleanup: true`)
- **Complexity**: `standard`
- **Touches UI**: `false`

## Owned Paths
- `crates/plume-cli/src/mcp/mod.rs`
- `crates/plume-cli/src/mcp/security_ops.rs`
- `crates/plume-cli/tests/mcp_security_e2e.rs`
- `docs/specs/mcp-security-daemon-e2e-hardening.md`
- `docs/tickets/mcp-security-daemon-e2e-hardening/01-mcp-security-daemon-e2e-hardening.md`

## Implementation Checklist
1. **`crates/plume-cli/src/mcp/mod.rs`**:
   - Change `struct CliRpcBackend<'a>(&'a CliArgs);` to `pub struct CliRpcBackend<'a>(pub &'a CliArgs);` (or add `pub fn new(args: &'a CliArgs) -> Self`).
2. **`crates/plume-cli/tests/mcp_security_e2e.rs`**:
   - Add `#![forbid(unsafe_code)]`.
   - Implement a self-contained helper that starts `plume_daemon::run_daemon` on a unique temp dir `/tmp/pm-mcp-sec-<id>/plume.sock` with `ServeMode::Socket` and `demo_mode: true`, polls `CliCommand::Ping` until ready, and guarantees cleanup (aborting the daemon task and removing the temp dir).
   - Add E2E tests covering:
     1. Read-only vs `--allow-triage` permission gating over real `CliRpcBackend`.
     2. Live `plume_security_audit` tool + `plume://security/audit` resource against demo mailbox.
     3. Live `plume_set_domain_policy` upsert + `plume_privacy_stats` + `plume://security/policies` resource + policy delete roundtrip.
     4. Live `plume_list_tempmail` + `plume://tempmail/aliases` + `plume_create_tempmail` + `plume_read_tempmail_messages` roundtrip.
     5. Real `serve_stdio` multi-line framing (`initialize`, `notifications/initialized`, `tools/call`, `resources/read`) over in-memory async reader/writer backed by live daemon socket.
3. **`crates/plume-cli/src/mcp/security_ops.rs`**:
   - Only modify if live E2E tests reveal a real JSON-RPC parameter/response mismatch with `plume-daemon` `storage_security.rs`; keep all existing unit tests passing.

## Acceptance Criteria
- `cargo test -p plume-cli --test mcp_security_e2e` passes reliably with zero leftover temp directories.
- `cargo test -p plume-cli mcp::` passes.
- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with zero warnings.
- `bash scripts/check-file-lines.sh` passes (all files within redlines).
- Strictly `#![forbid(unsafe_code)]`, zero edits outside `owned_paths`.
