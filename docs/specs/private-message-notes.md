# Private Local Message Notes

## Problem Statement

Heavy email users frequently need to attach private context, reminders, or decisions to specific emails — such as *"Waiting on finance sign-off before replying"*, *"Reimbursed on 2026-12-28"*, or *"Key takeaway: approve Option B after Q1"*. Today, users either forward the email to themselves, keep scattered notes in an external app, or risk typing private comments into a draft that might accidentally be sent to external recipients. Plume Mail currently has no way to store private, local-only notes directly on a message.

## Solution

Add **Private Local Message Notes** as a first-class, local-only annotation layer persisted in Plume's SQLite database and surfaced directly inside the macOS message reader. Notes live strictly on the local machine (or the user's self-hosted Plume node), are never transmitted over SMTP/IMAP/API providers, and survive app restarts. Users can view, add, edit, or delete a note on any email via a dedicated toolbar action or an Atelier warm-paper note card in the message detail header area, with full EN/ZH localization and pre-seeded `--demo` notes ready to inspect immediately.

## User Stories

1. As a heavy email user, I want to attach a private local note to any email, so that I can record context, decisions, or next steps without risking sending it to anyone.
2. As a privacy-conscious user, I want a clear visual indicator ("Local only · Never sent") on every note card, so that I am always confident my annotations stay strictly on my device.
3. As a reader reviewing an email that already has a private note, I want the note to appear immediately as a clean, scannable card above the message body, so that I never miss my own prior context.
4. As a reader on an email without a note, I want a single-click "Add Note" toolbar button in the message header, so that I can start jotting context in under a second without cluttering emails that have no notes.
5. As a keyboard-focused user, I want to press `⌘↩` inside the note editor to save immediately and `Esc` to cancel editing, so that annotating emails fits my fast triage workflow.
6. As a user editing a long note, I want a subtle character counter and a deterministic upper bound (4,000 Unicode characters), so that notes remain fast, bounded, and predictable.
7. As a user who clears a note or clicks Delete, I want the note to be removed cleanly from SQLite and the card to collapse away, so that stale notes never linger.
8. As a user who permanently deletes an email, I want its associated local note to be automatically cleaned up via foreign-key cascade, so that no orphaned rows remain in the database.
9. As a user switching rapidly between emails in the list, I want stale note fetches to be cancelled or ignored via message-ID / generation guards, so that one email's note never flashes onto another email.
10. As a user running Plume in `--demo` mode (Light/Dark, EN/ZH), I want realistic pre-seeded private notes on demo emails, so that I can experience viewing, editing, and creating notes immediately.
11. As a user with Reduce Motion enabled, I want note card expand/collapse and save-confirmation transitions to respect `accessibilityReduceMotion`, so that motion remains calm and accessible.
12. As a local automation or CLI consumer, I want JSON-RPC endpoints (`notes.get`, `notes.upsert`, `notes.delete`, `notes.list`) on the daemon, so that private notes follow Plume's unified local-first engine architecture.

## Implementation Decisions

- **Pure Domain Model (`plume-core`)**:
  - Define `MessageNote` (`message_id`, `content`, `created_at_ts`, `updated_at_ts`) under `#![forbid(unsafe_code)]`.
  - Provide deterministic validation & normalization: trim leading/trailing whitespace, reject empty content on upsert (or treat empty content via explicit validation error), enforce `MAX_NOTE_CHARS = 4000` counted by Unicode scalar values (`chars().count()`), and reject empty `message_id`.
- **SQLite Persistence (`plume-store`, Schema v11)**:
  - Add idempotent migration to `schema_version = 11` creating `message_notes`:
    ```sql
    CREATE TABLE IF NOT EXISTS message_notes (
        message_id TEXT PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE,
        content TEXT NOT NULL,
        created_at_ts INTEGER NOT NULL,
        updated_at_ts INTEGER NOT NULL
    );
    CREATE INDEX IF NOT EXISTS idx_message_notes_updated ON message_notes(updated_at_ts DESC);
    ```
  - Implement `get_message_note(message_id)`, `upsert_message_note(message_id, content)` (verifies message exists, preserves `created_at_ts` on update, updates `updated_at_ts`), `delete_message_note(message_id) -> bool`, and `list_message_notes(limit)` (bounded, ordered by `updated_at_ts DESC`).
