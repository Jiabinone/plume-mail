# Personalized Mail Merge Studio (CSV/Contacts → Live Preview → Staggered Idempotent Outbox)

## Problem Statement

Founders, recruiters, team leads, and community organizers frequently need to send individualized 1-on-1 emails to 5–100 recipients (investor updates, candidate outreach, customer check-ins, event invitations) where each recipient receives a personalized subject and body without exposing other addresses in CC/BCC. Today, macOS email clients lack native Mail Merge, forcing users onto fragile browser extensions or ad-hoc scripts that risk duplicate sends or broken formatting.

Plume Mail already possesses a two-phase idempotent `Outbox` (`send.enqueue` with `idempotency_key`, `undo_secs`, and `send_at_ts` scheduled dispatch) and local contact autocomplete. Combining these with a pure-Swift local Mail Merge Studio unlocks a flagship power-user workflow with zero third-party dependencies.

## Solution

Add a native **Personalized Mail Merge Studio** accessible directly from the Compose Window footer toolbar (`ComposeWindowView+Toolbar.swift`):

1. **Pure-Swift Mail Merge Engine (`MailMergeEngine`)**:
   - **RFC 4180 CSV & TSV Parser**: Parses pasted text or imported `.csv`/`.tsv` files cleanly (supporting quoted fields, embedded commas/newlines, escaped `""`, BOM stripping, and UTF-8 Chinese/English headers).
   - **Automatic Column Detection & Validation**: Auto-detects the recipient email column (`email`, `e-mail`, `to`, `邮箱`, `收件人`), validates email syntax, deduplicates recipients (case-insensitive), enforces a safe batch cap (`maxRecipients = 100`), and surfaces per-row validation warnings.
   - **Template Rendering (`{{variable}}` & `{{variable|fallback}}`)**: Scans the current Compose subject and body for `{{key}}` placeholders, renders personalized subject & body per recipient, and reports any missing variable values before sending so users never accidentally ship `"Hi {{name}}"`!
   - **Deterministic Idempotency & Staggered Pacing**: Generates a deterministic `idempotencyKey` per `(batchId, rowIndex, normalizedEmail)` and computes staggered `sendAtTs` timestamps (configurable pacing: Immediate with Undo Window, or +5s / +15s / +30s per recipient) so recipients queue safely through Plume's existing `send.enqueue` Outbox.
   - **Demo Sample Dataset**: Provides 4 realistic bilingual contacts (`demoSampleCsv(localeCode:)`) so users and reviewers can test the entire Mail Merge flow in `--demo` mode in one click.

2. **Native Atelier Mail Merge Sheet (`ComposeMailMergeSheetView`)**:
   - Triggered by a compact `ComposeMailMergeButton` in `ComposeWindowView+Toolbar.swift`.
   - **Source Bar**: Import `.csv` (`NSOpenPanel`), Paste CSV/TSV editor, Pick from recent `ContactAutocompleteStore` contacts, or **Load Demo Sample** (highlighted in `--demo` mode).
   - **Variable Chips**: Displays detected columns as clickable chips (`{{name}}`, `{{company}}`, `{{role}}`) to copy/insert placeholders, plus missing-variable warning badges.
   - **Live Per-Recipient Preview (`◀ 1 / N ▶`)**: Shows exact rendered `To`, `Subject`, and `Body` for any selected recipient, flagging unresolved placeholders in warning amber.
   - **Safe Staggered Enqueue**: Pacing picker (`Undo Window` / `+5s` / `+15s` / `+30s`), explicit recipient count confirmation, real-time enqueue progress bar, and per-recipient result list (`Queued` / `Skipped` / `Failed`) via existing `store.client.sendMessage(...)` (respecting active `fromAccountId`, `htmlBody` when Markdown mode is active, and `undoSecs`).

3. **Bilingual Localization (`MailMergeL10n`)**:
   - Self-contained EN & ZH dictionary with 100% key and format-specifier parity.

## User Stories

1. As a founder or recruiter, I want to paste or import a CSV of recipients and preview every individualized email before sending, so each person gets a personal 1-on-1 message without CC/BCC leaks.
2. As a careful sender, I want missing `{{variable}}` values flagged per recipient before I click Send, so I never send broken placeholders.
3. As a user sending 20 personalized emails, I want staggered scheduling (+5s/+15s/+30s) through Plume's idempotent Outbox so my provider doesn't rate-limit me and I can still cancel from Scheduled/Outbox if needed.
4. As a reviewer in `--demo` mode, I want a one-click "Load Demo Recipients" button so I can verify parsing, variable chips, live preview, and dry-run/enqueue immediately.

## Technical Constraints & File Boundaries

- Zero third-party Swift dependencies; zero Rust changes required (reuses existing `send.enqueue` RPC and two-phase idempotent Outbox).
- All new files strictly ≤ 800 lines; `ComposeWindowView+Toolbar.swift` stays well under 800 lines (currently 439 lines).
- Respect `plumePalette` Light/Dark tokens and `accessibilityReduceMotion`.
