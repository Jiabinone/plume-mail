# MCP 3.2 Security, Privacy & TempMail — Live Daemon E2E Hardening Spec

## 1. Background & Problem
`mcp-security-privacy-and-tempmail-01` shipped 6 MCP tools (`plume_security_audit`, `plume_privacy_stats`, `plume_set_domain_policy`, `plume_list_tempmail`, `plume_create_tempmail`, `plume_read_tempmail_messages`) and 3 MCP resources (`plume://security/audit`, `plume://security/policies`, `plume://tempmail/aliases`).

As tracked in `CLOSING_CLEANUP_QUEUE` (`[32]`), all tests in `crates/plume-cli/src/mcp/security_ops_tests.rs` currently run against an in-memory `SecurityOpsMockBackend` with canned JSON responses. No test exercises the real `CliRpcBackend` -> Unix socket -> `plume-daemon` (`storage_security.rs`) -> SQLite store roundtrip. Any JSON-RPC parameter or response schema mismatch between `plume-cli` and `plume-daemon` would silently pass unit tests and fail at runtime.

## 2. Goals & Non-Goals
### Goals
1. **Expose `CliRpcBackend` for integration tests (`crates/plume-cli/src/mcp/mod.rs`)**:
   - Make `CliRpcBackend` `pub` (with `pub fn new(args: &'a CliArgs) -> Self`) so external integration tests in `crates/plume-cli/tests/` can drive `handle_line` and `serve_stdio` against a real `plume-daemon` Unix socket without duplicating transport plumbing.
2. **Add real live-daemon E2E integration test suite (`crates/plume-cli/tests/mcp_security_e2e.rs`)**:
   - Boot a real `plume_daemon::run_daemon` in `ServeMode::Socket` with `demo_mode: true` in an isolated temp directory (cleaning up daemon task + temp dir on completion).
   - Verify end-to-end over real Unix socket RPC + `CliRpcBackend`:
     - **Permission boundary enforcement**: read-only `McpServerConfig` allows `plume_security_audit`, `plume_privacy_stats`, `plume_list_tempmail`, `plume_read_tempmail_messages` and rejects `plume_set_domain_policy` / `plume_create_tempmail`.
     - **Live security audit**: `plume_security_audit` returns a real audit report from the seeded demo mailbox (grade, scanned count, structured findings) and `resources/read` on `plume://security/audit` returns valid JSON.
     - **Live domain policy roundtrip**: with `allow_triage: true`, call `plume_set_domain_policy` (upsert `trusted` / `blocked` policy), verify it persists via `plume_privacy_stats` and `resources/read` on `plume://security/policies`, then delete it (`action: "delete"` or `level: "clear"` / `"default"` matching `security_ops.rs` contract) and confirm removal.
     - **Live TempMail roundtrip**: list initial demo aliases via `plume_list_tempmail` and `resources/read` on `plume://tempmail/aliases`, create a new alias via `plume_create_tempmail`, confirm it appears in `plume_list_tempmail`, and read messages via `plume_read_tempmail_messages` (for both an existing demo alias and the newly created alias).
     - **Real `serve_stdio` framing**: feed a multi-line JSON-RPC session (`initialize` -> `notifications/initialized` -> `tools/call` -> `resources/read`) through `serve_stdio` with `CliRpcBackend` and verify exact newline-delimited responses (and zero response emitted for the notification).
3. **Fix any real contract mismatch surfaced by E2E (`crates/plume-cli/src/mcp/security_ops.rs`)**:
   - If the live daemon test reveals any serialization, parameter-name, or error-handling discrepancy between `security_ops.rs` and `storage_security.rs`, fix it cleanly in `security_ops.rs` (preserving `#![forbid(unsafe_code)]` and `<= 800` lines).

### Non-Goals
- Do not modify `crates/plume-daemon` unless strictly unnecessary (daemon handlers in `storage_security.rs` are already live and tested).
- Do not touch `crates/plume-cli/src/otp_cmd.rs` or any other in-flight `owned_paths`.

## 3. Architecture & File Budget
- `crates/plume-cli/src/mcp/mod.rs` (268 -> ~275 lines, <= 800)
- `crates/plume-cli/src/mcp/security_ops.rs` (603 -> <= 640 lines, <= 800; only touched if E2E surfaces a real contract bug)
- `crates/plume-cli/tests/mcp_security_e2e.rs` (new integration test file, ~240–340 lines, <= 1,000)

## 4. Verification Plan
1. `cargo test -p plume-cli --test mcp_security_e2e`
2. `cargo test -p plume-cli mcp::`
3. `cargo clippy -p plume-cli --all-targets -- -D warnings`
4. `bash scripts/check-file-lines.sh`
