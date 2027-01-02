# Ticket: ai-search-history-bilingual-query-strategist-studio-01

## Objective
Add the **Search History AI Bilingual Query Strategist, Zero-Hit Rewriter & Smart View Studio** to `PlumeTriageKit` and `PlumeTriageUI`, embedded cleanly into `SearchHistoryPopoverView`.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-verification round.
- Focus on clean, warning-free, strictly compiling Swift 6 production code, keeping every file ≤ 800 lines, symmetric EN/ZH localization keys, and complete `--demo` support.

## Owned Paths (Do NOT touch files outside this list)
- `apple/Sources/PlumeTriageKit/SearchHistoryAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/SearchHistoryAiL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/SearchHistoryAiEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchHistoryAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchHistoryAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchHistoryPopoverView+AiStrategist.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SearchHistoryPopoverView.swift`

## Implementation Checklist
1. **Read Reference Files First**:
   - Inspect `apple/Sources/PlumeTriageUI/Views/SearchHistoryPopoverView.swift`, `apple/Sources/PlumeAppCore/State/AppStore+SearchHistory.swift`, `apple/Sources/PlumeClient/PlumeClient+AI.swift` (`aiCompleteText` exact signature), and `apple/Sources/PlumeModels/SavedSearch` (in `ProductivityModels.swift` or `SearchQueryModels.swift`) to verify exact `SavedSearch` initializer and `AppStore` properties (`store.searchText`, `store.messages`, `store.savedSearches`, `store.applyRecentSearchQuery`, `store.client.upsertSavedSearch`, `store.showActionToast`).
2. **Domain Models & L10n (`PlumeTriageKit`)**:
   - `SearchHistoryAiModels.swift`:
     - `SearchHistoryAiTargetLanguage` (`en`, `zhHans`, `ja`, `de`, `fr`, `ko`, `es`)
     - `SearchHistoryAiMode` (`bilingualRewrite`, `zeroHitDoctor`, `topicClusters`)
     - `SearchHistoryAiRewriteSuggestion` (`id`, `title`, `query`, `languageBadge`, `operatorsUsed: [String]`, `rationale`, `expectedRecallLabel`)
     - `SearchHistoryAiZeroHitDiagnosis` (`issueSummary`, `rootCauses: [String]`, `recoveryQueries: [SearchHistoryAiRewriteSuggestion]`)
     - `SearchHistoryAiTopicCluster` (`id`, `topicTitle`, `bilingualSubtitle`, `sourceQueries: [String]`, `combinedQuery`, `suggestedSmartViewName`, `suggestedSmartViewIcon`, `suggestedAskPrompt`)
     - `SearchHistoryAiReport` (`focusQuery`, `currentHitCount`, `targetLanguage`, `rewrites`, `zeroHitDiagnosis`, `topicClusters`, `usedLiveAi`, `generatedAt`)
   - `SearchHistoryAiL10n.swift`: complete symmetric EN & ZH localization dictionary.
3. **Engine (`SearchHistoryAiEngine.swift`)**:
   - Build structured JSON prompt for `client.aiCompleteText` (`scenario: .search`, `responseFormat: "json"`) taking `focusQuery`, `recentEntries`, `currentHitCount`, `targetLanguage`, `localeCode`, and active `TranslationGlossaryStore` terms.
   - Tolerant JSON parser (strips markdown code fences, gracefully fills missing sections).
   - Rich deterministic `--demo` / offline engine that analyzes the real `focusQuery` and `recentEntries` (including the 3 demo seed queries) to produce authentic EN/ZH/JA/DE/FR/KO/ES bilingual query expansions, realistic zero-hit diagnostics when `currentHitCount <= 2`, and 3 actionable bilingual topic clusters with ready-to-save Smart View names and combined queries.
4. **UI (`PlumeTriageUI`)**:
   - `SearchHistoryAiDrawerView.swift`: compact collapsible inline card inside `SearchHistoryPopoverView` showing:
     - Zero-hit rescue highlight banner when `!store.searchText.isEmpty && store.messages.isEmpty`
     - Top 2 instant bilingual query suggestion chips (1-click applies query & closes popover)
     - "Open AI Query Studio" button.
   - `SearchHistoryAiStudioSheetView.swift`: 680×560 Atelier studio sheet with:
     - Header bar: focus query picker (active search or any recent history entry), 7-language target selector, Refresh AI button, Live/Demo badge.
     - 3 segmented tabs:
       1. **Bilingual Rewrites**: ranked cross-language query cards with operator badges, bilingual rationale, 1-click "Run Search" & "Copy Query".
       2. **Zero-Hit Doctor**: root-cause breakdown chips + 3 relaxed/translated recovery queries with recall-gain indicators and 1-click "Try Query".
       3. **Topic Memory & Smart Views**: clustered history cards showing grouped past queries, combined bilingual query, 1-click "Run Cluster", 1-click "Save Smart View" (persists via `store.client.upsertSavedSearch` and appends to `store.savedSearches` with toast), and 1-click "Copy Ask-Inbox Prompt".
   - `SearchHistoryPopoverView+AiStrategist.swift` & `SearchHistoryPopoverView.swift`:
     - Add subtle AI Strategist sparkle toggle button in the popover header, render `aiStrategistSection` cleanly between operators and recent searches (or below recent searches), and present `SearchHistoryAiStudioSheetView` via `.sheet`.
     - Ensure `SearchHistoryPopoverView.swift` stays compact (~300 lines, well under 800).

## Definition of Done
- Clicking the Search History icon in the inbox toolbar exposes the AI Bilingual Query Strategist drawer and full Studio Sheet.
- Supports live `ai.complete_text` (Responses API) and deterministic `--demo` fallback across EN & ZH locales.
- One-click Apply Search and one-click Save Smart View work end-to-end with user feedback.
- All files ≤ 800 lines, zero third-party Swift packages, Swift 6 `package` access compliance, and zero touches outside `owned_paths`.
