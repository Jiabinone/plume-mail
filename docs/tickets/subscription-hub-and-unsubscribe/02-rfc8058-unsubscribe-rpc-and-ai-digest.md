# 02: RFC 8058 Unsubscribe Execution RPCs & On-Demand AI Newsletter Digest

**What to build:** Implement `subscriptions.list`, `subscriptions.unsubscribe` (executing strict SSRF-checked RFC 8058 background `POST` with `List-Unsubscribe=One-Click`, safe `open_url`/`open_mailto`/`muted_locally` fallbacks, optional history archive, and Demo mode simulation), `subscriptions.archive_sender`, and on-demand `ai.digest_subscriptions` (returning structured editorial newsletter digest in both real AI and Demo modes), with full `MessageUpdated` + `counts_updated` events and `sender_prefs.upsert` support for `unsubscribed_at_ts`.

**Blocked by:** 01 (RFC 2369/8058 Header Parsing, SSRF Guard & Subscription Store Aggregation)

**Status:** done

- [x] `plume-protocol` defines parameter and result structs for `subscriptions.list`, `subscriptions.unsubscribe`, `subscriptions.archive_sender`, and `ai.digest_subscriptions`.
- [x] `plume-ai` implements `AiClient::digest_subscriptions` producing structured `{ headline, items }` from recent unread newsletters with safe JSON fence stripping, tested against a local mock HTTP server.
- [x] `plume-daemon` executes RFC 8058 `POST` (`Content-Type: application/x-www-form-urlencoded`, body `List-Unsubscribe=One-Click`, no redirects, no cookies, DNS+IP SSRF guard, 10s timeout; loopback override strictly test-only) for compliant URLs, falls back safely to `open_url`/`open_mailto`/`muted_locally`, updates `sender_preferences.unsubscribed_at_ts`, optionally archives sender history, and emits `MessageUpdated` + `counts_updated`.
- [x] `plume-daemon` handles `subscriptions.list`, `subscriptions.archive_sender`, `ai.digest_subscriptions` (enabled mock AI, Demo mode, disabled error), and `sender_prefs.upsert` `unsubscribed_at_ts` explicit-null preservation/clearing.
- [x] Rust unit & integration tests verify RFC 8058 HTTP POST payload, SSRF blocking of private/loopback URLs, fallbacks, AI digest, and RPC contracts; `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings` passes.
