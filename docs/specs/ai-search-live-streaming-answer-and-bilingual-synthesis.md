# Search Results Live Streaming AI Answer, Reasoning Trace & Bilingual Citation Strip

## Background & Problem
Plume Mail already supports cross-language keyword expansion (`CrossLanguageSearchBarView`) inside the message-list search toolbar, helping SQLite/FTS5 match multilingual emails (e.g. searching `发票` also hits `invoice` and `請求書`). However, once search hits appear, users still have to manually open and read 5–20 multilingual messages one by one to answer a concrete question (amounts, dates, owners, decisions, tracking codes). Opening the full Ask My Inbox modal interrupts search browsing.

## Goals
1. **Inline Live-Streaming AI Search Answer Strip**: Render a compact, collapsible Atelier glass strip (`SearchAiAnswerStripView`) inside the message-list search area (`MessageListView+Toolbar.swift`, directly below `CrossLanguageSearchBarView`) whenever `store.searchText` is non-empty.
2. **Real Responses API Streaming + Collapsible Reasoning Trace**: Stream grounded bilingual answers in real time via `AiCompleteStreamHub.shared.start(...)` (`ai.complete_text_stream`, scenario `.analysis`, `injectStoredGlossary: true`), surfacing live TTFT/latency/chars-per-second/glossary-injected telemetry badges, a collapsible `complete_text_reasoning` thinking trace disclosure, and instant `ai.cancel_stream` cancellation.
3. **Clickable `[N]` Source Citations & Bilingual Evidence Cards**: Ground every synthesis strictly in the top matching `MessageSummary` hits (up to 8 visible search hits: subject, sender, date, snippet, detected language). Parse `[1]`, `[2]`, … inline citations and structured bilingual evidence snippets so clicking any citation pill or evidence row jumps directly to that email (`store.selectedMessageId = messageId`).
4. **Output Language Control & Ask Inbox Handoff**: Provide a compact output-language menu (`Follow UI` / `中文` / `English` / `日本語`), one-click **Copy Markdown**, one-click **Continue in Ask Inbox** (`store.openBriefingSheet(mode: .ask)`), and a **Zero-Hit Recovery Mode** that suggests cross-language broadened queries clickable straight into `store.searchText`.
5. **Session Cache & Deterministic `--demo` Streaming**: Cache completed syntheses in-memory keyed by `(normalizedQuery, topMessageIdsSignature, outputLanguage)` and provide realistic chunked demo streaming (reasoning trace + bilingual answer + clickable citations) when `--demo` / AI disabled.

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (pure Swift, depends only on `PlumeModels`):
  - `SearchAiAnswerModels.swift`: `SearchAiAnswerOutputLanguage`, `SearchAiEvidenceItem`, `SearchAiSuggestedQuery`, `SearchAiAnswerSynthesis`, `SearchAiAnswerStreamSnapshot`, `SearchAiAnswerCacheKey`.
  - `SearchAiAnswerEngine.swift`: language detection summary across search hits, prompt construction (system + user prompt grounded strictly on top 8 `MessageSummary` records with `[1]..[N]` indices), incremental streaming text extractor & final structured JSON/markdown parser (with graceful plain-text fallback so live streaming text is always clean and readable), citation `[N]` resolver, Markdown exporter, and deterministic `--demo` streaming chunk generator (both hit synthesis and zero-hit recovery).
  - `SearchAiAnswerL10n.swift`: complete symmetric EN + ZH-Hans string dictionary (`search_ai.*` keys).
- **`PlumeTriageUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`):
  - `SearchAiAnswerController.swift`: `@MainActor @Observable package final class SearchAiAnswerController` (`static let shared`) managing per-cache-key cached answers, live streaming observation via `AiCompleteStreamHub.shared`, token-by-token demo streaming task, instant `stop(using:)` cancellation, and clean session/query switching.
  - `SearchAiAnswerStripView.swift`: compact Atelier glass card showing scope pills (hit count + detected languages), output language menu, **Stream AI Answer** / **Stop** / **Regenerate** / **Expand/Collapse** controls, live TTFT & glossary-injected telemetry chips, collapsible reasoning trace disclosure, streamed bilingual answer with clickable `[N]` citation chips, and zero-hit suggested query pills.
  - `SearchAiAnswerEvidenceView.swift`: expandable bilingual evidence rows (citation index badge, sender, subject, detected language pill, localized takeaway, one-click Jump-to-Email button) plus footer actions (**Copy Markdown**, **Continue in Ask Inbox**).
- **`PlumeApp`**:
  - `MessageListView+Toolbar.swift`: mount `SearchAiAnswerStripView(store: store)` directly below `CrossLanguageSearchBarView(store: store)` when `!store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty`.

## Non-Goals & Redlines
- Do NOT modify `crates/`, `AppStore+Events.swift`, `CrossLanguageSearchBarView.swift`, or any locked file.
- Do NOT introduce third-party Swift dependencies.
- Keep every new/modified Swift file well under 800 lines; keep EN/ZH localization keys 100% symmetric.
- Never hardcode or commit any real API keys.
