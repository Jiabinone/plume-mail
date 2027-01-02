# Reader Cross-Language AI Semantic Find & Bilingual Passage Decoder Studio

## Problem & Product Value
When reading long cross-language emails (contracts, supplier quotations, technical RFCs, legal notices, Japanese/German/English partner threads), traditional literal find (`Cmd+F`) fails completely across languages—searching `违约金`, `退款周期`, or `交付日期` inside an English or Japanese email returns zero hits. Users are forced to scan entire translated walls of text manually.

This feature introduces **Cross-Language AI Semantic Find & Bilingual Passage Decoder** directly inside the Reader strip: users can query a message in any language (or click auto-suggested topic pills), semantically locate the exact matching original passages, see faithful bilingual excerpts with explanations and preserved figures/dates, and jump/highlight the exact sentence directly inside `EmailWebView` without enabling untrusted email JavaScript.

## Architecture & Module Boundaries
- **`PlumeReaderKit` (`public` APIs, depends only on `PlumeModels`)**:
  - `ReaderSemanticFindModels.swift`:
    - `ReaderPassageSegment`: indexed paragraph block (`index: Int`, `text: String`, `charOffset: Int`, `detectedLanguageHint: String?`).
    - `ReaderSemanticMatchKind`: `.exact`, `.crossLanguage`, `.semantic`, `.implied`.
    - `ReaderSemanticFactItem`: verbatim extracted anchor fact (`kind`: `.date` / `.amount` / `.entity` / `.term`, `originalValue: String`, `localizedMeaning: String`, `preservedInTranslation: Bool`).
    - `ReaderSemanticFindHit`: ranked match (`id`, `paragraphIndex`, `relevanceScore: Int` 0–100, `matchKind`, `sourceQuote: String`, `translatedExcerpt: String`, `whyItMatches: String`, `facts: [ReaderSemanticFactItem]`, `suggestedTerms: [(source: String, target: String)]`).
    - `ReaderSemanticFindReport`: query, target language, detected email language, answer overview (`directAnswerBilingual`), hits (`[ReaderSemanticFindHit]`), latency/source metadata (`ai` vs `localFallback` vs `demo`), and `factGuardSummary`.
    - `ReaderSemanticQueryPreset`: localized quick-search presets (`.costsAndFees`, `.deadlinesAndDates`, `.actionRequests`, `.risksAndExceptions`, `.deliverables`).
  - `ReaderSemanticFindL10n.swift`:
    - Full EN (`en`) and Simplified Chinese (`zh-Hans`) lookup tables with 100% key parity (`string(_:localeCode:)` and `format(_:localeCode:_:)`) covering pill labels, popover controls, studio sheet headers, match badges, fact guard notices, empty/error states, and accessibility labels.
  - `ReaderSemanticFindEngine.swift`:
    - `extractPassages(html: String?, plainText: String) -> [ReaderPassageSegment]`: deterministic HTML-to-paragraph segmenter (strips tags/entities, collapses whitespace, preserves clean paragraph boundaries up to 60 passages, caps prompt payload safely).
    - `localPreScan(query: String, passages: [ReaderPassageSegment]) -> [ReaderSemanticFindHit]`: fast zero-latency literal & token-overlap matcher for instant feedback and offline fallback.
    - `buildPrompt(query: String, detail: MessageDetail, passages: [ReaderPassageSegment], targetLanguage: TranslationTargetLanguage, glossary: [TranslationGlossaryItem]) -> (system: String, user: String)`: instructs the model to return strict JSON with verbatim `sourceQuote` substrings copied directly from indexed passages (for deterministic WebView highlighting), faithful `translatedExcerpt` honoring glossary terms, concise `whyItMatches`, and key facts.
    - `parseResponse(_ raw: String, query: String, passages: [ReaderPassageSegment], targetLanguage: TranslationTargetLanguage, localeCode: String) -> ReaderSemanticFindReport`: tolerant JSON extractor (strips markdown fences), validates `sourceQuote` against actual passages (fuzzy-snaps to nearest substring if trimmed), and runs a deterministic number/date/currency preservation guard comparing `sourceQuote` vs `translatedExcerpt`.
    - `demoReport(for detail: MessageDetail, query: String, targetLanguage: TranslationTargetLanguage, localeCode: String) -> ReaderSemanticFindReport`: rich cross-language demo hits tailored to demo messages and any preset/custom query so `--demo` works offline immediately.
