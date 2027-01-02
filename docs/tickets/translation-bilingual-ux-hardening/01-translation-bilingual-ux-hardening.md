# Ticket 01: Translation & Bilingual Reading UX Hardening

- **ID**: `translation-bilingual-ux-hardening-01`
- **Spec**: `docs/specs/translation-bilingual-ux-hardening.md`
- **Type**: Cleanup / Native SwiftUI & Translation Hardening (`is_cleanup: true`)
- **Owned Paths** (strictly confine edits to these files):
  - `apple/Sources/PlumeModels/TranslationGlossaryStore+Portability.swift` *(new)*
  - `apple/Sources/PlumeAppCore/State/AppStore+Messages.swift`
  - `apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift`
  - `apple/Sources/PlumeAppCore/State/AppStore+TranslationStream.swift`
  - `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`
  - `apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`
  - `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift`
  - `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView+Editing.swift` *(new)*

## Scope & Implementation Checklist

### Part A — Per-Sender Language & Tone Profile Integration (`PlumeAppCore`)
1. In `apple/Sources/PlumeAppCore/State/AppStore+Messages.swift`:
   - Add `import PlumeProductivityKit`.
   - In `loadMessageDetail`, right before calling `SenderPreferenceResolver.resolve(...)`:
     - Call `SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(isDemo: isDemoMode || launchDemoMode, localeCode: effectiveLocaleCode)`.
     - Read `let senderLangProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)`.
     - Pass `globalAutoTranslateForeign: autoTranslateForeignEmails || senderLangProfile.autoTranslateForeign` (so explicit `senderPref?.autoTranslate == false` or `manuallyDismissedTranslationMessageId == id` still overrides cleanly, while `senderLangProfile.autoTranslateForeign == true` enables auto-translation for that sender's foreign emails).
     - Resolve `let effectiveTarget = senderLangProfile.resolvedTargetLanguage ?? resolved.targetLanguage` and `let effectiveTone = senderLangProfile.translationTone.mappedTranslationTone`.
     - Pass `target: effectiveTarget, engine: resolved.engine, toneOverride: effectiveTone` to `requestTranslation(...)`.
2. In `apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift` and `AppStore+TranslationStream.swift`:
   - Add `import PlumeProductivityKit` where needed.
   - Update `requestTranslation(for:target:engine:toneOverride:forceRefresh:)` with default `toneOverride: TranslationTone? = nil`.
   - Read `SenderLanguageProfileStore.shared` (after `configureDemoModeIfNeeded`) for `detail.summary.from.address`:
     - When `target == nil`, if `senderProfile.resolvedTargetLanguage` is set and differs from `detectedSourceId` (same language-family check as `explicitSourceId`), use it as `resolvedTarget`; otherwise keep existing `EmailTranslationHelper.smartTargetLanguage(...)`.
     - Compute `let resolvedTone = toneOverride ?? senderProfile.translationTone.mappedTranslationTone ?? activeTranslationTone`.
     - Update in-memory `activeTranslationTone = resolvedTone` (without mutating `UserDefaults`) and pass `tone: resolvedTone` to `translationCacheKey(...)` and `startStreamingAiTranslation(...)`.
   - Ensure `translationCacheKey(messageId:engine:target:tone:)` defaults `tone` to `nil` (falling back to `activeTranslationTone`) so all existing call sites remain source-compatible.

### Part B — Single-Item Retry Fallback in `InboxListTranslationController` (`PlumeTriageUI`)
3. In `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`:
   - After `decodeBatchPayload(...)`, compute `let decodedIds = Set(decodedRows.map(\.messageId))` and `let missingItems = items.filter { !decodedIds.contains($0.messageId) }`.
   - Implement a private helper `retryMissingItemsIndividually(_ missingItems: [ListTranslationBatchItem], target: TranslationTargetLanguage, generation: UInt64, candidates: [MessageSummary], store: AppStore) async`:
     - Iterate `missingItems` while `!Task.isCancelled && generation == syncGeneration && isEnabled`.
     - Call `store.client.aiTranslateText(subject: item.subject, body: item.snippet, targetLanguage: target.aiLanguageCode)`.
     - Build `ListRowTranslation` from trimmed `res.translatedSubject` / `res.translatedBody` (only store when at least one non-empty translated field is produced), insert into `translationsByKey`, persist via `persistRowTranslation`, and refresh `translatedCount`.
     - On `AiBriefingHelper.isNotConfiguredError`, set `needsAiConfig = true`, `lastError = nil`, and break out; on other errors, record `lastError` and continue cleanly.

### Part C — Dynamic WebKit Selection-Rect Anchoring (`PlumeApp`)
4. In `apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`:
   - Update `selectionTranslateOverlay(_ detail:)` to wrap the floating `SelectionTranslatePopoverView` in a `GeometryReader` (while keeping the hidden `⌥⌘L` shortcut button outside or always mounted).
   - Add a pure coordinate helper `anchoredOverlayPosition(for selection: ReaderTextSelection, presentation: SelectionAssistPresentation, in size: CGSize) -> CGPoint`:
     - For `.compactBar`: clamp around `(selection.normalizedAnchorX * size.width, selection.normalizedAnchorY * size.height)` placing the pill ~28pt above the selection (or ~28pt below if within 56pt of the top edge), clamped within 16pt horizontal/vertical viewport margins assuming ~276×38pt compact pill bounds.
     - For `.expandedCard`: if `size.width >= 620`, anchor horizontally near `selection.normalizedAnchorX * size.width` and vertically near the selection with safe clamping for a ~440×280pt card; if narrower (`size.width < 620`), dock cleanly near top-trailing with 16pt inset.
   - Apply `.position(anchoredOverlayPosition(...))` with `PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)` so switching between compact bar and expanded card stays inside bounds.

### Part D — Glossary Inline Editing & JSON Import/Export (`PlumeModels` & `PlumeReaderUI`)
5. Create `apple/Sources/PlumeModels/TranslationGlossaryStore+Portability.swift`:
   - Define `public struct TranslationGlossaryTransferPayload: Codable, Sendable` (`version: Int`, `exportedAtTs: Int64`, `entries: [TranslationGlossaryEntry]`).
   - Define `public enum TranslationGlossaryImportError: Error, Sendable, Equatable` (`invalidJSON`, `emptyPayload`).
   - Extend `TranslationGlossaryStore` with `exportEntriesJSON() -> String?` and `@discardableResult public func importEntriesJSON(_ rawJSON: String) -> Result<Int, TranslationGlossaryImportError>` (accepts both `TranslationGlossaryTransferPayload` and raw `[TranslationGlossaryEntry]`, merges case-insensitively by `source`, skips blank sources, respects `isDemoIsolated` persistence guard).
   - Define `public enum TranslationGlossaryPortabilityL10n` with 100% EN / ZH-Hans parity for: edit button help/label, save/cancel, export JSON, import JSON, export success/failure, import success (`%d`), empty/invalid JSON errors.
6. Create `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView+Editing.swift` and wire into `TranslationGlossarySheetView.swift`:
   - Add inline edit `@State` fields (`editingEntryId`, `editSourceTerm`, `editTargetTerm`, `editNote`, `editPreserveOriginal`) to `TranslationGlossarySheetView` (make required state/helpers `internal` so the sibling extension accesses them cleanly).
   - Render an inline edit card (`inlineEditRow(_ entry:)`) when `editingEntryId == entry.id`, with source field, keep-original checkbox, target field (when `!editPreserveOriginal`), note field, Cancel, and Save (`glossaryStore.updateEntry(...)`).
   - Add an Edit (`pencil`) `PlumeIconButton` before the delete button on each glossary row.
   - Add compact **Import** (`square.and.arrow.down`) and **Export** (`square.and.arrow.up`) buttons in `searchAndPresetsBar` using `NSOpenPanel` / `NSSavePanel` (`UniformTypeIdentifiers.UTType.json`) and reporting feedback through `showPresetFeedback(...)`.
   - Keep `TranslationGlossarySheetView.swift` comfortably under 700 lines by placing the inline edit row and import/export handlers in `TranslationGlossarySheetView+Editing.swift`.

## Verification (High-Speed Mode — No Unit Tests)
- Do **not** write or run unit test suites (`swift test`).
- Verify strictly with:
  1. `bash scripts/check-file-lines.sh` (confirm every touched/new `.swift` file is `<= 800` lines)
  2. `swift build --package-path apple --disable-index-store -debug-info-format none` (zero compilation errors; check EN/ZH L10n key symmetry manually in `TranslationGlossaryPortabilityL10n`)
