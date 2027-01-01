# Ticket 01: Personalized Mail Merge Studio

## Goal
Implement the **Personalized Mail Merge Studio** end-to-end in `PlumeModels`, `PlumeApp`, and `PlumeModelsTests`, following `docs/specs/compose-mail-merge-studio.md`.

## Owned Files (Strict Scope)
- Create `apple/Sources/PlumeModels/MailMergeEngine.swift`
- Create `apple/Sources/PlumeModels/MailMergeL10n.swift`
- Create `apple/Sources/PlumeApp/Views/ComposeMailMergeSheetView.swift`
- Modify `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (wire `ComposeMailMergeButton` into footer toolbar)
- Create `apple/Tests/PlumeModelsTests/MailMergeTests.swift`

## Implementation Checklist
1. **Engine (`MailMergeEngine.swift`)**:
   - Define `MailMergeRecipient`, `MailMergeParseResult` (headers, emailColumn, recipients, duplicateCount, invalidRows), `MailMergeRenderedMessage` (recipient, subject, textBody, missingVariables, idempotencyKey, scheduledSendAtTs), and `MailMergePacing` (`immediateUndo`, `stagger5s`, `stagger15s`, `stagger30s`).
   - Implement RFC 4180 CSV/TSV parser (`parseTable(rawText:maxRecipients:)`) supporting quoted fields, embedded commas/newlines, escaped double-quotes, UTF-8 BOM stripping, and auto-detecting delimiter (`,` vs `\t`) and email column (`email`, `e-mail`, `to`, `邮箱`, `收件人`).
   - Implement `extractPlaceholders(from:)` and `renderBatch(batchId:subjectTemplate:bodyTemplate:recipients:pacing:now:)` supporting `{{key}}` and `{{key|fallback}}` (case-insensitive key match), flagging unresolved variables in `missingVariables`, and generating deterministic `idempotencyKey`.
   - Implement `demoSampleCsv(localeCode:)` with 4 realistic EN/ZH recipients.
2. **Localization (`MailMergeL10n.swift`)**:
   - Complete `enTable` and `zhHansTable` with `allKeys`, `string(_:localeCode:)`, and `format(_:localeCode:_:)`.
3. **SwiftUI Sheet & Toolbar Button (`ComposeMailMergeSheetView.swift` & `ComposeWindowView+Toolbar.swift`)**:
   - Export `ComposeMailMergeButton` and place it cleanly in `ComposeWindowView+Toolbar.swift` alongside `ComposeMeetingTimesButton`.
   - Build `ComposeMailMergeSheetView` (760×600 Atelier sheet) with:
     - Source bar: Import CSV (`NSOpenPanel`), Paste CSV/TSV text editor, Add from Contacts popover (`ContactAutocompleteStore`), and Load Demo Sample button.
     - Parsed recipient summary & clickable `{{column}}` placeholder pills (click to copy or insert into active subject/body).
     - Live Per-Recipient Preview (`◀ 1 / N ▶`) showing rendered To, Subject, Body, and amber warning badges for any missing variables.
     - Pacing picker (`Undo Window` / `+5s` / `+15s` / `+30s`) + safe Enqueue button calling `store.client.sendMessage(...)` sequentially with progress bar and per-recipient status (`Queued` / `Failed`).
     - Respect `plumePalette` Light/Dark tokens and `accessibilityReduceMotion`.
4. **Unit Tests (`MailMergeTests.swift`)**:
   - Test RFC 4180 CSV & TSV parsing (quoted commas, escaped quotes, multiline cells, UTF-8 BOM, Chinese headers).
   - Test email column auto-detection, deduplication, invalid row reporting, and `maxRecipients` cap.
   - Test `{{var}}` and `{{var|fallback}}` rendering, missing-variable detection, deterministic idempotency keys, and staggered `sendAtTs` scheduling.
   - Test `demoSampleCsv` and 100% EN/ZH `MailMergeL10n` key & format-specifier parity.

## Verification
- `swift test --package-path apple --filter MailMergeTests --disable-xctest`
- `bash scripts/check-file-lines.sh`
- `bash scripts/build-macos-app.sh --fast --install` + Zero-Hijack Peekaboo UI QA in Light/Dark & EN/ZH (`--demo --view unified_inbox`), scored with `decision-gate`.
