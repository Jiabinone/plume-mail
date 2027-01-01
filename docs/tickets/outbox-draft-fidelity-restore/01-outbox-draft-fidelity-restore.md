# Ticket 01: Outbox Draft Restore Fidelity Hardening

- **ID**: `outbox-draft-fidelity-restore-01`
- **Spec**: `docs/specs/outbox-draft-fidelity-restore.md`
- **Cleanup target**: `[21]` from `CLOSING_CLEANUP_QUEUE`
- **Complexity**: `standard`
- **Touches UI**: `false`

## Owned Paths
- `apple/Sources/PlumeClient/PlumeClient+Messages.swift`
- `apple/Sources/PlumeApp/State/AppStore+OutboxRecovery.swift`
- `apple/Sources/PlumeModels/OutboxRecoveryL10n.swift`
- `apple/Tests/PlumeModelsTests/OutboxRecoveryTests.swift`

## Tasks
1. In `apple/Sources/PlumeClient/PlumeClient+Messages.swift`:
   - Add a `DraftSaveParams: Encodable, Sendable` (or `public struct` so `PlumeModelsTests` can assert JSON encoding directly) containing `account_id`, `replace_uid`, `to`, `cc`, `bcc`, `subject`, `text_body`, `html_body`, `in_reply_to`, and `references`.
   - Extend `PlumeAPIClient.saveDraft(...)` with defaulted parameters: `htmlBody: String? = nil`, `inReplyTo: String? = nil`, `references: [String] = []`.
   - Keep existing 5- to 7-argument call sites source-compatible (do not edit `AppStore+Compose.swift`).
2. In `apple/Sources/PlumeModels/OutboxRecoveryL10n.swift`:
   - Add `outbox.recovery.toast.restored_draft_attachments_kept` in both `en` and `zh-Hans`:
     - EN: `"Saved draft text & headers; kept failed item to preserve %lld attachment(s)"`
     - ZH-Hans: `"已保存正文与回复头至草稿箱；已保留原失败记录以防 %lld 个附件丢失"`
   - (Optional tiny helper `shouldDiscardAfterDraftRestore(attachmentsCount:)` can sit alongside existing pure helpers if helpful, keeping changes minimal and strictly inside owned files.)
3. In `apple/Sources/PlumeApp/State/AppStore+OutboxRecovery.swift`:
   - In `restoreFailedOutboxToDraft(id:)`, pass `htmlBody: req.htmlBody`, `inReplyTo: req.inReplyTo`, and `references: req.references` to `client.saveDraft(...)`.
   - Guard `discardOutbox`: only call `_ = try? await client.discardOutbox(outboxId: id)` when `req.attachments.isEmpty`.
   - When `req.attachments` is empty, show `outbox.recovery.toast.restored_draft`; otherwise show `OutboxRecoveryL10n.format("outbox.recovery.toast.restored_draft_attachments_kept", localeCode: effectiveLocaleCode, Int64(req.attachments.count))`.
4. In `apple/Tests/PlumeModelsTests/OutboxRecoveryTests.swift`:
   - Add tests verifying `DraftSaveParams` encodes `html_body`, `in_reply_to`, and `references` accurately (and omits/nulls `html_body` / `in_reply_to` cleanly when nil).
   - Add tests verifying `outbox.recovery.toast.restored_draft_attachments_kept` exists and formats properly in both `en` and `zh-Hans`.
   - Add tests verifying the empty-vs-non-empty attachment restore policy.

## Verification
- `bash scripts/check-file-lines.sh`
- `swift test --package-path apple --disable-xctest --filter OutboxRecovery`
- `swift build --package-path apple`
- Confirm `AppStore+Compose.swift` compiles unchanged.
