# Spec: Swift Bilingual Reader, Batch Translation Retry, Quick-Reply Stream Cleanup & OOO Engine Hygiene

## Background & Goals
Six concrete Swift translation, reader UX, streaming lifecycle, and file-size hygiene items in `CLOSING_CLEANUP_QUEUE` can be resolved together cleanly with zero third-party dependencies and zero overlap with in-flight UI sheets:

1. **Per-Sender Reading Language/Tone Profile Wiring**: `SenderLanguageProfileStore.shared.profile(for:)` persists per-sender `preferredTranslationTarget`, `translationTone`, and `autoTranslateForeign` (with `--demo` seeded profiles), yet `AppStore+Messages`, `AppStore+AIAndTranslation`, and `AppStore+TranslationStream` do not yet consult it during auto-translation or manual/streaming translation.
2. **Inbox Batch Translation Resilience**: `InboxListTranslationController` sends up to 6 messages per batch using `[SEG N]` markers; if an external LLM drops markers for some or all rows, those rows stay untranslated instead of falling back to bounded single-item translation.
3. **Selection-Anchored Floating Pill Bar**: `ReaderTextSelection` already captures `normalizedAnchorX` and `normalizedAnchorY` from WebKit's selection rect, yet `MessageDetailView+SelectionTranslate.swift` pins the compact pill bar to fixed `.topTrailing`.
4. **Quick-Reply Stream Unregistration on Disappear**: `QuickReplyBarView.onDisappear` cancels `crossLangTask` without calling `unregisterActiveQuickReplyStream(cancelRemote: true)`, leaving remote stream state registered if the reader closes mid-stream.
5. **Partial Chunked Attachment Translation Export**: When chunked attachment translation is stopped mid-way, untranslated paragraphs have empty `translatedText`, causing `AttachmentAiStudioEngine.exportTranslationText` to emit blank arrows (`→ `) or empty blocks instead of cleanly handling untranslated segments.
6. **File-Size Safety Refactor (`OutOfOfficeAiEngine.swift`)**: `OutOfOfficeAiEngine.swift` sits at 798 lines (2 lines below the 800-line redline). Splitting its language templates into a dedicated sibling extension `OutOfOfficeAiEngine+Templates.swift` restores comfortable headroom.

## Functional Design

### 1. Per-Sender Language & Tone Profile Integration in Reader Translation
- **`apple/Sources/PlumeAppCore/State/AppStore+Messages.swift`**:
  - `import PlumeProductivityKit` (already a dependency of `PlumeAppCore` in `apple/Package.swift`).
  - Before resolving auto-translation on a freshly loaded non-draft message, synchronize demo seeds via `SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(isDemo: isDemoMode || launchDemoMode, localeCode: effectiveLocaleCode)`.
  - Read `let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)`.
  - Merge with `SenderPreferenceResolver.resolve(...)`:
    - If explicit `senderPref?.autoTranslate == nil` and `senderProfile.autoTranslateForeign == true`, treat `effectiveGlobalAutoTranslate = true` (still respecting `manuallyDismissedTranslationMessageId == id`).
    - Prefer `senderProfile.resolvedTargetLanguage ?? resolved.targetLanguage` as the resolved target language.
    - Pass `toneOverride: senderProfile.translationTone.mappedTranslationTone` to `requestTranslation(...)`.
- **`apple/Sources/PlumeAppCore/State/AppStore+AIAndTranslation.swift` & `AppStore+TranslationStream.swift`**:
  - `import PlumeProductivityKit` in `AppStore+AIAndTranslation.swift`.
  - Add backward-compatible default parameter `toneOverride: TranslationTone? = nil` to `requestTranslation(for:target:engine:toneOverride:forceRefresh:)` and `tone: TranslationTone? = nil` to `translationCacheKey(messageId:engine:target:tone:)` and `startStreamingAiTranslation(..., tone: TranslationTone? = nil)`.
  - When `target == nil` or `toneOverride == nil`, read `SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)` (after `configureDemoModeIfNeeded`).
    - If `target == nil`, prefer `senderProfile.resolvedTargetLanguage` when it does not match the detected source language; otherwise fall back to `EmailTranslationHelper.smartTargetLanguage(...)`.
    - Compute `effectiveTone = toneOverride ?? senderProfile.translationTone.mappedTranslationTone ?? activeTranslationTone`.
    - Reflect `activeTranslationTone = effectiveTone` in memory for the current view without mutating persisted global `UserDefaults` tone preferences, and pass `effectiveTone` into both `translationCacheKey(...)` and `startStreamingAiTranslation(...)`.

