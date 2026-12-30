# Raw Message Source & RFC 5322 Headers Inspector

## Problem Statement

Power users, security-conscious readers, and developers frequently need to inspect the raw RFC 5322 headers, mail routing hops (`Received` chain), SPF/DKIM/DMARC authentication headers, and MIME part structure of an email to verify authenticity, debug delivery delays, or diagnose formatting issues. Currently, Plume Mail only shows a high-level security badge and supports exporting a single `.eml` file, forcing users to export and open messages in an external text editor just to inspect headers or raw source.

## Solution

Add a native, zero-dependency **Raw Message Source & Headers Inspector** accessible directly from the message detail view (via the detail toolbar menu and `⌥⌘U`). Backed by a Rust RFC 5322 parser and persisted raw header storage in SQLite, the inspector presents three structured tabs in a macOS Atelier sheet:

1. **Headers & Hops**: Visual `Received` mail-server hop timeline (with TLS badges and per-hop transit latency), highlighted authentication headers (`Authentication-Results`, `DKIM-Signature`, `Received-SPF`, `ARC-*`), and a searchable key-value header table with one-click copy.
2. **MIME Structure**: Tree view of message parts showing `Content-Type`, `Content-Transfer-Encoding`, disposition, filename, and size.
3. **Raw Source**: Monospace RFC 5322 source viewer with instant search/filter, Copy Raw Source, and Export `.eml` actions.

In `--demo` mode, demo messages include realistic multi-hop `Received`, `Authentication-Results`, `DKIM-Signature`, and `List-Unsubscribe` headers so the entire inspector is immediately verifiable without real accounts.

## User Stories

1. As a security-conscious user, I want to open a Raw Source & Headers Inspector from any email via the toolbar menu or `⌥⌘U`, so that I can inspect full RFC 5322 headers without exporting files to an external editor.
2. As an email administrator or power user, I want to see a parsed `Received` hop trace showing each relay server, timestamp, TLS cipher/protocol indicator, and per-hop delivery delay, so that I can quickly diagnose mail routing and latency anomalies.
3. As a user investigating a suspicious email, I want authentication headers (`Authentication-Results`, `Received-SPF`, `DKIM-Signature`, `ARC-Authentication-Results`, `Return-Path`, `Reply-To`) highlighted and filterable, so that I can verify sender identity at a glance.
4. As a user debugging an email with attachments or weird layout, I want to view the MIME part structure (content type, encoding, size, filename), so that I can see how the message is assembled.
5. As a developer, I want to search inside the raw RFC 5322 source, copy individual header values or the entire raw source to the clipboard, and export `.eml` directly from the inspector, so that I can share diagnostics cleanly.
6. As a bilingual user, I want all inspector tabs, labels, empty states, and tooltips to be localized in both English and Simplified Chinese (`en` and `zh-Hans`), so that the experience matches the rest of Plume Mail.
7. As a reviewer running `--demo`, I want realistic multi-hop headers and MIME parts on demo emails, so that I can verify the inspector end-to-end without configuring live accounts.

## Implementation Decisions

- **Pure-Rust RFC 5322 Parser (`plume-core`)**: Introduce a dedicated `source_inspector` module with `#![forbid(unsafe_code)]` that parses raw header blocks (handling RFC 5322 folded continuation lines), extracts structured `Received` hops (sender/receiver host, protocol/TLS indicator, timestamp, and computed delta seconds between consecutive hops), categorizes security/auth headers, summarizes MIME parts from message metadata/bodies, and synthesizes a clean RFC 5322 raw source representation whenever full raw wire bytes are not cached.
- **SQLite Persistence (`plume-store`)**: Add a backward-compatible `raw_headers TEXT` column migration on `message_bodies` so synced and demo messages persist raw RFC 5322 header blocks locally without breaking existing databases.
- **Daemon JSON-RPC (`plume-daemon`)**: Expose `messages.raw_source` accepting `{ "id": "<message_id>" }` and returning a `MessageSourceReport` containing:
  - `message_id`, `raw_size_bytes`, `is_synthesized`
  - `headers: Vec<ParsedHeader>` (`name`, `value`, `category`: `auth | routing | addressing | list | standard`)
  - `hops: Vec<ReceivedHop>` (`index`, `from_host`, `by_host`, `protocol`, `tls`, `timestamp_raw`, `delay_secs`)
  - `mime_parts: Vec<MimePartNode>` (`part_id`, `content_type`, `encoding`, `disposition`, `filename`, `size_bytes`)
  - `raw_source: String`
- **Demo Data (`plume-daemon`)**: Populate realistic multi-hop `Received`, `Authentication-Results`, `DKIM-Signature`, `Message-ID`, `List-Unsubscribe`, and `X-Mailer` headers for demo messages so all tabs display rich data in `--demo` mode.
- **SwiftUI Inspector (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - Add Codable models in `PlumeModels`, RPC client method `getMessageSource(id:)` in `PlumeClient`, and `fetchMessageSource(id:)` on `AppStore`.
  - Add a native macOS sheet (`MessageSourceInspectorSheet`) styled with Plume Atelier design tokens (`PlumeMetrics`, `PlumeTypography`, `plumePalette`), supporting Light and Dark modes, segmented tab switcher (Headers & Hops / MIME / Raw Source), search bar, copy buttons with feedback toast, and Escape to dismiss.
  - Wire trigger into `MessageDetailView` export/actions menu and keyboard shortcut `⌥⌘U`.
  - Add full EN and ZH-Hans strings to `Localizable.strings` maintaining 100% key parity.

## Testing Decisions

- **Rust Unit Tests**: Test RFC 5322 header unfolding, `Received` hop extraction (including TLS detection and negative/zero clock-skew clamping), auth header categorization, synthesized RFC 5322 fallback, and SQLite `raw_headers` round-trip persistence.
- **Swift Unit Tests**: Test `MessageSourceReport` JSON decoding, hop latency formatting, header search filtering, and EN/ZH `Localizable.strings` parity.
- **Visual QA**: Verify the inspector sheet in `--demo` mode (both Light/Dark or EN/ZH) using the Zero-Hijack Peekaboo combo + `decision-gate` (`ui-qa`).

## Out of Scope

- Re-fetching raw wire bytes from remote IMAP/Gmail/Graph/JMAP servers on demand when a legacy message lacks cached `raw_headers` (graceful RFC 5322 synthesis from cached metadata/bodies is used instead).
- Cryptographic re-verification of DKIM RSA/Ed25519 signatures via live DNS lookups.
- Bulk `.mbox` archive import/export (planned for a separate wave).

## Further Notes

- Never expose local credential paths or vault secrets in synthesized or cached headers.
- Respect `accessibilityReduceMotion` for tab transitions and copy feedback animations.
