# Ticket: AI Natural-Language Smart View Architect & Bilingual Query Explainer Studio

- **ID**: `ai-saved-view-architect-and-bilingual-query-studio-01`
- **Spec**: `docs/specs/ai-saved-view-architect-and-bilingual-query-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast-Dev Zero-Compile Contract (MANDATORY)
- **DO NOT** write unit test files (`*Tests.swift`).
- **DO NOT** run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.
- Focus on clean, warning-free, Swift 6–strict production code.
- Keep EVERY created or modified file strictly **<= 750 lines** (hard redline is 800). Verify with `wc -l` on your owned files before committing.
- Never write any real API key or private endpoint URL anywhere in code, comments, or fixtures.

## Owned Paths (Strictly Bounded)
Create / modify ONLY these 6 files:
1. `apple/Sources/PlumeTriageKit/SavedViewAiArchitectModels.swift` (new)
2. `apple/Sources/PlumeTriageKit/SavedViewAiArchitectL10n.swift` (new)
3. `apple/Sources/PlumeTriageKit/SavedViewAiArchitectEngine.swift` (new)
4. `apple/Sources/PlumeTriageUI/Views/SavedViewEditorSheet.swift` (edit)
5. `apple/Sources/PlumeTriageUI/Views/SavedViewEditorSheet+AiArchitect.swift` (new)
6. `apple/Sources/PlumeTriageUI/Views/SavedViewAiArchitectCardView.swift` (new)

## Implementation Checklist

### Step 1: Pure-Swift Domain Models, L10n & Engine (`PlumeTriageKit`)
- [ ] **`SavedViewAiArchitectModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
  - Define `SavedViewAiStarterIdea` (4 curated cross-language starter ideas: Cross-Border Invoices, Unread VIP Contracts 30d, Travel & Shipments, Security & Alerts), `SavedViewAiSynonymCandidate` (`id`, `term`, `languageTag`, `isSelected`), `SavedViewAiProposal` (`suggestedName`, `structuredQuery`, `baseQuery`, `suggestedIcon`, `suggestedColor`, `aiExplanation`, `synonymCandidates`, `usedLiveAi`), `SavedViewAiExplanationBullet` (`id`, `icon`, `text`, `isWarning`), and `SavedViewAiQueryExplanation` (`summarySentence`, `bullets`, `broadeningTip`, `broadenedQuery`).
- [ ] **`SavedViewAiArchitectL10n.swift`**:
  - Provide `public enum SavedViewAiArchitectL10n: Sendable` with `string(_ key: String, localeCode: String)` and `format(_ key: String, localeCode: String, _ args: CVarArg...)`.
  - Guarantee 100% 1:1 key parity between `en` and `zhHans` tables for all UI labels, starter ideas, explanation phrases, broadening tips, language tags, and AI-disabled CTA.
- [ ] **`SavedViewAiArchitectEngine.swift`**:
  - Import `Foundation`, `PlumeModels`.
  - Reuse existing `SearchQueryParser`, `SavedViewQueryBuilderEngine`, `SavedViewFormDraft`, and `CrossLanguageSearchEngine` cleanly (do NOT duplicate their parsers).
  - Implement FNV-1a cache key helper (`saved_view_ai:<hash>:<locale>:<xlang>`) + JSON encode/decode for `SavedViewAiProposal`.
  - Implement `parsePromptHeuristically(prompt:, localeCode:, includeCrossLanguage:, referenceDate:) -> SavedViewAiProposal`:
    - Recognizes EN & ZH natural-language intents: unread/未读 (`is:unread`), VIP/重要 (`is:vip`), starred/星标 (`is:starred`), pinned/置顶 (`is:pinned`), attachment/附件/PDF (`has:attachment`), 7d/7天/week (`after:<7d>`), 30d/30天/month (`after:<30d>`), updates/receipts/账单 (`category:updates`), sender email/domain mentions (`from:...`), and topic keywords expanded via `CrossLanguageSearchEngine` built-in lexicon.
    - Infers concise localized `suggestedName`, valid `suggestedIcon` (from `SavedViewQueryBuilderEngine.editorIconOptions`), and valid `suggestedColor` (from `SavedViewFormDraft.colorOptions`).
  - Implement `buildProposal(from parseResult: AiParseSearchResult, originalPrompt:, localeCode:, includeCrossLanguage:, extraAiTerms:) -> SavedViewAiProposal`:
    - Takes `parseResult.structuredQuery` from `ai.parse_search`, extracts primary keyword via `CrossLanguageSearchEngine.extractPrimaryKeyword(from:)`, gathers local lexicon + `extraAiTerms` synonyms as `SavedViewAiSynonymCandidate`, and builds `structuredQuery` via `CrossLanguageSearchEngine.applyingAllExpandedTerms(...)` when `includeCrossLanguage` is true.
  - Implement `rebuildQuery(for proposal: SavedViewAiProposal) -> String` when the user toggles individual `synonymCandidates` on or off.
  - Implement `explainQuery(_ rawQuery: String, matchCount: Int, localeCode: String) -> SavedViewAiQueryExplanation`:
    - Parses `rawQuery` via `SearchQueryParser.parse(rawQuery)` and builds localized human-readable bullets for every active filter (`from:`, `to:`, `has:attachment`, `is:unread`, `is:vip`, `is:starred`, `is:pinned`, `is:muted`, `after:`, `before:`, `category:`, `label:`, and multilingual `a|b|c` OR-group terms).
    - When `matchCount == 0` and query has restrictive filters (`after:`, `is:unread`, or `is:vip`), computes a sensible `broadenedQuery` + `broadeningTip` so the user can relax the view in one click.

