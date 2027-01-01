# Outbox Draft Restore Fidelity Hardening

## Problem
When a failed outbox message is restored to Drafts via `AppStore.restoreFailedOutboxToDraft(id:)`:
1. `PlumeAPIClient.saveDraft(...)` only forwards `account_id`, `replace_uid`, `to`, `cc`, `bcc`, `subject`, and `text_body`, even though `DraftRequest` (`crates/plume-core/src/types/message.rs`) and `drafts.save` (`crates/plume-daemon/src/rpc/compose.rs`) already accept and persist `html_body`, `in_reply_to`, and `references`. As a result, rich HTML bodies and reply-threading metadata are silently dropped during recovery.
2. `drafts.save` currently writes `attachments: vec![]` into SQLite because `DraftRequest` does not carry attachment references yet. However, `restoreFailedOutboxToDraft(id:)` unconditionally calls `discardOutbox(outboxId: id)` after `saveDraft`, which silently destroys the outbox record holding any failed-send attachments.

## Goals
1. Extend `PlumeAPIClient.saveDraft(...)` in `apple/Sources/PlumeClient/PlumeClient+Messages.swift` with optional defaulted parameters:
   - `htmlBody: String? = nil` → `html_body`
   - `inReplyTo: String? = nil` → `in_reply_to`
   - `references: [String] = []` → `references`
   Existing call sites (e.g. `AppStore+Compose.swift`) must remain 100% source-compatible without modification.
2. Factor a small internal `Encodable` request payload helper (or keep the struct testable via `PlumeClient` or pure encoding helper) so unit tests verify the exact snake_case JSON keys sent over RPC (`html_body`, `in_reply_to`, `references`).
3. Update `AppStore.restoreFailedOutboxToDraft(id:)` in `apple/Sources/PlumeApp/State/AppStore+OutboxRecovery.swift` to:
   - Forward `htmlBody: req.htmlBody`, `inReplyTo: req.inReplyTo`, and `references: req.references`.
   - Check `req.attachments.isEmpty`:
     - When empty: discard the failed outbox item as before and show `outbox.recovery.toast.restored_draft`.
     - When non-empty: keep the failed outbox item (do **not** call `discardOutbox`) so attachment references are not lost, and show a localized warning toast `outbox.recovery.toast.restored_draft_attachments_kept` (formatted with the attachment count).
4. Add matching EN and ZH-Hans localization strings in `apple/Sources/PlumeModels/OutboxRecoveryL10n.swift` for `outbox.recovery.toast.restored_draft_attachments_kept`.
5. Add focused unit tests in `apple/Tests/PlumeModelsTests/OutboxRecoveryTests.swift` covering:
   - `OutboxDraftRestorePlan` / draft save payload encoding with `html_body`, `in_reply_to`, and `references`.
   - Decision helper verifying `shouldDiscardOutbox` is `true` when attachments are empty and `false` when attachments are present.
   - EN/ZH parity for the new localization key.

## Non-Goals
- Do not modify `crates/plume-core` `DraftRequest` or `crates/plume-daemon/src/rpc/compose.rs` to persist attachment uploads on drafts (separate future schema/protocol work).
- Do not touch `AppStore+Compose.swift` or any SwiftUI view files.
- Do not add third-party Swift dependencies.

## Acceptance Criteria
- `saveDraft` remains backward-compatible with all existing callers.
- `restoreFailedOutboxToDraft(id:)` forwards `htmlBody`, `inReplyTo`, and `references`.
- Restoring a failed outbox item that has `attachments` preserves the failed outbox entry instead of discarding it and displays the localized attachment-preserved toast.
- All modified files stay well under line limits (source ≤ 800, test ≤ 1,000).
- `swift test --package-path apple --disable-xctest --filter OutboxRecoveryTests` and `swift build --package-path apple` succeed cleanly (or full compile + targeted tests).
