# Compose Completeness: Attachments, BCC & Per-Account Signatures

## Problem Statement

Plume Mail already supports multi-account IMAP/SMTP/Gmail/Graph/JMAP sync, AI summarization, AI streaming compose polish, offline translation, smart triage, snooze/follow-up, and subscription management. However, everyday outbound email still lacks three baseline capabilities:

1. **No outbound attachments in the macOS Compose UI or local Unix socket RPC**: Although the Rust SMTP sender and remote HTTP upload route partially exist, local Unix socket clients have no `attachments.upload` RPC, `ComposeWindowView` has no file picker, drag-and-drop, or attachment strip, and `send.enqueue` does not strictly validate `OutboxAttachmentRef` paths against the daemon's `uploads/` directory. Furthermore, Gmail API, Microsoft Graph, and JMAP `send_message` paths currently ignore `cc`, `bcc`, and `attachments`.
2. **No BCC (盲抄 / 密送) field in Compose**: `SendRequest` and `DraftRequest` already include `bcc`, yet `ComposeDraftState`, `PlumeClient`, and `ComposeWindowView` omit BCC completely.
3. **No per-account email signature**: Users managing multiple accounts (e.g., Work Gmail, Personal iCloud, QQ) cannot configure a signature per account or have it automatically inserted and cleanly swapped when changing the From account.

## Solution

Deliver an end-to-end, local-first, security-hardened Compose Completeness upgrade across Rust and Swift:

- **Secure attachment upload & multi-protocol delivery**: Add `attachments.upload` (JSON-RPC for local socket & remote) and `attachments.delete` (cleanup when user removes an attachment before sending), harden `send.enqueue` to resolve every attachment strictly by validated `upload_id` inside `uploads_dir` (never trusting client-supplied filesystem paths) with a 25 MB total payload guard, persist attachment metadata into the local Sent copy before temp cleanup, and bring Gmail API, Microsoft Graph, and JMAP send paths to parity for CC, BCC, and attachments.
- **Native macOS Compose Attachments & BCC**: Add a subtle paperclip button in the Compose bottom toolbar, drag-and-drop file attachment onto the compose window, attachment pill strip (icon, filename, formatted size, remove button, total size feedback), and a compact collapsible `密送 / Bcc` toggle beside `抄送 / Cc` with full recipient validation, draft save, and Undo-Send restoration.
- **Per-Account Signature with Smart Swap**: Add optional `signature` to `AccountConfig`, expose a multi-line signature editor in Settings → Accounts (edit/add), automatically insert the selected account's signature into new/reply/forward drafts, cleanly replace only the signature block when switching the From account, and keep AI Polish scoped strictly to the message body (preserving the trailing signature intact).

## User Stories

1. As a daily email user, I want to click an attach button in the Compose window and select one or more files from Finder, so that I can send PDFs, documents, and images without leaving Plume Mail.
2. As a macOS user, I want to drag and drop files directly onto the Compose window, so that attaching screenshots or documents feels native and effortless.
3. As a user attaching files, I want to see an attachment strip showing each file's name, size, and a remove button, so that I can verify what will be sent and remove mistakes before sending.
4. As a user attaching large files, I want clear validation when a single file or total attachment payload exceeds 25 MB, so that sending does not fail silently later in the background outbox.
5. As a security-conscious user, I want the daemon to ignore any client-supplied local file path in `send.enqueue` and only read files uploaded into its managed `uploads/` directory by validated `upload_id`, so that a malicious or malformed RPC payload can never exfiltrate arbitrary local files.
6. As a user sending an email with attachments, I want the Sent folder copy to immediately display the attachment badge and filenames, so that I can confirm what I sent.
7. As a user with Gmail API, Microsoft Graph, or JMAP accounts (in addition to IMAP/SMTP), I want CC, BCC, and attachments to be delivered faithfully across all supported protocols.
8. As a user emailing a group privately, I want a clean, unobtrusive `Bcc` toggle on the `Cc` row that expands a `Bcc` recipient field when needed (and stays hidden when empty), so that the compose header remains uncluttered.
9. As a user who clicks "Undo" during the send undo window, I want my `Bcc` recipients and pending attachments to be preserved if the compose window is restored, so that I do not have to re-enter or re-attach them.
10. As a user managing multiple accounts, I want to configure a custom plain-text signature per account in Settings → Accounts, so that my work and personal emails automatically sign off appropriately.
11. As a user composing a new email, reply, or forward, I want the selected account's signature to be inserted automatically with a clean `-- ` separator, so that I do not retype my sign-off.
12. As a user switching the From account while composing, I want Plume Mail to cleanly swap the previous account's signature for the new account's signature without duplicating signatures or deleting my drafted message body.
13. As a user using AI Polish on a draft that includes an account signature, I want AI Polish to rewrite only my drafted message body while preserving my trailing signature unchanged.

