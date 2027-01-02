# Ticket: swift-translation-reader-stream-and-hygiene-hardening-01

## Context & Goal
Close six concrete Swift translation, reader UX, streaming lifecycle, and file-size hygiene items from `CLOSING_CLEANUP_QUEUE` without overlapping any in-flight UI sheets:
1. Wire `SenderLanguageProfileStore.shared.profile(for:)` into reader auto-translation and manual/streaming AI translation (`AppStore+Messages`, `AppStore+AIAndTranslation`, `AppStore+TranslationStream`).
2. Add bounded single-item retry fallback in `InboxListTranslationController` when a batch LLM response omits `[SEG N]` markers.
3. Anchor the compact reader selection pill dynamically near WebKit's `normalizedAnchorX` / `normalizedAnchorY` with viewport clamping (`MessageDetailView+SelectionTranslate.swift`).
4. Call `unregisterActiveQuickReplyStream(cancelRemote: true)` inside `QuickReplyBarView.swift` `.onDisappear`.
5. Make `AttachmentAiStudioEngine.exportTranslationText` cleanly handle empty untranslated paragraphs after a stopped chunked translation.
6. Split language templates out of 798-line `OutOfOfficeAiEngine.swift` into sibling `OutOfOfficeAiEngine+Templates.swift`.

Reference spec: `docs/specs/swift-translation-reader-stream-and-hygiene-hardening.md`

## Owned Paths (Strict)
- `apple/Sources/PlumeAppCore/State/AppStore+Messages.swift`
- `apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift`
- `apple/Sources/PlumeAppCore/State/AppStore+TranslationStream.swift`
- `apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`
- `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`
- `apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine.swift`
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine.swift`
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine+Templates.swift` *(new)*

## Implementation Checklist

### Part 1: Sender Language & Tone Profile Integration in Reader Translation
1. **`apple/Sources/PlumeAppCore/State/AppStore+Messages.swift`**:
   - Add `import PlumeProductivityKit`.
   - Before calling `SenderPreferenceResolver.resolve(...)` on a loaded non-draft detail:
     - Call `SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(isDemo: isDemoMode || launchDemoMode, localeCode: effectiveLocaleCode)`.
     - Load `let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)`.
     - Compute `let effectiveGlobalAutoTranslate = autoTranslateForeignEmails || (senderPref?.autoTranslate == nil && senderProfile.autoTranslateForeign)`.
     - Pass `effectiveGlobalAutoTranslate` to `SenderPreferenceResolver.resolve(...)`.
     - When `resolved.shouldAutoTranslate`, resolve `let preferredTarget = senderProfile.resolvedTargetLanguage ?? resolved.targetLanguage` and pass `target: preferredTarget`, `engine: resolved.engine`, `toneOverride: senderProfile.translationTone.mappedTranslationTone` to `self.requestTranslation(...)`.
2. **`apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift`**:
   - Add `import PlumeProductivityKit`.
   - Extend `requestTranslation` signature with `toneOverride: TranslationTone? = nil` (default `nil` preserves all existing call sites).
   - Sync `SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(...)` and read `let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)`.
   - When `target == nil`, if `let profileTarget = senderProfile.resolvedTargetLanguage`, use it unless `detectedSourceId` matches the same language family (`zh-*` vs `zh-*` or equal rawValue); otherwise fall back to `EmailTranslationHelper.smartTargetLanguage(...)`.
   - Resolve `let effectiveTone = toneOverride ?? senderProfile.translationTone.mappedTranslationTone ?? activeTranslationTone`.
   - Set `activeTranslationTone = effectiveTone` in memory (do NOT write `UserDefaults`), pass `tone: effectiveTone` to `translationCacheKey(...)` and `startStreamingAiTranslation(...)`.
3. **`apple/Sources/PlumeAppCore/State/AppStore+TranslationStream.swift`**:
   - Add optional `tone: TranslationTone? = nil` parameter to `translationCacheKey(messageId:engine:target:tone:)` (defaulting to `activeTranslationTone`) and `startStreamingAiTranslation(..., tone: TranslationTone? = nil)` (writing `tone ?? activeTranslationTone` into `ActiveTranslateStreamContext`).

