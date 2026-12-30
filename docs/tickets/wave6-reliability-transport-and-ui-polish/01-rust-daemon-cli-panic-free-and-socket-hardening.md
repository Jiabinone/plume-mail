# 01: Panic-Free Rust RPC/CLI/MIME Hardening, Bounded Unix Socket & Sync Worker Config Parity

**What to build:** Harden the Rust daemon, CLI, and Gmail/SMTP MIME builders so no production code path can panic via `.unwrap()` on serialization or malformed MIME types, bound Unix domain socket line framing against unbounded memory allocation with sleep-safe heartbeats, and ensure background sync workers restart immediately when TLS, JMAP, or OAuth account settings change.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Acceptance Criteria

- [ ] **Zero non-test `.unwrap()` in owned Rust production paths**:
  - Replace all remaining non-test `.unwrap()` calls in `plume-daemon` RPC dispatch (`crates/plume-daemon/src/rpc.rs`) with a clean serialization helper returning a structured internal `RpcResponse::err`.
  - Replace all remaining non-test `.unwrap()` calls in `plume-cli` (`crates/plume-cli/src/lib.rs`) with `Result` error propagation (`?`).
  - Replace the nested `.unwrap()` in Gmail and SMTP attachment MIME content-type fallbacks (`crates/plume-gmail/src/lib.rs`, `crates/plume-smtp/src/lib.rs`) with a fallible fallback to `application/octet-stream` mapped cleanly to `CoreError::Protocol`.
- [ ] **Bounded Unix socket framing & sleep-safe heartbeats (`crates/plume-daemon/src/server.rs`)**:
  - Replace unbounded `BufReader::lines()` in `handle_unix_client` with a bounded line reader capped at 16 MiB (matching the HTTP body limit).
  - When a client sends a line exceeding the limit (with or without a trailing newline), respond with a structured `ERR_INVALID_REQUEST` JSON-RPC error and close the connection cleanly without unbounded heap growth.
  - Preserve graceful recovery when a normal-sized line contains malformed JSON (return `ERR_INVALID_REQUEST` and keep processing subsequent valid requests on the same socket).
  - Configure the Unix socket event-stream heartbeat `tokio::time::interval` with `MissedTickBehavior::Skip` so macOS sleep/wake does not burst stale heartbeats.
- [ ] **Sync worker configuration parity (`crates/plume-daemon/src/sync_worker.rs`)**:
  - Expand `WorkerSignature` to capture IMAP TLS mode, JMAP endpoint URL, and OAuth provider/email so updating those account properties immediately triggers worker reconciliation and restart without restarting the daemon.
- [ ] **Automated verification**:
  - Add Rust unit/integration tests covering: Unix socket normal RPC roundtrip, oversized line rejection (`ERR_INVALID_REQUEST` + clean close), malformed JSON recovery, Gmail & SMTP invalid attachment MIME fallback without panicking, and `WorkerSignature` change detection for TLS/JMAP/OAuth updates.
  - Workspace remains strictly `#![forbid(unsafe_code)]`; `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` pass with zero warnings.
