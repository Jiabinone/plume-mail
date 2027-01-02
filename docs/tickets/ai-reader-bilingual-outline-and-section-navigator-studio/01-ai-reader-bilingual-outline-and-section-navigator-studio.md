# Ticket: ai-reader-bilingual-outline-and-section-navigator-studio-01

## Objective
Upgrade `ReaderOutlinePopoverView` with an AI Bilingual Semantic Outline mode and build `ReaderOutlineAiNavigatorSheetView` so readers can navigate, summarize, glossary-translate, export, and quote sections of any long email across languages.

## Zero-Compile Fast-Dev Rules (STRICT)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Verify every modified/created file is ≤ 800 lines via `wc -l`, verify EN/ZH-Hans L10n key symmetry statically, and never include real API keys.
- Use zero third-party Swift packages, explicit module `import`s, and Swift 6 `Sendable` / `@MainActor` safety.

## Owned Paths (Modify / Create ONLY these files)
- `apple/Sources/PlumeReaderKit/ReaderOutlineAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderOutlineAiL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderOutlineAiEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderOutlinePopoverView.swift`
- `apple/Sources/PlumeReaderUI/Views/ReaderOutlinePopoverView+AiNavigator.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderOutlineAiNavigatorSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Outline.swift`

## Implementation Plan

### 1. Domain Models, L10n & Engine (`PlumeReaderKit`)
1. Create `apple/Sources/PlumeReaderKit/ReaderOutlineAiModels.swift`:
   - `ReaderOutlineAiImportance`: `.decision`, `.actionRequired`, `.financialTerms`, `.riskWarning`, `.context` (`String, Codable, Sendable, CaseIterable, Identifiable`).
   - `ReaderOutlineAiSection`: `id`, `index`, `originalTitle`, `translatedTitle`, `sectionTldr`, `importance`, `readingSharePercent`, `matchedHeadingAnchorId: String?`, `sourceExcerpt`, `translatedExcerpt: String?`, `keyFacts: [String]`.
   - `ReaderOutlineAiMap`: `messageId`, `targetLanguageCode`, `documentHeadline`, `detectedSourceLanguage`, `sections: [ReaderOutlineAiSection]`, `generatedAt`, `isDemoFallback`, `isHeuristicFallback`.
   - `ReaderOutlineAiFactGuardReport`: tracks numeric/date/currency/clause/URL/email tokens preserved vs missing in translated section excerpt.
   - `ReaderOutlineAiCacheEnvelope`: `storedAt: TimeInterval`, `map: ReaderOutlineAiMap` (12-hour TTL = 43_200s).
2. Create `apple/Sources/PlumeReaderKit/ReaderOutlineAiL10n.swift`:
   - Symmetric `en` and `zh-Hans` strings for popover mode toggle, importance badges, Deep-Read Studio header/filters/cards, translate-section & translate-all buttons, Fact Guard labels, Markdown export, Quote-to-Reply, AI-disabled guidance, and error/empty states.
3. Create `apple/Sources/PlumeReaderKit/ReaderOutlineAiEngine.swift`:
   - `extractPlainTextForOutline(detail:effectiveHtml:)` safely stripping HTML tags/scripts/styles and normalizing paragraphs.
   - `shouldOfferAiOutline(summary:detail:effectiveHtml:)` returning `true` when `summary.shouldDisplay` OR extracted text exceeds ~100 words / 300 CJK chars.
   - `cacheKey(messageId:subject:bodyText:targetLanguageCode:glossaryFingerprint:)` using deterministic FNV-1a 64-bit hash; `encodeCacheEnvelope` / `decodeCacheEnvelope` (12h TTL).
   - `buildSemanticOutlinePrompt(subject:bodyText:localHeadings:targetLanguageCode:uiLocale:glossaryTerms:)` requesting strict JSON with 3–7 chapters, bilingual titles, 1-line TL;DR, importance tag, key facts, and exact source excerpts.
   - `parseOutlineResponse(raw:messageId:localHeadings:bodyText:targetLanguageCode:)` with tolerant JSON fence extraction, anchor fuzzy-matching against `localHeadings`, and safe fallback to `heuristicOutlineMap(...)`.
   - `buildSegmentedTranslationPayload(sections:)` and `parseSegmentedTranslation(raw:expectedCount:)` using `[SEG N]` markers for batch section translation with structured `TranslationGlossaryParam` support.
   - `verifyFactGuard(sourceExcerpt:translatedExcerpt:)` normalizing commas/whitespace for amounts, dates, clause numbers, URLs, and emails.
   - `formatBilingualMarkdownExport(map:subject:localeCode:)` and `formatQuoteForReply(section:subject:localeCode:)`.
   - Rich `demoOutlineMap(messageId:subject:bodyText:localHeadings:targetLanguageCode:localeCode:)` producing authentic bilingual chapters, key facts, and translations in `--demo` mode for both EN and `zh-Hans`.

