# Local EML/MBOX Archive Import (`plume import`, `archive.import` RPC & macOS Data Sovereignty UI)

## Problem Statement

Plume Mail already supports exporting messages to `.eml` and `.mbox`, inspecting archives offline, and running vault-safe backups/restores via CLI. However, users migrating from Apple Mail, Thunderbird, Gmail Takeout, or saving standalone `.eml` receipts and legal records still have **no way to import `.eml` or `.mbox` archives into Plume's local SQLite + FTS5 archive**. Without local import, data sovereignty is only one-way (export-only), and users cannot search or reference archived emails alongside their live accounts.

## Solution

Add an end-to-end, local-first **EML/MBOX Archive Import** pipeline across the Rust engine, CLI, and native macOS SwiftUI client:

1. **Core Archive Parser & Splitter (`plume-core`)**: Pure `#![forbid(unsafe_code)]` RFC 4155 MBOX splitter (handling `From ` envelope separators, `>From ` unescaping, CRLF/LF normalization, and strict size/message-count bounds) plus deterministic deduplication key derivation (`Message-ID` header or SHA-256 content fallback).
2. **Daemon JSON-RPC (`archive.import`) & Store Persistence**: Reuses existing SQLite `messages`, `message_bodies`, and `messages_fts` tables (zero schema migration risk). Parses raw RFC 5322 messages via `mail-parser`, sanitizes HTML with `ammonia`, runs local security/OTP/triage classification, creates/uses the target local folder (default `Archive/Imported`), deduplicates idempotently against existing messages in the target account, supports `dry_run` preview mode, emits `MessagesChanged` on commit, and provides a built-in interactive demo sample import in `--demo` mode.
3. **CLI (`plume import`)**: Supports importing a single `.eml` file, a directory of `.eml` files, or an `.mbox` file with `--account`, `--folder`, `--format auto|eml|mbox`, `--dry-run`, and `--json` output, with strict path/symlink safety checks and bounded payload limits.
4. **Native macOS UI (Settings → Privacy)**: Adds a Plume Atelier **Local Archive Import** section inside `PrivacyPolicyDashboardView` allowing users to pick `.eml`/`.mbox` files via `NSOpenPanel`, choose target account and folder, run a dry-run preview (showing parsed, duplicate, and invalid counts), execute import, or test with a one-click sample archive in `--demo` mode — with 100% EN/ZH localization parity.

## User Stories

1. As a user migrating from Apple Mail or Gmail Takeout, I want to import an `.mbox` archive into a local folder in Plume Mail so that all my historical emails become instantly searchable via FTS5.
2. As a user archiving standalone `.eml` receipts or contracts, I want to import one or more `.eml` files without syncing them back to an external IMAP server.
3. As a cautious user, I want a dry-run preview before importing so that I can see how many messages will be added, how many are duplicates, and whether any entries are malformed.
4. As a user re-importing an updated export, I want duplicate messages (matching `Message-ID` or deterministic content hash) to be safely skipped rather than duplicated.
5. As a privacy-conscious user, I want imported HTML emails to pass through Plume's `ammonia` sanitizer and phishing/tracker analysis automatically so imported mail is just as safe as synced mail.
6. As an AI Agent or power user, I want `plume --json import <path> --account <id> [--folder ...] [--dry-run]` to return structured counts and per-item diagnostics without exposing any credentials.
7. As a macOS desktop user, I want a native Import `.eml`/`.mbox` section in Settings → Privacy with clear EN/ZH copy and `--demo` sample import support so I can import archives without touching the terminal.

## Implementation Decisions

- **Pure Core Splitter & Contracts (`plume-core`)**:
  - Introduce `archive_import` module with `ArchiveImportFormat` (`Auto`, `Eml`, `Mbox`), `ArchiveImportLimits` (default max 32 MiB raw input, max 500 messages per RPC batch), `SplitMboxResult`, and `ArchiveImportReport` (`imported_count`, `duplicate_count`, `failed_count`, `total_scanned`, `folder_path`, `dry_run`, `errors: Vec<ArchiveImportItemError>`).
  - Auto-detection inspects file extension/format hint and checks for RFC 4155 `From ` envelope lines; `>From ` lines inside MBOX bodies are unescaped per RFC 4155.
  - Deterministic fallback `message_id_header`: when an imported message lacks a `Message-ID` header, compute `<plume-import-<sha256-prefix>@local.plume>` from the raw message bytes so repeated imports remain idempotent.
