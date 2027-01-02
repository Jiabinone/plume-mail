# Spec: Translation & Bilingual Reading UX Hardening

## Background & Goals
Four cohesive translation & bilingual UX polish items in `CLOSING_CLEANUP_QUEUE` directly affect everyday cross-language reading, inbox scanning, and glossary management. Closing them in a single focused cleanup pass unifies the end-to-end translation experience across Plume Mail without introducing any third-party packages or crossing file-size redlines:

1. **Per-Sender Reading Language/Tone Profile Integration**: `SenderLanguageProfileStore.shared.profile(for:)` already persists per-sender `preferredTranslationTarget`, `translationTone`, and `autoTranslateForeign` (with realistic `--demo` seeded profiles such as `david@partner.dev`), but the reader auto-translation scheduler and streaming AI translation launcher do not read it yet.
2. **Batch Inbox List Translation Resilience**: `InboxListTranslationController` batches up to 6 messages using `[SEG N]` markers; if an external LLM omits markers for some or all items in a batch, those rows remain untranslated instead of falling back to bounded single-item translation.
3. **Selection-Anchored Floating Pill Positioning**: `ReaderTextSelection` already captures `normalizedAnchorX` and `normalizedAnchorY` from WebKit's selection rect, yet `MessageDetailView+SelectionTranslate.swift` pins the compact pill bar to fixed `.topTrailing`.
4. **Glossary Inline Editing & JSON Portability**: `TranslationGlossaryStore` already exposes `updateEntry(id:source:target:preserveOriginal:note:)`, yet `TranslationGlossarySheetView` only supports add/toggle/delete and lacks inline editing and JSON import/export.

## Functional Design

### 1. Per-Sender Language & Tone Profile Integration in Reader Auto-Translation
- **`AppStore+Messages.swift`**:
  - Import `PlumeProductivityKit` (already declared as a dependency of `PlumeAppCore` in `apple/Package.swift`).
  - Before resolving auto-translation on a freshly loaded non-draft message, ensure demo seeds are initialized via `SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(isDemo: isDemoMode || launchDemoMode, localeCode: effectiveLocaleCode)`.
  - Read `let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)`.
  - Merge `senderProfile` with `SenderPreferenceResolver.resolve(...)`:
    - Explicit per-sender `SenderPreference.autoTranslate` (`true`/`false`) still takes precedence when explicitly set; otherwise, if `senderProfile.autoTranslateForeign` is `true`, treat `effectiveGlobalAutoTranslate = true` so foreign emails from that sender automatically translate even when global auto-translate is off (while still respecting `manuallyDismissedTranslationMessageId == id`).
    - Prefer `senderProfile.resolvedTargetLanguage ?? resolved.targetLanguage` as the auto-translation target language.
    - Pass `toneOverride: senderProfile.translationTone.mappedTranslationTone` into `requestTranslation(...)`.
- **`AppStore+AIAndTranslation.swift` & `AppStore+TranslationStream.swift`**:
  - Extend `requestTranslation(for:target:engine:toneOverride:forceRefresh:)` with `toneOverride: TranslationTone? = nil` (backward-compatible default).
  - When `target == nil` or `toneOverride == nil`, also inspect `SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)` (after demo sync) so even manual clicks on "Translate" honor the sender's saved `preferredTranslationTarget` (when `target == nil` and different from detected source language) and `translationTone.mappedTranslationTone` (when `toneOverride == nil`).
  - Pass the resolved `effectiveTone = toneOverride ?? senderTone ?? activeTranslationTone` into `translationCacheKey(messageId:engine:target:tone:)` and `startStreamingAiTranslation(...)`, and reflect `activeTranslationTone = effectiveTone` in memory during that email's translation without overwriting the user's global `UserDefaults` default tone.

### 2. Single-Item Retry Fallback in `InboxListTranslationController`
- In `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`:
  - After decoding a batch response via `ListTranslationEngine.decodeBatchPayload(...)`, determine `decodedIds = Set(decodedRows.map(\.messageId))` and `missingItems = items.filter { !decodedIds.contains($0.messageId) }`.
  - If `!missingItems.isEmpty`, run a bounded sequential single-item fallback for each item in `missingItems` (checking `!Task.isCancelled && generation == syncGeneration && isEnabled` before and after each call):
    - Call `store.client.aiTranslateText(subject: item.subject, body: item.snippet, targetLanguage: target.aiLanguageCode)`.
    - Construct `ListRowTranslation(messageId: item.messageId, targetLanguage: target, sourceLanguageCode: item.sourceLanguageCode, translatedSubject: ..., translatedSnippet: ...)` trimming whitespace and keeping fallback subject/snippet safe if one field is empty.
    - Cache the row in `translationsByKey`, persist via `persistRowTranslation`, and update `translatedCount`.
    - If a single-item retry fails with `AiBriefingHelper.isNotConfiguredError`, set `needsAiConfig = true` and stop; for transient per-item errors, record `lastError` and continue remaining items or exit cleanly without crashing or dropping already-translated rows.

