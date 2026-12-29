# 02: Swift Models, Signature Engine, Client Upload/BCC Contract & Localization

**What to build:** Expose per-account signatures, outbound attachments, and BCC cleanly in `PlumeModels` and `PlumeClient`, including a deterministic signature management helper (initial insert, account switch swap, and AI-polish body/signature boundary splitting) and full EN/ZH localization keys.

**Blocked by:** 01: Secure Attachment Upload/Delete, Account Signature & Multi-Protocol Send Parity

**Status:** done

- [x] `AccountInfo` and `AccountConfig` (or account payload structs) decode/encode optional `signature` with backward-compatible defaults; `ComposeAttachment` and `OutboxAttachmentRef` models represent local pending/uploaded attachments with formatted size and 25 MB limit helpers.
- [x] `ComposeSignatureHelper` deterministically inserts initial signatures with a clean `-- ` separator, swaps signatures when switching accounts without clobbering user-edited body text or duplicating delimiters, and splits `(editableBody, trailingSignatureBlock)` so AI Polish preserves trailing signatures intact.
- [x] `PlumeAPIClient` supports `uploadAttachment(filename:contentType:data:)` (working for both local Unix socket via `attachments.upload` RPC and remote HTTP via `/api/attachments/upload`), `deleteAttachment(uploadId:)`, `saveDraft` with `bcc`, and `enqueueSend` with `bcc` and `attachments`.
- [x] Core client/model EN and ZH localization keys added in parity (`error.attachment_too_large`; UI-only keys intentionally deferred to Ticket 03 to preserve `localizationHasNoOrphanedKeys()`).
- [x] Unit tests and real `AF_UNIX` socket contract tests in `PlumeAppTests` verify models, `ComposeSignatureHelper`, and `PlumeAPIClient` round-trips cleanly.
