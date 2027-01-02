# Spec: Reader Inline Glossary Highlights & Term Inspector Forward Hardening

## Overview
Perform targeted forward fixes and architectural hardening on `ai-reader-inline-glossary-highlights-and-term-inspector-studio-01` (resolving SEVERE QA #14 follow-up item `[2]`):
1. Fix 64-bit `String(format:)` format-specifier mismatches (`%d` / `%1$d` / `%2$d` called with `Int64`) across `InlineGlossaryHighlightL10n` EN/ZH-Hans tables and normalize locale resolution.
2. Memoize `InlineGlossaryAuditReport` inside `ReaderGlossaryHighlightSession` so SwiftUI body re-evaluations (`shouldShowGlossaryHighlightsRibbon`, `activeGlossaryDescriptors`, `glossaryHighlightsRibbon`, and `GlossaryHighlightsTogglePillView`) stop rescanning the full email/translation corpus multiple times per frame.
3. Enforce strict `--demo` isolation so editing/disabling glossary rules or applying refined paragraphs never issues live daemon write RPCs (`upsertTranslationGlossary`, `setTranslationCache`) while running in `--demo` mode.
4. Fix the DOM focus-jump race in `EmailWebView` when a focus target arrives while HTML/translation is still reloading, and ignore stray glossary click events when highlights are disabled.

## Detailed Design

### 1. 64-bit Safe L10n Formatting (`PlumeReaderKit/InlineGlossaryHighlightL10n.swift`)
- Replace every `%d`, `%1$d`, `%2$d` format specifier with `%lld`, `%1$lld`, `%2$lld` in both `en` and `zhHans` dictionaries (matching `Int64(...)` call sites in `ReaderGlossaryHighlightsRibbonView`, `ReaderGlossaryTermInspectorPopoverView`, and `MessageDetailView+GlossaryHighlights`).
- Add `public static func resolvedLocaleCode(from localeCode: String) -> String` returning `"zh-Hans"` when `localeCode.lowercased().hasPrefix("zh")` else `"en"`, and use it in `format(_:localeCode:_:)`.
- Keep 100% EN / ZH-Hans key parity.

### 2. Engine Edge-Case Hardening (`PlumeReaderKit/InlineGlossaryHighlightEngine.swift`)
- Keep file strictly ≤ 750 lines (currently 705 lines).
- In `buildDescriptors(from:)`, deduplicate descriptors by `(glossaryId, highlightToken.lowercased())` so repeated rules or synthetic demo items never emit duplicate JS tokens into `EmailWebView`.
- In `extractRevisedParagraph(from:)`, handle cases where models append trailing separator lines or wrap paragraphs in triple backticks cleanly without stripping legitimate inline code/punctuation.

### 3. Audit Memoization, Click Guard & Demo Isolation (`PlumeApp/Views/MessageDetailView+GlossaryHighlights.swift`)
- Add a lightweight memoization cache on `ReaderGlossaryHighlightSession`:
  - Cache key struct `GlossaryAuditCacheKey: Equatable` capturing `messageId`, `hasTranslation`, `translatedSubject`, `translatedParagraphCount`, `translatedHtmlLength`, `bilingualHtmlLength`, `entriesSignature` (count + id/source/target/preserve/enabled digest), `auditRevision`, and `isDemoMode`.
  - Provide `cachedAuditReport(for detail: MessageDetail, translation: EmailTranslationResult?, entries: [TranslationGlossaryEntry], isDemoMode: Bool) -> InlineGlossaryAuditReport` on `ReaderGlossaryHighlightSession` (non-published / `@ObservationIgnored` backing fields so reading the cache during `body` never triggers SwiftUI state-mutation warnings!).
  - Use `glossarySession.cachedAuditReport(...)` from both `MessageDetailView.computeGlossaryAuditReport(for:)` and `GlossaryHighlightsTogglePillView.report`.
- In `handleGlossaryWebViewClick(_:for:)`, return immediately if `!glossarySession.isEnabled`.
- In `applyGlossaryRevisedParagraph(...)`, guard `client.setTranslationCache(key:contentJson:)` with `if !isDemoModeForGlossary` so `--demo` mode updates `store.activeTranslation` and `store.translationCache` strictly in memory.

### 4. Demo Isolation & Clean Save Lifecycle (`PlumeReaderUI/Views/ReaderGlossaryTermInspectorPopoverView.swift`)
- Keep file strictly ≤ 750 lines (currently 709 lines).
- In `saveRuleEdits()`:
  - When `isDemoMode` is true, update `TranslationGlossaryStore.shared` in memory and set `isSavingRule = false` immediately without calling `client.upsertTranslationGlossary(...)`.
  - When `!isDemoMode`, call `client.upsertTranslationGlossary(...)` and reset `isSavingRule = false` upon completion.
- In `disableRule()`:
  - Guard `client.upsertTranslationGlossary(...)` with `if !isDemoMode`.
- In `sf(_:_:)`, route through `InlineGlossaryHighlightL10n.format(key, localeCode: localeCode, ...)` (or `resolvedLocaleCode`) so formatting behavior is consistent everywhere.

### 5. Post-Reload Focus Replay (`PlumeAppCore/Views/EmailWebView.swift` & `EmailWebView+GlossaryHighlights.swift`)
- Add `var pendingFocusGlossaryTarget: InlineGlossaryFocusTarget? = nil` and `var pendingFocusReduceMotion: Bool = false` on `EmailWebView.Coordinator`.
- In `syncGlossaryStateInUpdate(...)`:
  - When `reloadingPage == true` and `focusGlossaryTarget` has a new `nonce != coordinator.lastFocusGlossaryNonce`, save it to `coordinator.pendingFocusGlossaryTarget` (and `pendingFocusReduceMotion = reduceMotion`) instead of losing it while the page reloads.
  - When `reloadingPage == false` and a focus target is dispatched immediately, clear `coordinator.pendingFocusGlossaryTarget = nil`.
- In `EmailWebView.swift` (`webView(_:didFinish:)`), right after `EmailWebView.applyGlossaryHighlightsIfNeeded(descriptors: glossaryHighlights, in: webView)`, if `let pending = pendingFocusGlossaryTarget`, clear it, record `lastFocusGlossaryNonce = pending.nonce`, and call `EmailWebView.focusGlossaryHighlight(target: pending, in: webView, coordinator: self, reduceMotion: pendingFocusReduceMotion)`.
- In `dismantleNSView`, clear `coordinator.pendingFocusGlossaryTarget = nil`.

## Constraints
- Do NOT touch `MessageDetailView+Translation.swift` or `MessageDetailView.swift` (zero overlap with in-flight tickets).
- Zero third-party Swift dependencies; all files ≤ 800 lines.