### 3. Dynamic Selection-Rect Anchoring for Reader Selection Overlay
- In `apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`:
  - Wrap the overlay in a `GeometryReader` inside `selectionTranslateOverlay(_ detail:)` (keeping the hidden `⌥⌘L` keyboard shortcut button active regardless of layout).
  - Compute viewport-clamped coordinates using `activeSelection.normalizedAnchorX` and `activeSelection.normalizedAnchorY`:
    - For `.compactBar`: estimate bar size (`width ~ 276pt`, `height ~ 38pt`), anchor horizontally near `anchorX * geo.size.width` clamped to `[margin + halfW, max(margin + halfW, geo.size.width - margin - halfW)]`, and place slightly above `anchorY * geo.size.height - 28` (flipping below `anchorY * geo.size.height + 28` when near the top edge `< 56pt`), clamped vertically within `[margin + halfH, max(margin + halfH, geo.size.height - margin - halfH)]`.
    - For `.expandedCard`: estimate card width (`min(440, geo.size.width - 32)`) and dock smoothly near the selection horizontally while clamping within safe inset margins (`16pt`), or top-trailing when the reading pane is compact (`geo.size.width < 620`), so the expanded card never clips off-screen.
  - Keep transitions smooth with `PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)`.

### 4. Glossary Inline Row Editing & JSON Import/Export
- **`apple/Sources/PlumeModels/TranslationGlossaryStore+Portability.swift`** *(new file)*:
  - Define a clean, versioned `TranslationGlossaryTransferPayload` (`version: Int = 1`, `exportedAtTs: Int64`, `entries: [TranslationGlossaryEntry]`).
  - Extend `TranslationGlossaryStore` with:
    - `exportEntriesJSON() -> String?` (pretty-printed, sorted keys JSON encoding of `TranslationGlossaryTransferPayload`).
    - `@discardableResult func importEntriesJSON(_ rawJSON: String) -> Result<Int, TranslationGlossaryImportError>`: supports both the wrapped `TranslationGlossaryTransferPayload` format and a bare `[TranslationGlossaryEntry]` JSON array; merges entries case-insensitively by `source` (updating existing rules or inserting new ones), persists if not demo-isolated, and returns the count of imported/updated entries.
  - Add `public enum TranslationGlossaryPortabilityL10n` with 100% EN / ZH-Hans key parity for inline edit buttons, Save/Cancel labels, Export JSON, Import JSON, and success/error feedback messages.
- **`apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView+Editing.swift`** *(new file)* & **`TranslationGlossarySheetView.swift`**:
  - Add inline editing state (`editingEntryId: UUID?`, `editSource`, `editTarget`, `editNote`, `editPreserveOriginal`) to `TranslationGlossarySheetView`.
  - Add a subtle pencil icon button next to the trash button on each glossary row; tapping it expands an inline edit row inside that card with source, "Keep original" checkbox, target (when not preserve-original), note, Cancel, and Save buttons wired to `glossaryStore.updateEntry(...)`.
  - Add compact **Import JSON** and **Export JSON** toolbar buttons in the presets/actions strip:
    - **Export JSON**: opens macOS native `NSSavePanel` (`allowedContentTypes = [.json]`, default filename `plume-glossary.json`) and writes `exportEntriesJSON()`, displaying feedback in `presetFeedback`.
    - **Import JSON**: opens macOS native `NSOpenPanel` (`allowedContentTypes = [.json]`), reads UTF-8 text, calls `importEntriesJSON(...)`, and displays imported count or localized parse error in `presetFeedback`.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; use pure SwiftUI + AppKit (`NSSavePanel` / `NSOpenPanel` / `UniformTypeIdentifiers`).
- Never pollute real `UserDefaults` during `--demo` mode (both `SenderLanguageProfileStore` and `TranslationGlossaryStore` already guard persistence when demo-isolated; preserve that invariant).
- Keep all `.swift` files strictly `<= 800` lines.
- High-speed delivery mode: do not add or run unit test suites (`swift test`); verify with `bash scripts/check-file-lines.sh` and `swift build --package-path apple --disable-index-store -debug-info-format none`.