### Part 2: Single-Item Retry Fallback in `InboxListTranslationController`
- **`apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`**:
  - After `let decodedRows = ListTranslationEngine.decodeBatchPayload(...)`, store & persist decoded rows, then compute:
    `let decodedIds = Set(decodedRows.map(\.messageId))`
    `let missingItems = items.filter { !decodedIds.contains($0.messageId) }`
  - When `!missingItems.isEmpty`, iterate sequentially through `missingItems` (checking `!Task.isCancelled, generation == syncGeneration, isEnabled`):
    - Call `store.client.aiTranslateText(subject: item.subject, body: item.snippet, targetLanguage: target.aiLanguageCode)`.
    - Safely trim `translatedSubject` (fallback `item.subject` if empty) and `translatedSnippet` (fallback `item.snippet` if empty), construct `ListRowTranslation`, save into `translationsByKey[key]`, call `persistRowTranslation(...)`, and update `translatedCount`.
    - Handle errors cleanly: stop and set `needsAiConfig = true` if `AiBriefingHelper.isNotConfiguredError(message)`; otherwise record `lastError` and continue remaining missing items.

### Part 3: Dynamic Selection-Rect Anchoring
- **`apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`**:
  - Replace the static `.topTrailing` placement in `selectionTranslateOverlay(_ detail:)` with a `GeometryReader`-backed clamped positioning helper using `activeSelection.normalizedAnchorX` and `activeSelection.normalizedAnchorY`:
    - Compact bar: center near `(anchorX * width, anchorY * height - 28)` (flip below `+ 28` if near top edge `< 64pt`), clamped inside viewport safe margins (`16pt` horizontal/vertical, accounting for ~296pt bar width and ~40pt bar height).
    - Expanded card: smoothly position near selection on wide panes (`width >= 620`) clamped inside `16pt` margins, or `.topTrailing` with standard padding on narrow panes so nothing clips off-screen.
  - Keep the hidden `⌥⌘L` shortcut button active in all layout modes.

### Part 4: Quick-Reply Stream Cleanup on Disappear
- **`apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`**:
  - Change `private func unregisterActiveQuickReplyStream(cancelRemote: Bool)` to internal `func unregisterActiveQuickReplyStream(cancelRemote: Bool)`.
- **`apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`**:
  - In `.onDisappear`, call `unregisterActiveQuickReplyStream(cancelRemote: true)` before/alongside cancelling `crossLangTask`.

### Part 5: Partial Chunked Translation Export Polish
- **`apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine.swift`**:
  - Update `exportTranslationText(item:document:mode:)` (same public signature):
    - Trim `p.translatedText`; treat empty strings as untranslated.
    - In `.translatedOnly`: emit only non-empty translated paragraphs; if `translatedCount > 0 && translatedCount < total`, append a concise bilingual footer (`document.targetLanguage == "zh-CN"` -> `[部分译文：已翻译 \(translatedCount)/\(total) 段]`, else `[Partial translation: \(translatedCount)/\(total) paragraphs translated]`); if `translatedCount == 0`, fall back to original paragraph text so clipboard export is never blank.
    - In `.bilingual`: emit `→ [未翻译]` (for `zh-CN`) or `→ [Untranslated]` when `translatedText` is empty.

### Part 6: Split `OutOfOfficeAiEngine.swift` Templates
- **`apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine.swift`** & **`apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine+Templates.swift`** *(new)*:
  - Move all `// MARK: - Language Templates` methods (lines ~502–703) into `extension OutOfOfficeAiEngine` in `OutOfOfficeAiEngine+Templates.swift`.
  - Change visibility of any helpers shared between the two files (e.g., `composeSection`, `defaultSubjectPrefix`, `defaultEtiquetteNote`, `formattedDate`, `localeIdentifier`) from `private` to `internal` (`static func`) while preserving all `public` APIs and exact behavior.

## Constraints & Delivery Rules (Zero-Compile Fast-Dev Mode)
- Zero third-party Swift dependencies; strict Swift 6 concurrency safety (`@MainActor` / `Sendable` respected cleanly).
- Keep EVERY modified and newly created `.swift` file strictly `<= 800` lines (verify with `wc -l` only; do NOT run `scripts/check-file-lines.sh`).
- Preserve `--demo` isolation (zero writes to real `UserDefaults` in demo mode).
- **STRICT ZERO-COMPILE / ZERO-TEST RULE**: Do NOT write unit tests, do NOT run `swift test`, `swift build`, `scripts/check-file-lines.sh`, or Peekaboo UI verification. Carefully verify every import, parameter label, access modifier (`package`/`internal`/`public`), and Swift 6 `@MainActor` isolation by reading the surrounding code before committing and exporting the bundle.
