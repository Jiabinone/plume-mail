# Ticket: Search Results Live Streaming AI Answer, Reasoning Trace & Bilingual Citation Strip (`ai-search-live-streaming-answer-and-bilingual-synthesis-01`)

## Objective
Add an inline, live-streaming AI Search Answer & Bilingual Citation Strip right below `CrossLanguageSearchBarView` in the message list toolbar (`MessageListView+Toolbar.swift`), powered by Plume Mail's Rust `ai.complete_text_stream` (`AiCompleteStreamHub.shared`) with collapsible Responses API reasoning trace, clickable `[N]` email citations, zero-hit cross-language query recovery, and deterministic `--demo` chunked streaming.

## Strict Constraints (Fast Zero-Compile Dev Mode)
- **DO NOT write unit tests** and **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** in this non-QA round.
- Focus exclusively on writing clean, compiling Swift 6 production code with `package` access modifiers where cross-module access is required (`PlumeTriageKit` -> `PlumeTriageUI` -> `PlumeApp`).
- Keep every new or edited file strictly **≤ 800 lines**.
- Only touch files listed in `owned_paths`.
- Never embed any real API keys.

## Owned Paths
- `apple/Sources/PlumeTriageKit/SearchAiAnswerModels.swift` (new)
- `apple/Sources/PlumeTriageKit/SearchAiAnswerEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/SearchAiAnswerL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchAiAnswerController.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchAiAnswerStripView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchAiAnswerEvidenceView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift` (modify — minimal mount below `CrossLanguageSearchBarView`)

## Implementation Plan
1. **`PlumeTriageKit` Pure Models, Engine & L10n**:
   - Create `SearchAiAnswerModels.swift`:
     - `SearchAiAnswerOutputLanguage` (`auto`, `zhHans`, `en`, `ja`) with `resolvedLanguageCode(appLocaleCode:)` and localized title helper.
     - `SearchAiEvidenceItem` (`index: Int`, `messageId: String`, `sender: String`, `subject: String`, `detectedLanguage: String`, `bilingualTakeaway: String`, `originalSnippet: String`).
     - `SearchAiSuggestedQuery` (`id`, `query`, `rationale`).
     - `SearchAiAnswerSynthesis` (`query`, `outputLanguage`, `answerText`, `reasoningTrace`, `evidence: [SearchAiEvidenceItem]`, `suggestedQueries: [SearchAiSuggestedQuery]`, `citedIndices: [Int]`, `glossaryInjectedCount: Int`, `ttftMs: Int?`, `elapsedMs: Int`, `isDemo: Bool`, `isZeroHitRecovery: Bool`).
     - `SearchAiAnswerCacheKey` (Hashable struct combining normalized query, top-8 message IDs signature, and resolved output language).
   - Create `SearchAiAnswerEngine.swift`:
     - `detectLanguageSummary(for messages: [MessageSummary]) -> [String]` (lightweight script/Unicode detector returning compact language badges such as `EN`, `中文`, `日本語`, `한국어`, `FR/DE/ES`).
     - `buildPrompts(query:messages:outputLanguage:localeCode:) -> (system: String, prompt: String)` instructing the model to stream a concise, directly readable bilingual synthesis with inline `[1]`, `[2]` citations followed by a compact `---EVIDENCE---` JSON block (or zero-hit cross-language query recovery suggestions when `messages.isEmpty`), keeping prose readable DURING live streaming before the trailing structured block arrives!
     - `extractDisplayableStreamText(from rawStream: String) -> String` (strips any partial trailing `---EVIDENCE---` fence so users see clean live prose while streaming).
     - `parseCompletedResponse(rawText:reasoningTrace:query:messages:outputLanguage:glossaryInjectedCount:ttftMs:elapsedMs:isDemo:) -> SearchAiAnswerSynthesis` parsing inline `[N]` citations + `---EVIDENCE---` JSON safely with full fallback to matched `MessageSummary` rows.
     - `buildDemoStreamPlan(query:messages:outputLanguage:localeCode:)` returning realistic chunked reasoning deltas + bilingual answer deltas + structured evidence (or zero-hit query suggestions) grounded on the actual visible `store.messages`.
     - `markdownExport(for synthesis: SearchAiAnswerSynthesis, localeCode: String) -> String`.
   - Create `SearchAiAnswerL10n.swift`:
     - Symmetric `en` and `zh` string tables covering header title, idle prompt, Stream AI Answer button, Stop button, Regenerate, reasoning trace toggle (`Thinking…` / `Reasoning Trace`), telemetry badges (`TTFT`, `Glossary`), evidence section, zero-hit recovery banner, Copy Markdown, Copied toast, Continue in Ask Inbox, and AI-disabled hint.