### Step 2: Sheet Integration & Atelier Views (`PlumeTriageUI`)
- [ ] **`SavedViewEditorSheet.swift`** (keep total <= 530 lines!):
  - Change ONLY the minimal needed existing properties (`draft`, `localeCode`, `selectedTint`, `matchPreview`, `palette`, `reduceMotion`) from `private` to `internal` so `+AiArchitect.swift` compiles cleanly without visibility errors.
  - Add `internal` `@State` properties (`showAiArchitect`, `aiPromptText`, `aiIncludeCrossLanguage`, `aiProposal`, `isRunningAiArchitect`, `aiErrorMessage`, `undoDraftSnapshot`, `aiArchitectTask`).
  - Add a compact **"AI Architect"** toggle button in `sheetHeader` (sparkles icon, `palette.accentAi` when expanded; default `showAiArchitect = !isEditingExisting` so creating a new Saved View welcomes the user with AI Architect right away, while editing an existing view keeps it one click away!). Also show a subtle **"Undo AI"** button when `undoDraftSnapshot != nil`.
  - Render `aiArchitectSection` at the top of the `ScrollView` content when `showAiArchitect` is true, and render `SavedViewQueryExplainerStripView` right below `SavedViewMatchPreviewBanner` whenever `!draft.trimmedQuery.isEmpty`.
  - Adjust sheet width gracefully to `512` (so chips and bilingual explanation breathe cleanly without horizontal overflow) and cancel `aiArchitectTask` in `.onDisappear`.
- [ ] **`SavedViewEditorSheet+AiArchitect.swift`**:
  - Implement `aiArchitectHeaderControls`, `aiArchitectSection`, `queryExplainerSection`, `runAiArchitect()`, `applyStarterIdea(_ idea:)`, `applyAiProposal(_ proposal:)`, `toggleProposalSynonym(_ candidateId:)`, `applyBroadenedQuery(_ broadenedQuery:)`, and `undoAiApply()`.
  - Determine `isDemoActive = store.isDemoMode || store.launchDemoMode`.
  - Outside `--demo`, check/store SQLite cache (`store.client.getTranslationCache`/`setTranslationCache`).
  - In Live AI mode (`store.settings.ai.enabled && !isDemoActive`):
    - Call `store.client.aiParseSearch(query: prompt, locale: localeCode, todayDate: SavedViewQueryBuilderEngine.utcDateString(daysAgo: 0))` (no `message_id` anchor required!).
    - If `aiIncludeCrossLanguage` is true and the parsed query contains a free-text keyword whose local `CrossLanguageSearchEngine` lexicon returns fewer than 2 cross-language synonyms, optionally call `store.client.aiTranslateText(subject: keyword, body: ..., targetLanguage: oppositeLang)` to harvest extra bilingual equivalents cleanly.
    - Merge via `SavedViewAiArchitectEngine.buildProposal(...)`.
  - In `--demo` mode or when `!store.settings.ai.enabled`, compile deterministically via `SavedViewAiArchitectEngine.parsePromptHeuristically(...)` without touching production cache.
- [ ] **`SavedViewAiArchitectCardView.swift`**:
  - Define `SavedViewAiArchitectCardView` (Atelier card with prompt field, Generate button, Cross-Language Synonyms toggle, 4 starter idea chips, proposal preview box with interactive toggleable synonym pills + suggested Name/Icon/Color preview + **"Apply to View"** button, and AI-disabled `@Environment(\.openSettings)` hint).
  - Define `SavedViewQueryExplainerStripView` in the same file: compact bilingual plain-language breakdown of the active `draft.query` with icon bullets + optional zero-match **"Broaden Filter"** one-click button.

## Static Pre-Commit Checks (No Build/Test Commands)
1. Check `wc -l` on all 6 owned files — every single file must be **<= 750 lines**.
2. Verify every `SavedViewAiArchitectL10n.string(...)` / `.format(...)` key exists in BOTH `en` and `zhHans` tables.
3. Verify Swift 6 `Sendable` / access-level consistency (`public` in `PlumeTriageKit`, `internal` across `SavedViewEditorSheet.swift` and `+AiArchitect.swift`) and explicit imports (`PlumeModels`, `PlumeAppCore`, `PlumeClient`, `PlumeTriageKit`, `SwiftUI`).
4. Verify zero hardcoded API keys or private endpoints.
