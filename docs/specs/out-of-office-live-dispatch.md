# Per-Account Out-of-Office Live Dispatch & Cooldown Audit Log

## Problem Statement

`out-of-office-auto-responder-01` shipped the RFC 3834 loop-prevention evaluator (`evaluate_ooo_eligibility`), renderer (`render_ooo_reply`), SQLite tables (`account_out_of_office`, `ooo_reply_log`), preview RPCs, and the macOS Out-of-Office Studio UI. However, two critical pieces remain unhooked (`CLOSING_CLEANUP_QUEUE[3]`):

1. `SendRequest` and the four outgoing transports (`plume-smtp`, `plume-gmail`, `plume-jmap`, `plume-graph`) cannot emit the RFC 3834 `Auto-Submitted: auto-replied` and `X-Auto-Response-Suppress: All` headers required to prevent infinite vacation-responder loops.
2. `crates/plume-daemon/src/rpc/sync_folder.rs` never evaluates or dispatches OOO replies for incoming mail, and users cannot inspect or reset per-sender cooldown entries in the Studio UI.

## Solution

Wire the existing OOO engine into the live multi-protocol delivery and incoming sync pipeline, plus expose a cooldown audit log & reset UI:

1. **RFC 3834 Outgoing Header Support (`plume-core`, `plume-smtp`, `plume-gmail`, `plume-jmap`, `plume-graph`)**:
   - Add `#[serde(default)] pub auto_submitted: Option<String>` to `SendRequest`.
   - When `auto_submitted` is `Some(val)` (sanitized against CR/LF), all 4 transports emit `Auto-Submitted: <val>` and `X-Auto-Response-Suppress: All` (and `Precedence: auto_reply` where appropriate for legacy relays).
2. **Cooldown Audit Log Persistence & RPC (`plume-store`, `plume-daemon`)**:
   - Add `OutOfOfficeReplyLogEntry` (`account_id`, `sender_addr`, `last_replied_ts`) to `plume-core/src/ooo.rs`.
   - Add `list_ooo_reply_log` and `clear_ooo_reply_log` (optional `sender_addr` to clear a single entry or all entries for the account) to `plume-store/src/ops/ooo.rs` and `store_ooo.rs`.
   - Add `accounts.list_ooo_log` and `accounts.clear_ooo_log` to `crates/plume-daemon/src/rpc/ooo.rs` and route them in `rpc/mod.rs` (in `--demo` mode, seed/return realistic demo log entries without mutating real mail).
3. **Loop-Safe Incoming Sync Dispatch Hook (`crates/plume-daemon/src/rpc/ooo_dispatch.rs`, `sync_folder.rs`)**:
   - Keep `sync_folder.rs` concise (well under 800 lines) by extracting all dispatch logic into `ooo_dispatch.rs`.
   - Trigger only when `is_inbox && !is_initial_sync && !existed_before && !is_draft && !effective_is_read && !thread_muted && !state.config.demo_mode && otp_code.is_none()`.
   - Load account `OutOfOfficeConfig`; fast-exit when `!cfg.enabled`.
   - Compute `is_known_sender` and fetch `last_replied_ts = store.get_ooo_reply_ts(...)`.
   - Evaluate `evaluate_ooo_eligibility`; if eligible, render via `render_ooo_reply`, atomically record cooldown via `record_ooo_reply` *before* enqueueing (preventing concurrent duplicate storms), and enqueue an idempotent outbox item with `idempotency_key = format!("ooo:{}:{msg_id}", account_id.0)`, `undo_window_secs = Some(0)`, `auto_submitted = Some(reply.auto_submitted)`, `in_reply_to`, and `references`.
   - Never throw or block folder sync if OOO dispatch fails; log structured `tracing::warn!` instead.
4. **Studio Activity Log & Cooldown Reset UI (`PlumeModels`, `PlumeClient`, `OutOfOfficeStudioSheetView.swift`)**:
   - Extend `OutOfOfficeModels.swift`, `OutOfOfficeL10n.swift`, and `PlumeClient+OutOfOffice.swift` with log entry decoding and `listOutOfOfficeLog` / `clearOutOfOfficeLog`.
   - Add a compact "Sent Auto-Replies & Cooldown" section inside `OutOfOfficeStudioSheetView.swift` listing recent senders with relative timestamps, per-sender "Reset Cooldown" button, and "Clear All" button (with 100% EN/ZH parity and Reduce-Motion compliance).

## Safety Invariants

- Never auto-reply during initial folder sync (`highest_uid == 0`), on already-existing messages, on read/muted/draft/OTP messages, or in `--demo` mode.
- Always record cooldown timestamp *before* calling outbox enqueue so retries or parallel syncs cannot double-send.
- Strictly preserve `#![forbid(unsafe_code)]`, header CR/LF sanitization, and deterministic idempotency keys (`ooo:<account>:<msg_id>`).
- Keep every modified `.rs` and `.swift` file at or below 800 lines (test files ≤ 1,000 lines).
- Zero new third-party Swift dependencies.

## Out of Scope

- Rich HTML vacation signatures (plain text `render_ooo_reply` remains authoritative).
- Server-side Sieve/Gmail Vacation API remote configuration sync.