2. **`PlumeTriageUI` Controller & Views**:
   - Create `SearchAiAnswerController.swift`:
     - `@MainActor @Observable package final class SearchAiAnswerController` (`package static let shared = SearchAiAnswerController()`).
     - Tracks `cache: [SearchAiAnswerCacheKey: SearchAiAnswerSynthesis]`, `activeKey: SearchAiAnswerCacheKey?`, `isStreaming: Bool`, `isDemoStreaming: Bool`, `isReasoningActive: Bool`, `liveText: String`, `liveReasoning: String`, `errorMessage: String?`, `glossaryInjectedCount: Int`, `ttftMs: Int?`, `elapsedMs: Int`, `charsPerSecond: Double`, `selectedOutputLanguage: SearchAiAnswerOutputLanguage = .auto`, `isExpanded: Bool = true`.
     - `startSynthesis(query:messages:store:forceRefresh:)`:
       - Checks in-memory cache first unless `forceRefresh`.
       - When `store.settings.ai.enabled` is true: launches `AiCompleteStreamHub.shared.start(client: store.client, prompt: prompts.prompt, system: prompts.system, scenario: .analysis, outputLanguage: resolvedLang, responseFormat: nil, glossary: nil, injectStoredGlossary: true)` and polls/observes `AiCompleteStreamHub.shared` cleanly in a `Task` (checking `activeStreamId` ownership so concurrent hub callers never cross-contaminate) to mirror `streamedText`, `reasoningText`, `isReasoningActive`, `ttftMs`, `elapsedMs`, `charsPerSecond`, `glossaryInjectedCount`, `errorMessage`, and finalize into `cache[key]` on completion.
       - When `store.isDemoMode || store.launchDemoMode` (and AI disabled): runs deterministic chunked async streaming via `SearchAiAnswerEngine.buildDemoStreamPlan(...)` with cancellation support.
       - Otherwise sets a helpful non-blocking AI-disabled guidance state (with Settings link).
     - `stop(using client: PlumeAPIClient)` cancels either the demo stream task or `AiCompleteStreamHub.shared.cancel(using: client)`.
   - Create `SearchAiAnswerStripView.swift`:
     - Compact Atelier glass container (`PlumeMetrics.radiusSm + 2`, `palette.accentAi` accent styling) displayed only when `!store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty`.
     - Header row: sparkles icon + title + hit-count & language-mix pills + output language menu + primary CTA (**Stream AI Answer** when idle, **Stop** while streaming, **Regenerate** when completed) + collapse chevron.
     - Streaming / Completed body:
       - Live telemetry strip (`TTFT`, `elapsed`, `chars/s`, `Glossary N`, `Demo` / `Live` pill).
       - Collapsible **Reasoning Trace** disclosure showing live/completed `complete_text_reasoning`.
       - Streamed bilingual answer text (`textSelection(.enabled)`) + clickable `[1] [2] ...` citation pills that jump to `store.selectedMessageId = item.messageId`.
       - Zero-hit recovery suggested query chips that set `store.searchText = suggestion.query` on click.
       - Embeds `SearchAiAnswerEvidenceView` for expandable bilingual evidence rows + **Copy Markdown** + **Continue in Ask Inbox** (`store.openBriefingSheet(mode: .ask)`).
   - Create `SearchAiAnswerEvidenceView.swift`:
     - Renders expandable bilingual evidence cards (citation index pill, sender, subject, detected language badge, localized takeaway, Jump button) and bottom action bar (Copy Markdown with transient Copied checkmark + Continue in Ask Inbox).

3. **`PlumeApp` Minimal Mount**:
   - In `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`, right below `CrossLanguageSearchBarView(store: store)`, mount `SearchAiAnswerStripView(store: store)` with `PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion)`. Ensure `import PlumeTriageUI` is present (already imported for `CrossLanguageSearchBarView`).

## Definition of Done (Code Review Checklist — No Build/Test Commands)
- All Swift 6 types, `@MainActor`, `Sendable`, and `package` visibilities match `PlumeTriageKit` / `PlumeTriageUI` / `PlumeApp` conventions.
- Real AI mode uses `AiCompleteStreamHub.shared` (`ai.complete_text_stream`, scenario `.analysis`, `injectStoredGlossary: true`) and cancels via `ai.cancel_stream`.
- `--demo` mode streams realistic reasoning + bilingual synthesis + clickable citations cleanly without requiring an API key.
- Every EN/ZH L10n key is 100% symmetric; zero files exceed 800 lines; zero locked or out-of-scope files modified.
