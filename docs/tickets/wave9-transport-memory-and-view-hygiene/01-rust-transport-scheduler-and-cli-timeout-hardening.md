# 01: Rust Transport/IMAP/SMTP Timeout Hardening, Sleep-Safe Scheduler Ticks & Bounded CLI RPC

**What to build:** Eliminate unbounded network waits, sleep-wake tick storms, and unbounded CLI RPC reads across the Rust engine so IMAP/SMTP/proxy operations, background scheduling, and `plume` CLI invocations fail cleanly and recover fast under stalled networks or macOS sleep/wake cycles.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths
- `crates/plume-core/src/proxy.rs`
- `crates/plume-imap/src/lib.rs`
- `crates/plume-smtp/src/lib.rs`
- `crates/plume-daemon/src/scheduler.rs`
- `crates/plume-cli/src/lib.rs`

## Acceptance Criteria
- [ ] `plume-core` `connect_tcp` wraps direct TCP connect, proxy TCP connect, and HTTP CONNECT / SOCKS5 handshakes in a bounded timeout (default 15s, with a testable `connect_tcp_with_timeout` helper) and returns a descriptive `CoreError::Network` / `CoreError::Proxy` error on expiry; unit test verifies timeout against a stalled local listener.
- [ ] `plume-imap` wraps the TLS handshake (`15s`), NetEase RFC 2971 `ID` command (`10s`), and all IMAP `session.logout()` call sites (`3s` via a shared `logout_with_timeout` helper) in explicit `tokio::time::timeout` guards so no logout or handshake can hang indefinitely.
- [ ] `plume-smtp` configures an explicit `30s` timeout on `AsyncSmtpTransport` (verified by unit test on the transport builder / timeout constant) while preserving TLS/STARTTLS/XOAUTH2 behavior.
- [ ] `plume-daemon` scheduler sets `tokio::time::MissedTickBehavior::Skip` on both `fast_tick` (1s) and `slow_tick` (15s) intervals to prevent wake-from-sleep tick bursts.
- [ ] `plume-cli` builds its HTTP `reqwest::Client` with explicit connect (`10s`) and request (`60s`) timeouts, and hardens Unix socket `send_rpc` with a bounded timeout (`60s`, configurable in an internal helper for tests) and a `16 MiB` maximum response frame cap (returning a clean error without OOM or hang); unit tests verify both timeout and oversized-frame rejection against local mock Unix sockets.
- [ ] Strictly zero `unsafe` code (`#![forbid(unsafe_code)]`), zero non-test `.unwrap()`/`.expect()`/`panic!`, and `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings` passes cleanly.
