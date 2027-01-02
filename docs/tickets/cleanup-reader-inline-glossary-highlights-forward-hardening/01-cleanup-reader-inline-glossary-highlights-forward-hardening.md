# Ticket: cleanup-reader-inline-glossary-highlights-forward-hardening-01

## Goal
Resolve SEVERE QA #14 cleanup item `[2]` by forward-hardening `ai-reader-inline-glossary-highlights-and-term-inspector-studio-01` across `PlumeReaderKit`, `PlumeAppCore`, `PlumeApp`, and `PlumeReaderUI`.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightL10n.swift`
- `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightEngine.swift`
- `apple/Sources/PlumeAppCore/Views/EmailWebView.swift`
- `apple/Sources/PlumeAppCore/Views/EmailWebView+GlossaryHighlights.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+GlossaryHighlights.swift`
- `apple/Sources/PlumeReaderUI/Views/ReaderGlossaryTermInspectorPopoverView.swift`

Do NOT touch `MessageDetailView+Translation.swift`, `MessageDetailView.swift`, or any file outside `owned_paths`.

## Implementation Tasks
1. **Fix 64-bit format specifiers in `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightL10n.swift`**:
   - Add `public static func resolvedLocaleCode(from localeCode: String) -> String` (`zh-Hans` vs `en`) and use it in `format(_:localeCode:_:)`.
   - Replace every `%d`, `%1$d`, and `%2$d` with `%lld`, `%1$lld`, and `%2$lld` in both `en` and `zhHans` tables so `Int64(...)` arguments never suffer 32/64-bit vararg mismatch on macOS.
   - Verify 100% EN / ZH-Hans key parity.

2. **Harden `apple/Sources/PlumeReaderKit/InlineGlossaryHighlightEngine.swift`** (keep ≤ 750 lines):
   - Deduplicate `buildDescriptors(from:)` output by `(glossaryId, highlightToken.lowercased())`.
   - Ensure `extractRevisedParagraph(from:)` cleanly trims outer triple-backtick code fences if a model wraps the revised paragraph despite prompt instructions.

3. **Memoize audit reports & isolate `--demo` writes in `apple/Sources/PlumeApp/Views/MessageDetailView+GlossaryHighlights.swift`**:
   - Add `@ObservationIgnored` cache storage (`private var cachedAuditKey` + `private var cachedAuditValue`) on `ReaderGlossaryHighlightSession` (MUST be `@ObservationIgnored` so reading inside SwiftUI `body` never triggers Observation write invalidation!).
   - Expose `cachedAuditReport(for detail: MessageDetail, translation: EmailTranslationResult?, entries: [TranslationGlossaryEntry], isDemoMode: Bool) -> InlineGlossaryAuditReport`, keyed by `messageId`, translation fingerprint (`engine`, `targetLanguage`, `translatedSubject`, `paragraphs.count`, `paragraphs.map(\.translated).joined().hashValue` or length+first/last summary, `translatedHtml?.count`, `bilingualHtml?.count`), enabled glossary entries fingerprint, `auditRevision`, and `isDemoMode`.
   - Route both `MessageDetailView.computeGlossaryAuditReport(for:)` and `GlossaryHighlightsTogglePillView.report` through `glossarySession.cachedAuditReport(...)`, and clear the cache in `resetForMessageChange()`.
   - In `handleGlossaryWebViewClick(_:for:)`, guard `glossarySession.isEnabled` before opening the inspector.
   - In `applyGlossaryRevisedParagraph(...)`, guard `client.setTranslationCache(...)` with `if !isDemoModeForGlossary`.

4. **Isolate `--demo` writes in `apple/Sources/PlumeReaderUI/Views/ReaderGlossaryTermInspectorPopoverView.swift`** (keep ≤ 750 lines):
   - Update `sf(_:_:)` to use `InlineGlossaryHighlightL10n.resolvedLocaleCode(from: localeCode)` consistently.
   - In `saveRuleEdits()`, if `isDemoMode` is true, skip `client.upsertTranslationGlossary(...)` and set `isSavingRule = false` directly after updating `TranslationGlossaryStore.shared` in memory.
   - In `disableRule()`, guard `client.upsertTranslationGlossary(...)` with `if !isDemoMode`.

5. **Fix post-reload focus jump race in `apple/Sources/PlumeAppCore/Views/EmailWebView.swift` & `EmailWebView+GlossaryHighlights.swift`** (keep `EmailWebView.swift` ≤ 770 lines):
   - Add `var pendingFocusGlossaryTarget: InlineGlossaryFocusTarget? = nil` and `var pendingFocusReduceMotion: Bool = false` on `EmailWebView.Coordinator`.
   - In `syncGlossaryStateInUpdate(...)`, when `reloadingPage` is true and a new `focusGlossaryTarget` arrives (`coordinator.lastFocusGlossaryNonce != focusTarget.nonce`), stash it in `coordinator.pendingFocusGlossaryTarget` and `coordinator.pendingFocusReduceMotion = reduceMotion` instead of firing JS against an unloading document.
   - In `webView(_:didFinish:)` (`EmailWebView.swift`), right after `applyGlossaryHighlightsIfNeeded`, replay any `pendingFocusGlossaryTarget` via `EmailWebView.focusGlossaryHighlight(...)` and clear `pendingFocusGlossaryTarget`.
   - Clear `pendingFocusGlossaryTarget = nil` in `dismantleNSView`.

## Fast Zero-Compile Mode Rules (Mandatory)
- **Do NOT write unit tests** in this round.
- **Do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this non-QA round.
- Manually double-check all Swift types, imports, `@MainActor` / `@ObservationIgnored` annotations, and `Sendable` safety before committing.
- Ensure every modified file remains strictly ≤ 800 lines.
