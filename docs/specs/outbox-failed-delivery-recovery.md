# Outbox Failed-Delivery Diagnostics & Recovery Console

## Problem Statement

Plume Mail persists outgoing sends in SQLite's `outbox` table and transitions unrecoverable SMTP/API errors to `OutboxStatus::Failed` with `last_error`. However, there is currently a critical reliability gap:

1. `list_outbox(pending_only: true)` **silently excludes `failed` rows**, so when users open the **Scheduled / Outbox** view after a transient error, auth expiry, or recipient rejection, their unsent email effectively disappears.
2. There are **no RPC endpoints or store operations** to retry a failed send (`outbox.retry`), discard a failed send (`outbox.discard`), or inspect the full original `SendRequest` payload to restore it into Compose/Drafts (`outbox.get_request`).
3. Users receive raw transport error strings with no actionable classification (authentication vs network/timeout vs recipient rejected vs message/attachment too large vs rate limit).

## Solution

Deliver a full-stack (Rust + SwiftUI) **Outbox Failed-Delivery Diagnostics & Recovery Console** with strict backward compatibility:

1. **Store Operations (`crates/plume-store/src/ops/outbox.rs` & `lib.rs`)**:
   - Keep `list_outbox(pending_only)` behavior unchanged so existing callers stay 100% compatible.
   - Add `retry_outbox(conn, outbox_id, now_ts) -> StoreResult<OutboxItem>`: allowed only from `OutboxStatus::Failed` (returns `StoreError::InvalidState` otherwise); resets `status = 'queued'`, clears `last_error = NULL`, `undo_until_ts = NULL`, `send_at_ts = NULL`, updates `updated_at_ts`.
   - Add `discard_outbox(conn, outbox_id) -> StoreResult<OutboxItem>`: allowed only from `Failed` or `Canceled` (returns `StoreError::InvalidState` otherwise); deletes the row and returns the deleted snapshot so UI/events stay consistent.
   - Add `get_outbox_request(conn, outbox_id) -> StoreResult<(OutboxItem, SendRequest)>`: returns the item plus full deserialized `SendRequest` (including `to`, `cc`, `bcc`, `subject`, `text_body`, `html_body`, `in_reply_to`, `references`, `account_id`) so the client can restore an unsent email into Drafts/Compose without losing a single word.
   - Expose async wrappers on `StoreHandle` in `crates/plume-store/src/lib.rs` (716 lines — keep concise, ~25 lines added, staying well under 800).
2. **Daemon JSON-RPC (`crates/plume-daemon/src/rpc/compose.rs` & `rpc/mod.rs`)**:
   - Route three new methods in `rpc/mod.rs`: `outbox.retry`, `outbox.discard`, `outbox.get_request` (each parsing a local `#[derive(Deserialize)] struct OutboxIdParam { outbox_id: OutboxId }` inside `compose.rs`, keeping `plume-protocol` untouched and blast radius minimal).
   - Emit `DaemonEvent::OutboxUpdated` on `outbox.retry` and `emit_counts(state)` on `outbox.retry` / `outbox.discard`.
   - Note: In `--demo` mode, `outbox.retry` should transition cleanly to `queued` (or immediately update the item so UI reflects the retried state deterministically without attempting live SMTP).
3. **Demo Seeding (`crates/plume-daemon/src/demo/mod.rs`)**:
   - Seed 2 realistic `failed` outbox entries alongside the existing scheduled send:
     - One auth failure: `535 5.7.8 Authentication credentials invalid — token expired`
     - One transient network timeout: `421 Connection timed out waiting for smtp.example.com:465`
   - Use `enqueue_outbox` + `update_outbox_status(..., OutboxStatus::Failed, Some(...), now)` so `--demo --view scheduled` immediately showcases both scheduled items and failed-delivery recovery UI.
4. **Swift Models, Diagnostics & L10n (`PlumeModels/`)**:
   - `OutboxRecoveryModels.swift`: deterministic `OutboxFailureCategory` classifier (`authentication`, `networkTimeout`, `recipientRejected`, `messageTooLarge`, `rateLimited`, `serverTemporary`, `unknown`) producing icon name, severity tint kind, localized diagnosis title, and actionable hint (e.g., "Reconnect account in Settings → Accounts" vs "Safe to retry now" vs "Check recipient address"); plus `OutboxQueuePartition` helper splitting `outboxItems` into `failed` vs `activePending`.
   - `OutboxRecoveryL10n.swift`: 100% EN/ZH-Hans key and placeholder parity.
5. **Client & State (`PlumeClient+OutboxRecovery.swift`, `AppStore+OutboxRecovery.swift`)**:
   - Client methods: `retryOutbox(outboxId:)`, `discardOutbox(outboxId:)`, `getOutboxRequest(outboxId:)`.
   - Store extension: `refreshOutboxWithFailures()` fetching `listOutbox(pendingOnly: false)` and keeping `failed` + pending active items (`undoWindow | scheduled | queued | sending | sent`), plus `retryFailedOutbox(id:)`, `discardFailedOutbox(id:)`, `restoreFailedOutboxToDraft(id:)` (calls `getOutboxRequest`, saves a real draft via existing `saveDraft` RPC with full recipients/subject/body, and discards or keeps the failed record as feedback toast confirms).
6. **UI (`OutboxRecoveryBannerView.swift`, `MessageDetailView+States.swift`, `MessageListView.swift`)**:
   - `OutboxRecoveryBannerView.swift`:
     - Compact summary strip at top of Scheduled/Outbox list showing failed count (danger tint) + one-click **Retry All Failed** button.
     - Rich recovery diagnostic card for `MessageDetailView+States.swift` when a `.failed` outbox item is selected: classified diagnosis badge, raw transport error (monospaced, selectable, collapsible), attempt count, **Retry Send**, **Restore to Draft**, and **Discard** buttons (with loading spinners and confirmation on discard).
   - Minimal edits to `MessageListView.swift` (762 lines — keep additions ≤ 15 lines so it stays ~775 lines < 800!): mount `OutboxFailedSummaryBar` and `.task(id: store.selection)` calling `store.refreshOutboxWithFailures()` when `selection == .smart(.scheduled)`, plus render danger status pill for `.failed` rows.

## Non-Goals

- No silent automatic infinite background retry loops (retries are explicit or capped; avoids duplicate sends and spam blocks).
- No modification to `crates/plume-protocol/src/params.rs` or existing `list_outbox(pending_only: true)` semantics.

## Verification Plan

- Rust tests in `crates/plume-store/src/ops/tests/messages_and_outbox.rs`: `retry_outbox` state guard & reset, `discard_outbox` state guard & deletion, `get_outbox_request` payload fidelity, and `list_outbox(pending_only)` backward compatibility.
- `cargo clippy --workspace --all-targets -- -D warnings` (or targeted crates: `plume-store`, `plume-daemon`).
- Swift unit tests in `OutboxRecoveryTests.swift`: error classifier accuracy across all 7 categories, `OutboxQueuePartition` ordering, and 100% EN/ZH localization parity.
- `bash scripts/check-file-lines.sh`.
- Post-merge UI QA in `--demo --view scheduled` across Light/Dark & EN/ZH-Hans.
