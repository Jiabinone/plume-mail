# 02: 4-Protocol Header Extraction, Daemon Sync Wiring & Demo Phishing Fixture

**What to build:** IMAP, Gmail API, Microsoft Graph, and JMAP sync backends extract `Authentication-Results` and `Reply-To` headers into `FetchedMessage`, the daemon forwards them into SQLite during sync, and `--demo` mode includes a realistic high-risk phishing email with auth failure, Punycode domain, mismatched links, and tracking pixels so end-to-end security reporting works across all protocols and offline demos.

**Blocked by:** 01 (Core Security & Phishing Analyzer, Tracker Classifier & SQLite Persistence)

**Status:** done

- [x] `plume-imap`, `plume-gmail`, `plume-graph`, and `plume-jmap` extract `Authentication-Results` and `Reply-To` into `FetchedMessage` with unit tests verifying header parsing for each backend.
- [x] `plume-daemon` forwards `authentication_results` and `reply_to` from `FetchedMessage` into `UpsertMessageInput` across sync and test fixtures.
- [x] `crates/plume-daemon/src/demo.rs` seeds a realistic high-risk phishing message (`gmail:INBOX:109`) with failing SPF/DKIM/DMARC, Punycode sender, Reply-To mismatch, mismatched `<a href>`, and blocked tracking pixels, without breaking existing inbox triage/subscription demo expectations.
- [x] Daemon RPC integration tests verify `messages.read` returns full `security` reports for both safe authenticated emails (`risk_level == "none"`) and high-risk phishing emails (`risk_level == "high"` with `mismatched_links` and `blocked_tracker_count > 0`).
- [x] Full Rust workspace tests and clippy pass (`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`).
