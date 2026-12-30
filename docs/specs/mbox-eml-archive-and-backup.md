# EML/MBOX Batch Export, Archive Inspector & Vault-Safe Backup/Restore CLI

## Problem Statement

Data sovereignty is a core promise of a local-first email client, yet Plume Mail currently only allows exporting a single message from the macOS UI. Power users, system administrators, and AI Agents have no way to batch-export a mailbox, folder, or search query into standard RFC 4155 `.mbox` or RFC 5322 `.eml` archives for offline archival or migration, cannot inspect/validate existing `.mbox`/`.eml` archives from the CLI, and cannot back up or restore their curated Plume productivity configuration (Smart Mail Rules, Saved Smart Views, Custom Labels, Reply Templates, Sender Preferences, and Trusted Senders) across machines without touching sensitive credential files.

## Solution

Extend `plume-cli` with three pure-Rust (`#![forbid(unsafe_code)]`), `--json`-ready data sovereignty workflows that strictly uphold Plume's **Zero Credential Exposure** invariant:

1. **`plume export`**: Batch-exports messages matching `--account`, `--folder`, `--smart`, or `--query` (fetched cleanly via the daemon's existing JSON-RPC API) into either:
   - A standards-compliant **RFC 4155 MBOX** file (`--format mbox --output <path.mbox>`) with proper `From ` separator lines, `>From ` body line escaping, and RFC 5322 header synthesis, or
   - A directory of individual **RFC 5322 `.eml`** files (`--format eml --output-dir <dir>`) accompanied by a `manifest.json` index containing message metadata and SHA-256 checksums.
2. **`plume archive inspect`**: Parses and validates any local `.mbox` file, `.eml` file, or `.eml` directory without requiring a running daemon, returning message count, date range, unique senders, malformed-record warnings, and SHA-256 digest (`--json` supported).
3. **`plume backup` & `plume restore`**: Exports and idempotently restores all non-credential user productivity state (Smart Mail Rules, Saved Smart Views, Custom Labels, Reply Templates, Sender Preferences, and Trusted Senders) as a versioned, SHA-256-verified JSON bundle via daemon JSON-RPC—supporting `--dry-run` preview on restore and strictly excluding passwords, OAuth tokens, and vault keys.

## User Stories

1. As a power user migrating or archiving my inbox, I want to run `plume export --format mbox --output inbox.mbox` to export my messages into a portable RFC 4155 MBOX file compatible with Thunderbird, Apple Mail, and mutt.
2. As a user archiving invoices or project threads, I want to run `plume export --format eml --query "has:attachment invoice" --output-dir ./invoices` to save individual `.eml` files alongside a checksummed `manifest.json`.
3. As an automation user or AI Agent, I want `plume --json export ...` to output structured JSON containing exported count, output path, total bytes, and SHA-256 digest.
4. As a user verifying a historical archive before migration, I want to run `plume archive inspect <path>` (with optional `--json`) to check message counts, date spans, top senders, and RFC 4155/5322 structural integrity offline.
5. As a user setting up a new Mac or Docker node, I want to run `plume backup --output plume-config.json` to snapshot all my rules, saved views, colored labels, reply templates, sender preferences, and trusted senders without ever exporting passwords or OAuth tokens.
6. As a user restoring my configuration on a target machine, I want `plume restore --input plume-config.json --dry-run` to validate the bundle's schema version and SHA-256 checksum and preview exactly what will be restored before making changes.
7. As a user running `plume restore --input plume-config.json`, I want restoration to be idempotent and report per-category restored counts in both human-readable and `--json` formats.
8. As an AI Agent consulting `skills/plume/SKILL.md`, I want clear documentation and safe examples for `export`, `archive inspect`, `backup`, and `restore`.

## Implementation Decisions

- **Pure-Rust MBOX & EML Engine (`crates/plume-cli/src/archive.rs`)**:
  - Implement RFC 5322 message synthesis from `MessageDetail` (sanitizing header CRLF injection, formatting `From`, `To`, `Cc`, `Subject`, `Date`, `Message-ID`, `In-Reply-To`, `References`, and `multipart/alternative` when both text and HTML bodies exist).
  - Implement RFC 4155 MBOX writer (`From <envelope> <asctime>` separator + `>From ` body line escaping) and streaming MBOX/EML reader/inspector returning `ArchiveInspectionReport`.
  - Use `sha2` (already in workspace dependencies) for SHA-256 digests; strictly `#![forbid(unsafe_code)]`.
- **Vault-Safe Backup & Restore (`crates/plume-cli/src/backup.rs`)**:
  - Define versioned `PlumeBackupBundle` (`schema_version: 1`, `exported_at_ts`, `sha256`, plus `rules`, `saved_searches`, `labels`, `templates`, `sender_preferences`, `trusted_senders`).
  - Verify integrity hash before applying restore; fail fast with a clear error on tampered or unsupported-version bundles.
  - Strictly communicate through daemon JSON-RPC (`rules.*`, `saved_searches.*`, `labels.*`, `templates.*`, `sender_prefs.*`, `privacy.*`), never touching vault or credential files.
- **CLI Subcommand Wiring (`crates/plume-cli/src/lib.rs`)**:
  - Add `export`, `archive inspect`, `backup`, and `restore` subcommands honoring the global `--json` flag and existing socket/HTTP connection options.
- **Agent Skill Documentation (`skills/plume/SKILL.md`)**:
  - Document the new archival and vault-safe backup/restore commands and their safety guarantees.

## Testing Decisions

- **Unit & Integration Tests (`crates/plume-cli/tests/archive_backup.rs`)**:
  - Test RFC 4155 MBOX round-trip (including `From ` body escaping, multiline/UTF-8 subjects, and multipart bodies) and `archive inspect` accuracy on both `.mbox` and `.eml` directories.
  - Test `PlumeBackupBundle` serialization, SHA-256 tamper detection, `--dry-run` preview, and mock-RPC backup/restore round-trip confirming zero credential fields are ever present.
  - Smoke-test `plume --json export` and `plume --json backup` against a live `--demo` daemon.

## Out of Scope

- Exporting or migrating encrypted mailbox passwords or OAuth2 refresh tokens (explicitly forbidden by Zero Credential Exposure).
- Uploading/appending imported `.mbox` messages back to remote IMAP/Gmail/Graph servers.
- macOS SwiftUI settings panels for batch export (handled purely via CLI in this ticket to keep scope clean and disjoint).

## Further Notes

- Filenames in batch `.eml` export must strip path separators and control characters to prevent path traversal from untrusted email subjects.
