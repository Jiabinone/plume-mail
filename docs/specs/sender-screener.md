# First-Time Sender Screener (`sender-screener`)

## Problem Statement
Heavy email users receive daily unsolicited first-time senders (cold outreach, recruiters, new SaaS signups, sales drips) that are not malicious phishing — so security shields do not block them — yet continuously pollute Primary Inbox. Users need a fast, consent-first gatekeeper inspired by HEY's Screener to decide once where a new sender belongs.

## Architecture & Scope

### 1. Rust Core (`crates/plume-core/src/screener.rs`)
- Strictly `#![forbid(unsafe_code)]`.
- Domain types:
  - `ScreenerDecision`: `ApprovedPrimary`, `ApprovedFeed`, `ScreenedOut` (snake_case serde).
  - `ScreenerCandidate`: `sender_address` (lowercased, trimmed), `display_name`, `domain`, `message_count`, `latest_message_id`, `latest_subject`, `latest_snippet`, `latest_received_at`.
  - `ScreenerDecisionRecord`: `sender_address`, `display_name`, `decision`, `decided_at`.
  - `ScreenerSummary`: `pending_count`, `approved_primary_count`, `approved_feed_count`, `screened_out_count`.
- Pure helper `normalize_screener_sender(raw: &str) -> Option<String>` and domain extraction.

### 2. SQLite Persistence (`crates/plume-store/`)
- Schema migration v11 (`crates/plume-store/src/schema.rs`):
  - Table `sender_screener_decisions (sender_address TEXT PRIMARY KEY, decision TEXT NOT NULL, display_name TEXT NOT NULL DEFAULT '', decided_at INTEGER NOT NULL)`.
  - Index `idx_sender_screener_decision ON sender_screener_decisions(decision, decided_at DESC)`.
- Store operations (`crates/plume-store/src/ops/screener.rs`):
  - `list_pending_screener_candidates(limit: usize) -> Result<Vec<ScreenerCandidate>>`:
    - Finds distinct `from_addr` in Inbox messages (non-trash/non-spam/non-sent/non-drafts) that:
      1. Have no row in `sender_screener_decisions`;
      2. Are not marked VIP (`sender_preferences.is_vip = 1`);
      3. Do not match any local account's own email address;
      4. Have never been replied to / sent to (not present in `outbox` or `\Sent` recipients).
    - Groups by lowercased `from_addr`, returning message count and latest subject/snippet/received_at ordered by `latest_received_at DESC`.
  - `list_screener_decisions(limit: usize) -> Result<Vec<ScreenerDecisionRecord>>`.
  - `apply_screener_decision(sender_address, display_name, decision) -> Result<ScreenerDecisionResult>`:
    - Upserts `sender_screener_decisions`.
    - `ApprovedPrimary`: sets sender category override to `primary` in `sender_preferences` and updates existing inbox messages from this sender to `primary`.
    - `ApprovedFeed`: sets sender category override to `newsletters` in `sender_preferences` and updates existing inbox messages from this sender to `newsletters`.
    - `ScreenedOut`: marks existing inbox messages from this sender as read & archived (moves out of inbox / sets archived state locally so Inbox is immediately clean).
  - `reset_screener_decision(sender_address) -> Result<bool>`: deletes decision row so sender can be re-evaluated.

### 3. Protocol & Daemon (`crates/plume-protocol/`, `crates/plume-daemon/`)
- JSON-RPC methods in `crates/plume-daemon/src/rpc/screener.rs`:
  - `screener.list_pending` → `{ candidates, summary }`
  - `screener.list_decisions` → `{ decisions, summary }`
  - `screener.decide` (`sender_address`, `display_name`, `decision`) → `{ record, affected_messages, summary }`
  - `screener.reset` (`sender_address`) → `{ removed, summary }`
- Demo Mode (`crates/plume-daemon/src/demo/fixtures.rs` & `messages_extra.rs`):
  - Seeds 3 realistic pending first-time senders (e.g. cold B2B sales pitch, indie developer digest, technical recruiter outreach) and 2 historical decisions (`approved_primary`, `screened_out`) so `--demo` immediately showcases the Screener banner and interactive sheet.

### 4. macOS SwiftUI Client (`apple/Sources/`)
- Models & Self-Contained L10n (`ScreenerModels.swift`, `ScreenerL10n.swift` with 100% EN/ZH key & placeholder parity).
- Client (`PlumeClient+Screener.swift`) & State (`AppStore.swift` minimal stored properties + `AppStore+Screener.swift`).
- UI:
  - Compact **Screener Banner Pill** at top of `MessageListView.swift` when in Unified Inbox and `screenerPendingCount > 0` (shows count + quick open button; cleanly disappears at 0).
  - **`ScreenerSheetView.swift`**: Plume Atelier modal sheet with segmented tabs (**Pending** / **Reviewed**), sender avatar + domain badge + message count + latest subject/snippet preview, and one-click / keyboard actions (`Y` Primary, `F` Feed, `N` Screen Out) plus Reset/Undo in Reviewed tab.
  - Respects `accessibilityReduceMotion`, light/dark palettes, and EN/ZH localization.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; Rust `#![forbid(unsafe_code)]`; no non-test `unwrap()`/`panic!()`.
- Production files ≤ 800 lines; test files ≤ 1000 lines.
