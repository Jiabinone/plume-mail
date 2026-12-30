# 01: Raw Message Source & RFC 5322 Headers Inspector

**What to build:** End-to-end Raw Message Source & RFC 5322 Headers Inspector spanning pure-Rust RFC 5322 header/hop parsing, SQLite schema v11 `raw_headers` persistence, `messages.raw_source` JSON-RPC endpoint, realistic `--demo` multi-hop headers, and a native macOS SwiftUI 3-tab inspector sheet (Headers & Hops, MIME Structure, Raw Source) triggered from `MessageDetailView` (`⌥⌘U` and toolbar menu) with full EN/ZH localization.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Pure-Rust RFC 5322 header parser (`plume-core`, `#![forbid(unsafe_code)]`, zero non-test panics) unfolds multiline headers, extracts `Received` hop trace with TLS flags and non-negative hop-to-hop latency, categorizes auth/routing/addressing/list/standard headers, builds MIME part summaries, synthesizes RFC 5322 source when raw bytes are absent, and caps displayed source at 512 KiB with `is_truncated`.
- [ ] SQLite `message_bodies` migrates idempotently to schema v11 (`raw_headers TEXT`), and `--demo` messages include realistic multi-hop `Received`, `Authentication-Results`, and `DKIM-Signature` headers.
- [ ] Daemon RPC `messages.raw_source` returns structured `MessageSourceReport` JSON (and clean `ERR_NOT_FOUND` for unknown message IDs).
- [ ] `MessageDetailView` offers "View Raw Source" / "查看邮件源码" in its actions menu and via `⌥⌘U`, opening `MessageSourceInspectorSheet` with **Headers & Hops**, **MIME Structure**, and **Raw Source** tabs, instant search, copy-to-clipboard feedback, `.eml` export, and `accessibilityReduceMotion` support.
- [ ] All new UI strings are localized in both `en` and `zh-Hans` with 100% key and format-placeholder parity verified by tests.
- [ ] Rust unit tests, Swift decoding/filtering tests (`MessageSourceInspectorTests`), and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass in `--demo` mode.
