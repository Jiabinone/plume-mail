# 01: Secure Attachment Upload/Delete, Account Signature & Multi-Protocol Send Parity

**What to build:** Enable users (and clients over both local Unix socket and remote HTTP) to securely upload and delete outbound email attachments, send emails with CC, BCC, and attachments across SMTP, Gmail API, Microsoft Graph, and JMAP with strict `uploads_dir` path-traversal and 25 MB size enforcement, record attachment metadata in local Sent copies, and persist per-account signatures in `AccountConfig` / `AccountInfo`.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `AccountConfig` and `AccountInfo` support optional `signature: Option<String>` with backward-compatible deserialization (`#[serde(default)]`), round-tripping through `accounts.upsert`, `accounts.get`, and `accounts.list`.
- [x] `attachments.upload` and `attachments.delete` JSON-RPC endpoints work over Unix socket and HTTP RPC, enforcing 25 MB decoded byte limit, strict `upload_id` validation (no path traversal), and sanitized filenames (shared with `POST /api/attachments/upload`).
- [x] `send.enqueue` ignores any client-supplied `att.path`, validates `upload_id` strictly inside `state.uploads_dir`, verifies file existence and combined <= 25 MB size, rewrites `att.path` authoritatively, and rejects invalid/missing/oversized attachments.
- [x] Local Sent copy recording preserves sent `AttachmentMeta` (filename, content_type, size_bytes) and `has_attachments = true` before temporary uploaded files are cleaned up.
- [x] `plume-smtp`, `plume-gmail`, `plume-graph`, and `plume-jmap` faithfully include `cc`, `bcc`, and file attachments in outbound sends, verified by automated unit/mock-server tests.
- [x] All Rust workspace tests and `cargo clippy --workspace --all-targets -- -D warnings` pass cleanly.
