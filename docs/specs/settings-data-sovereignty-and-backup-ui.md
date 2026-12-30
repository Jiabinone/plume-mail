# Native Settings Data Sovereignty Studio (Vault-Safe Metadata Backup, Dry-Run Restore & MBOX Export)

## Problem Statement

Plume Mail's CLI supports MBOX/EML export and vault-safe backup/restore, but macOS desktop users have no native GUI in Settings to inspect their local configuration assets (mail rules, custom labels, saved views, reply templates, domain trust policies), create a SHA-256-verified vault-safe metadata backup, dry-run verify and restore a backup file, or export a mailbox to a standard RFC 4155 `.mbox` archive via native macOS file panels.

## Solution

Add a native **Data Sovereignty & Backup** studio card inside **Settings → General** (`DataSovereigntyView`), built with zero third-party Swift dependencies (using Apple's built-in `CryptoKit` for SHA-256 verification and `AppKit` `NSSavePanel`/`NSOpenPanel` for native file dialogs):

1. **Live Metadata Summary**: Displays live counts of local Rules, Custom Labels, Saved Views, Reply Templates, and Domain Trust Policies directly from the daemon (fully populated in `--demo` mode).
2. **Vault-Safe Backup (`.json`)**: Exports all non-credential metadata into a deterministic, versioned JSON envelope signed with a SHA-256 integrity digest — explicitly excluding all passwords, app passwords, OAuth tokens, and vault keys.
3. **Verify & Dry-Run Restore**: Opens a `.json` backup via `NSOpenPanel`, verifies the SHA-256 integrity digest and schema version before touching any state, shows an inline Dry-Run preview diff (exact counts of new vs existing items per category), and applies an idempotent restore only after user confirmation.
4. **RFC 4155 MBOX Export (`.mbox`)**: Lets users choose an account (or All Accounts) and export messages to a standards-compliant `.mbox` file with `From ` escaping (`>From `), CRLF/header-injection sanitization, live progress, and task cancellation.

## User Stories

1. As a Plume Mail user who values data sovereignty, I want to see a summary of my local rules, labels, saved views, reply templates, and domain trust policies in Settings → General, so I know what my vault-safe backup protects.
2. As a user migrating to a new Mac or safeguarding my workflow, I want a one-click "Create Vault-Safe Backup" button that saves a SHA-256-verified `.json` file containing zero passwords or OAuth tokens.
3. As a user restoring a backup, I want Plume Mail to verify the SHA-256 checksum first and reject tampered, truncated, or unsupported-version files with a clear error message.
4. As a user restoring a valid backup, I want to see a Dry-Run preview showing how many rules, labels, saved views, templates, and domain policies will be added or updated before I click "Apply Restore".
5. As a user archiving emails for long-term storage or compliance, I want to export an account's messages to a standard RFC 4155 `.mbox` file via macOS Save Panel, with progress feedback and the ability to cancel.
6. As a user exporting messages whose body lines start with `From `, I want Plume Mail to escape them as `>From ` and sanitize header newlines so the resulting `.mbox` file parses cleanly in every standard mail client.
7. As a user running `--demo --open-settings general`, I want the Data Sovereignty & Backup card to display realistic counts and clean Light/Dark × EN/ZH layout without truncation or clipping.
8. As a bilingual user (English / Simplified Chinese), I want 100% EN/ZH localization parity across every title, summary chip, button, dry-run diff row, and status/error banner.

## Implementation Decisions

- **Pure Codec & Formatter (`VaultSafeBackupCodec.swift`)**:
  - Uses Apple's built-in `CryptoKit` (`SHA256`) to compute and verify canonical payload digests (`JSONEncoder` with `[.sortedKeys, .withoutEscapingSlashes]`).
  - Defines `VaultSafeBackupEnvelope` (`schemaVersion: Int`, `createdAtTs: Int64`, `appVersion: String`, `sha256: String`, `payload: VaultSafeBackupPayload`) containing `rules`, `labels`, `savedSearches`, `replyTemplates`, and `domainPolicies` — structurally incapable of serializing credentials.
  - Provides `computeRestorePlan(backup:existing:)` returning per-category `toAdd` and `toUpdate` counts for Dry-Run preview.
  - Provides `MboxArchiveFormatter.formatMessage(_:)` producing RFC 4155-compliant `From <addr> <asctime>\n` entries with `>From ` body escaping and header CR/LF stripping to prevent header injection.
- **Typed RPC Extension (`PlumeClient+DataSovereignty.swift`)**:
  - Reuses existing daemon JSON-RPC endpoints (`rules.list`/`rules.upsert`, `labels.list`/`labels.upsert`, `saved_searches.list`/`saved_searches.upsert`, `templates.list`/`templates.upsert`, `security.list_policies`/`security.upsert_policy`, `messages.list`/`messages.read`) without modifying `PlumeClient.swift` or adding new Rust endpoints.
- **Settings UI (`DataSovereigntyView.swift` in `SettingsView.swift`)**:
  - Renders a compact, well-proportioned Plume Atelier card in **Settings → General** with metadata count chips, Vault-Safe Backup / Verify & Restore / Export MBOX actions, inline Dry-Run restore confirmation card, cancellable export progress bar, and Reduce-Motion compliance.
- **Self-Contained Localization (`DataSovereigntyL10n.swift`)**:
  - 100% EN/ZH key and format-placeholder parity verified by unit tests, zero edits to shared `Localizable.strings`.

## Testing Decisions

- Unit tests in `DataSovereigntyBackupTests.swift`:
  - Round-trip `encodeBackup` → `decodeAndVerify` succeeds and preserves all 5 metadata collections.
  - Tampering with any byte of the serialized payload fails SHA-256 verification with a typed `.checksumMismatch` error.
  - Unsupported `schemaVersion` fails with `.unsupportedSchemaVersion`.
  - Encoded JSON contains zero credential fields (`password`, `access_token`, `refresh_token`, `secret`).
  - `computeRestorePlan` accurately counts new vs existing items across all 5 categories.
  - `MboxArchiveFormatter.formatMessage` formats valid `From ` separator, escapes leading `From ` lines in body to `>From `, and strips `\r`/`\n` from header values.
  - 100% EN/ZH key and format-placeholder parity in `DataSovereigntyL10n`.
- Visual QA via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) on `--demo --open-settings general` across Light/Dark × EN/ZH.

## Out of Scope

- Importing `.mbox`/`.eml` files back into SQLite or remote IMAP servers (separate feature).
- Exporting raw credentials or Vault master keys (strictly prohibited by Plume Mail security invariants).
- Third-party Swift packages.