- **Protocol & Daemon RPC (`plume-protocol`, `plume-daemon`)**:
  - Add typed RPC request structs and handlers:
    - `notes.get` (`{ message_id }`) -> `Option<MessageNote>`
    - `notes.upsert` (`{ message_id, content }`) -> `MessageNote`
    - `notes.delete` (`{ message_id }`) -> `{ deleted: bool }`
    - `notes.list` (`{ limit? }`) -> `Vec<MessageNote>` (clamped to `1..=500`, default `100`)
  - Seed 2 realistic bilingual-friendly private notes on existing demo messages in `--demo` mode (e.g., on the top urgent/work demo email and a billing/travel demo email) without mutating real user databases.
- **Native SwiftUI Layer (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - Keep zero third-party Swift dependencies.
  - Add `MessageNote` Codable/Sendable model, pure draft-state helper (`MessageNoteDraftState`: dirty check, remaining chars, over-limit guard, save enablement), and self-contained `MessageNoteL10n` (100% EN/ZH key & placeholder parity, isolated from `Localizable.strings` to keep ownership strictly disjoint).
  - Add `PlumeAPIClient` extension (`getMessageNote`, `upsertMessageNote`, `deleteMessageNote`, `listMessageNotes`).
  - Build `MessageNoteCardView` in Plume Atelier style: warm subtle paper-tinted card (`borderSubtle`, soft warm accent), "Local only · Never sent" lock badge, read mode with relative/formatted updated timestamp + Edit/Delete buttons, and inline editor mode with `TextEditor`, character counter, Cancel (`Esc`), and Save (`⌘↩`), fully compliant with `accessibilityReduceMotion` and Light/Dark palettes.
  - Integrate into `MessageDetailView` via a compact toolbar Note button (highlighted when a note exists) and `.task(id: detail.summary.id)` loader with cancellation & `detail.summary.id` staleness check so switching messages rapidly never displays a stale note.

## Testing Decisions

- **Rust Unit & Store Tests**:
  - Test `MessageNote` validation (empty content, whitespace-only, exact 4,000 CJK/emoji char boundary, 4,001 rejection, empty `message_id`).
  - Test SQLite v11 migration idempotency, upsert create-vs-update (`created_at_ts` preserved, `updated_at_ts` advanced), delete returning `true`/`false`, `list_message_notes` ordering & limit clamping, and `ON DELETE CASCADE` when parent message is deleted.
  - Test daemon RPC dispatch for `notes.get`, `notes.upsert`, `notes.delete`, `notes.list`, including nonexistent `message_id` error handling and `--demo` pre-seeded notes.
- **Swift Unit Tests**:
  - Test `MessageNote` JSON decoding (snake_case fields), `MessageNoteDraftState` boundary conditions (whitespace, dirty detection, 4,000-char Unicode/CJK counting, over-limit guard).
  - Test `MessageNoteL10n` 100% EN/ZH key & format-placeholder parity and non-empty strings.
- **Visual UI QA**:
  - Zero-Hijack Peekaboo capture of `MessageDetailView` in `--demo` mode across Light/Dark × EN/ZH showing the pre-seeded note card and editor state, scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Syncing private notes across external IMAP/Gmail/Graph/JMAP servers (notes are intentionally local-only).
- Rich-text / Markdown formatting or file attachments inside notes (plain UTF-8 text keeps notes fast and distraction-free).
- Modifying `AppStore.swift` or `Localizable.strings` (handled directly via `store.client` and self-contained `MessageNoteL10n`).