- **`PlumeAppCore` (`package` APIs)**:
  - `EmailWebView.swift` (minimal additive wiring, ~15 lines):
    - Add `package var highlightPassageQuote: (quote: String, nonce: Int)? = nil`.
    - Forward nonce change in `updateNSView` to `highlightPassageQuoteIfNeeded(...)` and cancel transient highlight timer on reload/dismantle.
  - `EmailWebView+SemanticHighlight.swift`:
    - Safe `WKContentWorld.defaultClient` JavaScript TreeWalker locator (leaving `allowsContentJavaScript = false` strictly enforced!) that normalizes whitespace across text nodes, finds the verbatim `sourceQuote` (or longest 36-char anchor prefix), scrolls smoothly (`reduceMotion`-aware) to center, wraps or marks the containing block with `.plume-semantic-find-focus` (warm translucent amber/violet pulse ring), and clears cleanly after 2.4s.
- **`PlumeReaderUI` (`package` views)**:
  - `ReaderSemanticFindPopoverView.swift`:
    - Compact non-blocking popover (width ~420px) triggered from the Reader strip: cross-language query input with Submit, target output language picker, 5 one-tap quick-topic chips (`Costs`, `Deadlines`, `Actions`, `Risks`, `Deliverables`), live loading indicator, direct bilingual answer banner, ranked hit cards (showing `P#` badge, relevance score, `Exact`/`Cross-Lang`/`Semantic` pill, original quote + translated excerpt, fact-guard checkmark, **"Jump & Highlight"** button, **"Copy Bilingual"**, and **"Open Full Studio"**).
  - `ReaderSemanticFindStudioSheetView.swift`:
    - Full-width split studio sheet (`~860×600`) for deep passage decoding: left sidebar with query history, quick presets, and ranked passage list; right detail pane with side-by-side Original vs Translated excerpt, "Why It Matches" commentary, deterministic Fact-Guard table (dates/amounts/entities), one-click **"Lock Term to Glossary"** (persists to `TranslationGlossaryStore`), **"Jump in Email"**, **"Copy Bilingual Citation"**, and **"Quote & Reply in Sender's Language"** (opens compose pre-filled with clean quoted excerpt + sender language context).
- **`PlumeApp` (minimal hook + sibling extension)**:
  - `MessageDetailView.swift` (~6 lines): add `@State var semanticFindScrollTarget: (quote: String, nonce: Int)? = nil` and pass `highlightPassageQuote: semanticFindScrollTarget` into both `EmailWebView(...)` initializers.
  - `MessageDetailView+Outline.swift` (~12 lines): render `readerSemanticFindCapsule(detail, showingHtmlBody: showingHtmlBody, effectiveHtml: effectiveHtml)` in `readerOutlineStrip` whenever the message has non-empty readable text (even when outline headings and links are empty).
  - `MessageDetailView+SemanticFind.swift`: hosts `readerSemanticFindCapsule`, `ReaderSemanticFindPopoverView` popover presentation, `ReaderSemanticFindStudioSheetView` sheet presentation, WebView jump callback, and Compose quote-reply handoff.

## Real AI & Privacy Contract
- Live mode calls `store.client.aiCompleteText(system: prompt.system, prompt: prompt.user, scenario: "translation", outputLanguage: targetLanguage.rawValue, responseFormat: "json", glossary: glossaryParams)` so it routes cleanly through Responses API (`/responses`), scenario model/temperature routing, and telemetry observability.
- Respects privacy/local-only AI configuration and falls back gracefully to deterministic local pre-scan + actionable error notice if AI is disabled or unreachable.
- Zero third-party Swift packages; zero `unsafe` code; `allowsContentJavaScript = false` strictly preserved.
