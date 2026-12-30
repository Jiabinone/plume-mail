# 01: Private Local Message Notes (SQLite Persistence, JSON-RPC & Reader Sticky Note Card)

**What to build:** End-to-end private local message notes that let users view, create, edit, and delete local-only annotations directly inside the macOS message reader, backed by SQLite schema v11, daemon JSON-RPC (`notes.get`, `notes.upsert`, `notes.delete`, `notes.list`), and pre-seeded `--demo` notes.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Acceptance Criteria

- [ ] `plume-core` defines `MessageNote` and deterministic validation (trims whitespace, rejects empty `message_id` or empty content, enforces 4,000 Unicode character limit) under `#![forbid(unsafe_code)]`.
- [ ] `plume-store` migrates idempotently to schema v11 (`message_notes` table with `ON DELETE CASCADE` to `messages(id)`) and implements `get_message_note`, `upsert_message_note`, `delete_message_note`, and bounded `list_message_notes`.
- [ ] `plume-protocol` and `plume-daemon` expose `notes.get`, `notes.upsert`, `notes.delete`, and `notes.list` JSON-RPC methods with proper error handling (no non-test `.unwrap()`/`panic!`), and `--demo` seeds at least 2 realistic private notes on demo messages.
- [ ] `PlumeModels` and `PlumeClient` provide `MessageNote`, `MessageNoteDraftState`, self-contained 100% EN/ZH `MessageNoteL10n`, and `PlumeAPIClient` note RPC methods with zero third-party Swift dependencies.
- [ ] `MessageDetailView` and `MessageNoteCardView` render a warm Atelier note card (with "Local only · Never sent" badge, inline editor, `⌘↩` save, `Esc` cancel, delete action, character counter, Reduce-Motion compliance, and message-switch race/cancellation guard) plus a toolbar toggle button.
- [ ] Rust unit/store tests and Swift unit tests (`MessageNoteTests`) pass, and Zero-Hijack `--demo` UI QA passes in Light/Dark × EN/ZH.