### 2. Bounded Single-Item Retry Fallback in `InboxListTranslationController`
- **`apple/Sources/PlumeTriageUI/Views/InboxListTranslationController.swift`**:
  - After decoding a batch via `ListTranslationEngine.decodeBatchPayload(...)`, collect `decodedIds = Set(decodedRows.map(\.messageId))` and `missingItems = items.filter { !decodedIds.contains($0.messageId) }`.
  - When `!missingItems.isEmpty`, run a bounded sequential single-item fallback over `missingItems` (checking `!Task.isCancelled && generation == syncGeneration && isEnabled` before and after each RPC):
    - Call `store.client.aiTranslateText(subject: item.subject, body: item.snippet, targetLanguage: target.aiLanguageCode)`.
    - Trim returned subject/snippet safely (falling back to original text if a field comes back empty so rows never blank out), build `ListRowTranslation`, store in `translationsByKey`, call `persistRowTranslation(...)`, and refresh `translatedCount`.
    - If `AiBriefingHelper.isNotConfiguredError(message)` is thrown, set `needsAiConfig = true`, clear `lastError`, stop translating, and return; on transient per-item failure, record `lastError` and continue remaining missing items without dropping already-translated rows.

### 3. Viewport-Clamped Dynamic Selection Anchoring
- **`apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`**:
  - Wrap the overlay inside `GeometryReader` while preserving the hidden `⌥⌘L` keyboard shortcut button.
  - Use `activeSelection.normalizedAnchorX` and `activeSelection.normalizedAnchorY`:
    - For `.compactBar`: anchor horizontally near `anchorX * geo.size.width` clamped within `[margin + barHalfWidth, max(margin + barHalfWidth, geo.size.width - margin - barHalfWidth)]` (`barHalfWidth = 148`, `margin = 16`), and vertically slightly above `anchorY * geo.size.height - 28` (flipping below `+ 28` when `anchorY * geo.size.height < 64`), clamped within `[margin + 22, max(margin + 22, geo.size.height - margin - 22)]`.
    - For `.expandedCard`: dock smoothly near the selection horizontally on wide panes (`geo.size.width >= 620`) clamped cleanly within safe viewport margins (`16pt`), or top-trailing on compact panes so the expanded card never clips off-screen.
  - Animate transitions via `PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)`.

### 4. Quick-Reply Stream Cleanup on Disappear
- **`apple/Sources/PlumeApp/Views/QuickReplyBarView+AiCrossLang.swift`**:
  - Change `private func unregisterActiveQuickReplyStream(cancelRemote: Bool)` to internal `func unregisterActiveQuickReplyStream(cancelRemote: Bool)` so `QuickReplyBarView.swift` can call it.
- **`apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`**:
  - In `.onDisappear`, invoke `unregisterActiveQuickReplyStream(cancelRemote: true)` alongside cancelling `crossLangTask`.

### 5. Clean Partial Translation Export in `AttachmentAiStudioEngine`
- **`apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine.swift`**:
  - Enhance `exportTranslationText(item:document:mode:)` (preserving exact existing signature so all call sites remain 100% source-compatible):
    - Determine whether each paragraph's `translatedText.trimmingCharacters(in: .whitespacesAndNewlines)` is non-empty.
    - For `.translatedOnly`: skip empty untranslated paragraphs (avoiding blank lines); if any paragraphs were skipped, append a single compact footer note (`[Partial translation: X/Y paragraphs translated]` / `[部分译文：已翻译 X/Y 段]` chosen from `document.targetLanguage == "zh-CN"`). If zero paragraphs are translated, fall back cleanly to `originalText`.
    - For `.bilingual`: when a paragraph's `translatedText` is empty, render `[\(p.index + 1)] \(p.originalText)\n→ [Untranslated]` (or `→ [未翻译]` for `zh-CN`) instead of a dangling `→ `.
    - For `.originalOnly`: unchanged.

### 6. `OutOfOfficeAiEngine` Template Extraction for Line-Limit Hygiene
- **`apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine.swift`** & **`OutOfOfficeAiEngine+Templates.swift` (new)**:
  - Move the `// MARK: - Language Templates` block (`composeSection`, `defaultSubjectPrefix`, `defaultSenderName`, `scenarioPhrase`, `greeting`, `openingLine`, `delegateLine`, `emergencyLine`, `extraLine`, `closing`, `defaultEtiquetteNote`) into `extension OutOfOfficeAiEngine` inside new sibling file `OutOfOfficeAiEngine+Templates.swift` (changing `private static func` to `static func` / `internal static func` where called across the two files).
  - Keep all public API signatures and output strings 100% identical while reducing `OutOfOfficeAiEngine.swift` from 798 lines to ~520 lines.

## Non-Goals & Redlines
- Zero third-party Swift packages; pure SwiftUI / AppKit / Foundation.
- Never pollute real `UserDefaults` in `--demo` mode (`SenderLanguageProfileStore` demo isolation must stay intact).
- Keep every modified and newly created `.swift` file strictly `<= 800` lines.
- Zero-compile fast-dev mode: do not write unit tests or run `swift test` / `swift build` / `scripts/check-file-lines.sh`.