### 2. Upgraded Popover & Deep-Read Navigator Sheet (`PlumeReaderUI`)
1. Update `apple/Sources/PlumeReaderUI/Views/ReaderOutlinePopoverView.swift` (keep ≤ 340 lines):
   - Add optional `package var store: AppStore? = nil`, `package var detail: MessageDetail? = nil`, `package var effectiveHtml: String? = nil`, `package var onQuoteSectionToReply: ((String) -> Void)? = nil` (defaulting to `nil` to keep backward compatibility).
   - Add `@State` mode toggle (`OutlineTab`: `.headings` / `.aiBilingual`), `aiMap`, `isAiLoading`, `aiError`, `selectedTargetLanguageCode`, `showNavigatorSheet`, `initialNavigatorSectionId`, `aiTask`.
   - When `detail != nil && store != nil`, show compact segmented tab (`Headings` | `AI Outline`) in header + `"Deep-Read Studio"` expand icon button, widening popover cleanly to 388pt in `AI Outline` mode.
   - Attach `.sheet(isPresented: $showNavigatorSheet)` presenting `ReaderOutlineAiNavigatorSheetView`.
2. Create `apple/Sources/PlumeReaderUI/Views/ReaderOutlinePopoverView+AiNavigator.swift`:
   - Implements `aiOutlinePopoverContent`, `runAiOutline(forceRefresh:)` (12h SQLite KV cache via `store.client.getTranslationCache`/`setTranslationCache`, live Responses API via `store.client.aiDraftReply(messageId: detail.summary.id, ...)`, `--demo` fixture path, and AI-disabled heuristic path with Settings -> AI CTA).
   - Clicking an AI section row jumps to `matchedHeadingAnchorId` if available and/or opens the Deep-Read Studio focused on that section.
3. Create `apple/Sources/PlumeReaderUI/Views/ReaderOutlineAiNavigatorSheetView.swift` (880×620):
   - Top bar: document bilingual headline, detected source language pill, target language menu (7 `TranslationTargetLanguage` options), active Glossary count pill, `Translate All` button, `Copy Bilingual Markdown` button, and Close button.
   - Left chapter rail: importance filter chips (`All`, `Decision`, `Action`, `Financial`, `Risk`) + chapter rows with reading share bar and translated checkmark.
   - Right section stage: selected chapter header, `Translate Section` button (calls `store.client.aiTranslateText(subject: section.originalTitle, body: section.sourceExcerpt, targetLanguage: targetLang, tone: nil, glossary: glossaryParams)` in live mode or demo/heuristic fallback), side-by-side Original vs Translated passage cards, Key Facts list, Fact Guard badge strip, `Jump to Section` (if anchor matched), `Copy Section`, and `Quote Section to Reply` CTA.
   - Persists newly translated section excerpts back into the 12h SQLite KV cache envelope so reopening the sheet preserves translations immediately.

### 3. Reader Strip Wiring (`PlumeApp`)
1. Update `apple/Sources/PlumeApp/Views/MessageDetailView+Outline.swift` (keep ≤ 320 lines):
   - Ensure `readerOutlineStrip` displays the outline capsule when `outlineSummary.shouldDisplay` OR `ReaderOutlineAiEngine.shouldOfferAiOutline(summary: outlineSummary, detail: detail, effectiveHtml: effectiveHtml)`.
   - Pass `store: store`, `detail: detail`, `effectiveHtml: effectiveHtml`, and `onQuoteSectionToReply` (which closes the popover, opens Compose reply via `store.prepareReply(to: detail, replyAll: false)`, prepends the formatted bilingual quote into `store.composeState.body`, and calls `openWindow(id: "compose")`) into `ReaderOutlinePopoverView`.

## Verification Checklist (Static Only — Zero-Compile Mode)
- [ ] All modified/created files are ≤ 800 lines (`wc -l`).
- [ ] `ReaderOutlineAiL10n.swift` has 100% EN / `zh-Hans` key parity.
- [ ] Explicit imports (`import PlumeReaderKit`, `import PlumeModels`, `import PlumeAppCore`) everywhere; no third-party deps.
- [ ] Live mode passes structured `TranslationGlossaryParam` to `ai.translate_text`; `--demo` works offline in EN and `zh-Hans`.
- [ ] Active `Task` handles are canceled on `onDisappear` and message change.
