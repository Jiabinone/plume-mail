# 01: Raw Message Source & RFC 5322 Headers Inspector

**What to build:** End-to-end Raw Message Source & RFC 5322 Headers Inspector spanning Rust header parsing, SQLite `raw_headers` persistence, `messages.raw_source` JSON-RPC endpoint, realistic `--demo` headers, and a native macOS SwiftUI 3-tab inspector sheet (Headers & Hops, MIME Structure, Raw Source) triggered from the message detail view (`⌥⌘U` and toolbar menu) with full EN/ZH localization.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Pure-Rust RFC 5322 header parser (`plume-core`) unfolds multiline headers, extracts `Received` hop trace with TLS flags and hop-to-hop latency, categorizes auth/routing/list headers, builds MIME part summaries, and synthesizes RFC 5322 source when raw bytes are absent.
- [ ] SQLite `message_bodies` migrates cleanly to store `raw_headers`, and `--demo` messages include realistic multi-hop `Received`, `Authentication-Results`, and `DKIM-Signature` headers.
- [ ] Daemon RPC `messages.raw_source` returns structured `MessageSourceReport` JSON without violating `#![forbid(unsafe_code)]`.
- [ ] `MessageDetailView` offers "View Raw Source" / "查看邮件源码" in its actions menu and via `⌥⌘U`, opening `MessageSourceInspectorSheet` with **Headers & Hops**, **MIME Structure**, and **Raw Source** tabs, instant search, copy-to-clipboard feedback, and `.eml` export.
- [ ] All new UI strings are localized in both `en` and `zh-Hans` with 100% key parity verified by tests.
- [ ] Rust unit tests, Swift decoding/filtering tests, and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass in `--demo` mode.
