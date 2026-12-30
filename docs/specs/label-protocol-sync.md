## Problem Statement

Custom color labels in Plume Mail currently live strictly in local SQLite, and SQLite's built-in `LOWER()` / `COLLATE NOCASE` only fold ASCII characters (so non-ASCII Unicode labels like `Équipe` vs `équipe` do not match case-insensitively in SQL queries). Users on IMAP and Gmail accounts want their custom labels to sync cleanly across devices without risking server errors or command injection.

## Solution

1. **Full Unicode Case-Insensitive Folding in SQLite**: Enable `rusqlite` `functions` + `collation` features and register deterministic Rust `unicode_lower(text)` and `UNICODE_NOCASE` on every database connection so `labels` queries and `label:` search match non-ASCII Unicode names identically to Swift.
2. **Bidirectional IMAP Keywords & Gmail User Labels Sync**:
   - Define RFC 3501-safe IMAP keyword encoding/decoding (`$plume_<slug>` / `$plume_u_<hex>`) in `plume-core::labels`.
   - Extend `FetchedMessage` with `remote_labels: Vec<String>` and `MailBackend` with default no-op `sync_message_labels(...)`.
   - Implement inbound & outbound label sync in `plume-imap` (`UID STORE +/-FLAGS.SILENT` with strict atom validation) and `plume-gmail` (`GET /labels`, `POST /labels`, `POST /messages/{id}/modify` with UID/RFC822 Message-ID resolution).
   - Wire daemon inbound sync (idempotent local label creation & attachment on sync) and outbound best-effort sync on `messages.set_labels` / `messages.batch_set_labels` (never failing local labeling when offline or unsupported by server).

## User Stories

1. As a user with Unicode custom labels like `Équipe` or `Übersicht`, I want `label:équipe` in search to match `Équipe` case-insensitively and duplicate label creation to be prevented regardless of Unicode case.
2. As an IMAP user applying custom labels in Plume Mail, I want Plume to write RFC 3501-safe `$plume_*` keywords to the IMAP server and import them on other Plume devices automatically.
3. As a Gmail API user, I want my existing Gmail user labels to appear automatically in Plume Mail and label edits in Plume Mail to propagate via Gmail's `/messages/{id}/modify` API.
4. As a user working offline or on an IMAP server that disallows custom keywords, I want local labeling to succeed instantaneously without blocking or losing data.

## Implementation Decisions

- **SQLite Unicode Folding (`Cargo.toml`, `plume-store/src/schema.rs`, `ops.rs`)**: Enable `rusqlite` features `["bundled", "functions", "collation"]`; register `unicode_lower` (`SQLITE_UTF8 | SQLITE_DETERMINISTIC`) and `UNICODE_NOCASE` inside `initialize_schema`; use `unicode_lower(l.name) = unicode_lower(?)` in `search_messages` and `ORDER BY l.position ASC, unicode_lower(l.name) ASC` in `list_labels`.
- **IMAP Keyword Codec (`plume-core::labels`)**:
  - Pure ASCII safe slugs (`[a-z0-9_-]`, <= 32 chars) encode as `$plume_<slug>` only when bijective (strictly lowercase ASCII `[a-z0-9_-]` without leading `u_`), while mixed-case / spaces / Unicode names encode losslessly as `$plume_u_<lowercase-hex-utf8>` so decode is 100% bijective for ALL UTF-8 names (including Chinese `重要项目` and `Q4 Launch`) and strictly RFC 3501 `atom-char` compliant!
  - Validate decoded names with `validate_label_name` before accepting.
- **Gmail Label Sync (`plume-gmail`)**:
  - Filter system labels (`INBOX`, `SENT`, `DRAFT`, `TRASH`, `SPAM`, `STARRED`, `UNREAD`, `IMPORTANT`, `CHAT`, `CATEGORY_*`).
  - Cache `uid -> gmail_id` during `sync_folder` and fall back to `GET /messages?q=rfc822msgid:<id>` when `message_id_header` is provided.
  - Resolve/create user labels via `GET /labels` & `POST /labels` and mutate via `POST /messages/{id}/modify`.
- **Daemon Integration (`plume-daemon`)**:
  - Inbound in `sync_folder`: ensure remote labels exist in SQLite (preserving existing color/position) and merge onto synced messages.
  - Outbound in `messages.set_labels` / `messages.batch_set_labels`: compute added/removed label names and run best-effort `backend.sync_message_labels(...)` for real non-demo accounts.

## Testing Decisions

- **Rust**:
  - `plume-core::labels`: bijective roundtrip tests for ASCII, mixed-case, spaces, CJK, and emoji names; rejection of hostile/invalid atoms & system Gmail labels.
  - `plume-store`: Unicode `Équipe`/`équipe` duplicate rejection and `search_messages("label:équipe")` test.
  - `plume-imap`: unit test verifying atom validation & `UID STORE` keyword command formatting + inbound `Flag::Custom` extraction.
  - `plume-gmail`: mock HTTP test verifying inbound user-label hydration (ignoring system labels) and outbound `GET /labels` -> `POST /labels` -> `POST /messages/{id}/modify`.

## Out of Scope

- Two-way deletion/renaming of remote Gmail labels when deleting a local label in Plume (protects remote Gmail organization from accidental mass label deletion).