- **Zero-Migration Store Integration (`plume-store`)**:
  - Add idempotent local import helpers on the store actor (`import_local_messages` / `has_message_by_header_id`) that ensure the target folder exists in `folders`, check `(account_id, message_id_header)` for duplicates, allocate unique local negative/synthetic UIDs (never colliding with positive remote IMAP UIDs), upsert `messages` + `message_bodies` + `messages_fts`, and return exact imported/duplicate counts.
  - Imported messages are marked local-only (not pushed to remote servers and not enqueued into the offline mutation queue).
- **Daemon RPC & Demo Support (`plume-protocol`, `plume-daemon`)**:
  - Add `archive.import` JSON-RPC method accepting `account_id`, `folder_path` (validated, non-empty, no control chars or `..` segments; defaults to `Archive/Imported`), `format` (`auto` | `eml` | `mbox`), `payload_base64` (bounded to decoded size limit before decoding), `filename` (optional hint), and `dry_run: bool`.
  - In `--demo` mode, also support an optional `use_demo_sample: bool` flag that runs the exact same parsing/sanitization/deduplication pipeline against a built-in 2-message bilingual RFC 5322 MBOX sample so users and UI QA can exercise dry-run and real import interactively without external files.
  - Emit `DaemonEvent::MessagesChanged` after non-dry-run imports with `imported_count > 0`.
- **CLI (`plume-cli`) & Agent Skill**:
  - Add `plume import <path> --account <id> [--folder Archive/Imported] [--format auto|eml|mbox] [--dry-run]`.
  - Reject symlinks escaping/invalid paths and oversized files cleanly before base64 encoding; for directories of `.eml` files, iterate sorted `.eml` files deterministically within bounded batch limits and aggregate the report.
  - Update `skills/plume/SKILL.md` with `plume import` usage and safety notes.
- **macOS SwiftUI Integration (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - Add `ArchiveImportModels.swift` and self-contained `ArchiveImportL10n.swift` (100% EN/ZH key and format-specifier parity).
  - Add `PlumeClient+ArchiveImport.swift` and `AppStore+ArchiveImport.swift` extensions (zero edits to `AppStore.swift`).
  - Add `ArchiveImportSectionView.swift` embedded inside `PrivacyPolicyDashboardView.swift` (Settings → Privacy) with account picker, folder input, file picker (`NSOpenPanel` filtered to `.eml` / `.mbox`), dry-run preview badge, import action button, demo sample import button (shown in `--demo` mode), and clear result/error feedback.

## Testing Decisions

- **Rust Unit & Integration Tests**:
  - `plume-core`: MBOX splitting with multiple messages, `>From ` unescaping, CRLF/LF handling, malformed/empty payloads, size & message-count cap enforcement, deterministic fallback `Message-ID` hashing.
  - `plume-store`: Inserting imported messages into an existing account, FTS5 searchability of imported bodies, duplicate skipping on re-import, non-collision of local synthetic UIDs.
  - `plume-daemon`: `archive.import` RPC end-to-end (dry-run vs commit, invalid account, oversized payload rejection, `use_demo_sample` idempotency).
  - `plume-cli`: Argument parsing, file/directory validation, and JSON report formatting.
- **Swift Unit Tests (`ArchiveImportTests.swift`)**:
  - JSON decoding/encoding of `ArchiveImportReport` and `ArchiveImportItemError`.
  - Folder path validation & client-side file size guard.
  - 100% EN/ZH key and placeholder parity for `ArchiveImportL10n`.
- **Visual UI QA**:
  - Verify Settings → Privacy (`--open-settings privacy --demo`) in Light/Dark and EN/ZH via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Uploading imported `.eml`/`.mbox` messages back to remote IMAP/Gmail/Graph/JMAP servers.
- Importing encrypted PGP/S-MIME archives or PST/OST Outlook binary databases.
- Modifying the SQLite schema version.
