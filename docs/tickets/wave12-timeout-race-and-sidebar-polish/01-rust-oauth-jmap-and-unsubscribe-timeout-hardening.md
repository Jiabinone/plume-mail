# 01: Rust OAuth Loopback/HTTP, JMAP Connect & RFC-8058 Unsubscribe DNS/Body Timeout Hardening

**What to build:** Harden remaining Rust network and OAuth paths against hung TCP connects, stalled OAuth loopback sockets, browser `/favicon.ico` preconnect noise, slow unsubscribe DNS lookups, and unbounded error bodies — preserving `#![forbid(unsafe_code)]` and zero new dependencies.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `plume-oauth` `build_http_client` (shared by OAuth, Gmail, and Graph backends) sets an explicit 15s `connect_timeout` alongside its 30s total `timeout`.
- [ ] `plume-oauth` `accept_loopback_code` enforces an overall deadline across both `listener.accept()` and `sock.read()`, ignores 0-byte EOF preconnect probes, replies `404 Not Found` to `/favicon.ico` without aborting, and continues waiting for the real OAuth callback within the remaining deadline.
- [ ] `plume-jmap` HTTP client builder sets an explicit 15s `connect_timeout` alongside its 30s total `timeout`.
- [ ] `plume-daemon` RFC 8058 one-click unsubscribe wraps `tokio::net::lookup_host` in a 5s timeout, sets a 5s `connect_timeout` on its `reqwest::Client`, and bounds error response body reading (e.g. <= 4 KiB) before formatting errors.
- [ ] Deterministic unit tests cover: (a) OAuth loopback preconnect EOF + `/favicon.ico` followed by valid callback, (b) OAuth loopback silent client read timeout, (c) JMAP client initialization/proxy validation, and (d) RFC 8058 oversized error-body capping and timeout handling.
- [ ] `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` pass with zero warnings and zero new non-test `.unwrap()`/`.expect()`/`panic!`.