## Implementation Decisions

- **Authoritative Upload Security Contract (`plume-daemon`)**:
  - Add RPC methods `attachments.upload` (`{ filename, content_type, data_base64 }`) and `attachments.delete` (`{ upload_id }`).
  - Enforce a strict 25 MB decoded byte limit per upload and 25 MB combined attachment limit per `SendRequest`.
  - Sanitize `filename` (strip directory components, path separators, CR/LF, control chars; default `"attachment.bin"`).
  - Validate `upload_id` as a strict lowercase UUID/hex-hyphen token (`[a-zA-Z0-9_-]`, no `.` or `/` or `\`) and canonicalize against `state.uploads_dir`.
  - In `send.enqueue`, ALWAYS recompute `att.path` from `state.uploads_dir.join(&att.upload_id)`, verify the file exists and is a regular file (not a symlink escaping `uploads_dir`), and reject missing/oversized attachments before persisting to outbox.
  - Keep existing `POST /api/attachments/upload` HTTP endpoint using the exact same filename sanitization and size validation helper.
  - In `scheduler::record_local_sent_copy`, record `AttachmentMeta` (filename, content_type, size_bytes from file metadata before `cleanup_attachments`) so local Sent copies reflect sent attachments.
- **Multi-Protocol Delivery Parity**:
  - `plume-smtp`: already supports `cc`, `bcc`, `attachments` via `lettre`. Keep behavior and add unit tests for BCC + attachment MIME construction.
  - `plume-gmail`: replace raw string concatenation with proper RFC 5322 / MIME construction including `From`, `To`, `Cc`, `Bcc`, `In-Reply-To`, `References`, `Subject` (UTF-8 safe), plain/HTML body, and base64-encoded attachment parts.
  - `plume-graph`: populate `ccRecipients`, `bccRecipients`, and `attachments` (`#microsoft.graph.fileAttachment` with base64 `contentBytes`) in the Graph `sendMail` JSON payload.
  - `plume-jmap`: include `cc`, `bcc`, `inReplyTo`, `references` in `Email/set`; when attachments are present, upload blobs via the JMAP session `uploadUrl` and attach them in `attachments` (or return a clear protocol error if session lacks `uploadUrl`).
- **Per-Account Signature (`plume-core`, `plume-store`, `PlumeModels`, `SettingsView`)**:
  - Add `#[serde(default)] pub signature: Option<String>` to `AccountConfig` (backward-compatible JSON deserialization — no SQLite table migration required because `accounts.config_json` stores serialized `AccountConfig`).
  - Also expose `signature: Option<String>` in `AccountInfo` (read-only summary sent to Swift via `accounts.list`) so Compose immediately knows every account's configured signature without extra round-trips!
  - In Swift `PlumeModels`, create a pure, deterministic `ComposeSignatureHelper` module with explicit delimiter handling (`"\n\n-- \n"`):
    - `applyInitialSignature(body: String, signature: String?) -> String`
    - `swapSignature(in body: String, from oldSignature: String?, to newSignature: String?) -> String`
    - `splitBodyAndSignature(_ body: String, signature: String?) -> (editableBody: String, trailingSignatureBlock: String)` (used by AI Polish to polish only `editableBody` and re-attach `trailingSignatureBlock` on apply!).
- **Compose UX & Visual Restraint (`ComposeWindowView`)**:
  - Follow `plume-atelier-ui-redesign` craft standards: quiet borders, zero visual clutter.
  - **BCC**: Do not show an empty `密送` row by default. Show a subtle `+ 密送` / `+ Bcc` pill button at the trailing edge of the `抄送` row; clicking it reveals the `密送` row (or auto-reveals if `composeState.bcc` is non-empty).
  - **Attachments**: Add a subtle paperclip icon button in the bottom compose action bar (left of `AI 润色` / `翻译`) with an optional small badge count when attachments exist. When attachments are present, render a compact horizontal wrapping/scrollable attachment pill strip directly above the bottom action bar (showing file type SF Symbol, filename, formatted byte size, upload spinner if uploading, and remove `×` button). Support `.onDrop(of: [.fileURL], ...)` across the compose window with a quiet indigo dashed drop-target outline while dragging.
  - **Draft & Undo Restoration**: Pass `bcc` in `drafts.save` and `send.enqueue`; pass uploaded `OutboxAttachmentRef`s in `send.enqueue`. Note: during undo window, `cleanup_attachments` has not yet run (it runs only after real/demo delivery), so cancelling undo preserves uploaded temp files for re-sending. When removing an attachment in Compose, delete the uploaded temp file via `attachments.delete` (best-effort) unless it's still referenced by an active undo toast.

## Testing Decisions

- **Public seams tested (strict TDD, Red→Green)**:
  1. **Rust `plume-daemon` RPC & Scheduler seam**: Test `attachments.upload` (valid upload, >25MB reject, filename sanitization), `attachments.delete` (valid delete, path traversal reject), `send.enqueue` (rejects forged `path` traversal, rejects missing `upload_id`, rejects total >25MB, rewrites `att.path` to `uploads_dir/<upload_id>`), and Sent copy recording `has_attachments == true` + `AttachmentMeta`.
  2. **Rust `plume-smtp` / `plume-gmail` / `plume-graph` / `plume-jmap` sender seams**: Unit/mock-server tests verifying `cc`, `bcc`, and file attachments are faithfully serialized/transmitted by each protocol sender.
  3. **Rust `plume-core` & `plume-store` AccountConfig seam**: Legacy account JSON without `signature` deserializes to `None`; saving `signature` round-trips cleanly through `accounts.upsert`, `accounts.get`, and `accounts.list` (`AccountInfo.signature`).
  4. **Swift `PlumeModels` seam**: Tests for `AccountInfo` / `AccountConfig` legacy & explicit `signature` decoding, `ComposeAttachment` formatting/size validation, `ComposeSignatureHelper` (initial insert, swap A→B, swap A→nil, swap nil→B, idempotency, user-edited body preservation, AI polish split/rejoin), plus EN/ZH localization key parity & zero orphaned keys.
  5. **Swift `PlumeClient` Unix-socket contract seam**: Tests verifying `uploadAttachment`, `deleteAttachment`, `saveDraft` (with `bcc`), and `enqueueSend` (with `bcc` + `attachments`) round-trip exact JSON-RPC wire contracts over real `AF_UNIX` sockets.
  6. **Visual QA seam**: Build & install `/Applications/Plume Mail.app` and score Compose (with attachments/BCC/signature) and Settings Accounts screenshots via `decision-gate` (`ui-qa`).

## Out of Scope

- Rich-text / WYSIWYG HTML formatting toolbar (bold/italic/inline `cid:` images embedded mid-paragraph).
- Persisting un-sent attachment binaries inside IMAP `\Drafts` folder (drafts save text + recipients including BCC; attachments remain attached to the active compose session and outbox).
- Per-alias multiple signatures per single account (one signature per account covers 95%+ of use cases cleanly).

## Further Notes

- Existing `scheduler::spawn_scheduler` already garbage-collects orphan files in `uploads_dir` older than 24 hours, so abandoned compose sessions never leak disk space.
- All new UI strings must have exact `en.lproj` and `zh-Hans.lproj` parity.
