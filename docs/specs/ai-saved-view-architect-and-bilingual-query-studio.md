# AI Natural-Language Smart View Architect & Bilingual Query Explainer Studio

## 1. Problem & User Value

Saved Smart Views in Plume Mail's sidebar let power users maintain persistent filtered lenses over their mailbox (e.g., unread VIP contracts, overseas vendor invoices, recent flight/hotel confirmations, or unreplied attachments). Currently `SavedViewEditorSheet` provides starter presets and toggle chips, but creating nuanced cross-language smart views still requires users to remember Search 2.0 operators (`from:`, `has:attachment`, `after:YYYY-MM-DD`, `is:unread`, `is:vip`, `category:`) and manually type multilingual `a|b|c` OR-group synonyms (`invoice|发票|請求書`).

Plume Mail already ships the Rust daemon `ai.parse_search` RPC (`store.client.aiParseSearch(query:locale:todayDate:)`) and the pure-Swift `CrossLanguageSearchEngine` + `SavedViewQueryBuilderEngine.evaluateLocalMatches`. This feature connects them directly inside `SavedViewEditorSheet` with an **AI Smart View Architect & Bilingual Query Explainer Studio**:
- Describe any mailbox lens in natural Chinese or English (e.g., `"过去30天来自日本或欧洲客户的未读发票和合同附件"` / `"Unread VIP contract proposals with PDFs from the last 14 days"`).
- AI compiles a canonical Search 2.0 structured query, auto-expands cross-language `|` OR-group keyword synonyms (`invoice|发票|請求書`), suggests an idiomatic view name + SF Symbol icon + accent color, explains in plain bilingual prose **exactly what emails match and what gets excluded**, and shows the **live match count** against `store.messages` before saving!

## 2. Goals & Non-Goals

### Goals
1. **Natural-Language Smart View Compiler (`ai.parse_search` + Bilingual Expansion)**:
   - Collapsible/inline **AI Smart View Architect** card at the top of `SavedViewEditorSheet` (expanding sheet width gently from `468` to `520` for comfortable reading without clutter).
   - Natural-language prompt input + 4 quick cross-language example chips (e.g., *Cross-Border Invoices & Receipts*, *Unread VIP Contracts (30d)*, *Travel & Shipment Updates*, *Engineering Alerts & Security*).
   - Calls `store.client.aiParseSearch(query: prompt, locale: localeCode, todayDate: todayUtc)` in Live AI mode (which requires **no `message_id` anchor** and works even on empty mailboxes!).
   - Enriches free-text keywords with cross-language OR-group synonyms (`EN / ZH / JA`) via `CrossLanguageSearchEngine` built-in 24-cluster lexicon plus optional Responses API expansion (`store.client.aiTranslateText` / `ai.draft_reply`) when the user enables **"Include Cross-Language Synonyms (`a|b|c`)"**.
2. **Interactive Cross-Language Synonym Pills & Plain-Language Bilingual Query Explainer**:
   - Displays every suggested cross-language term as a clickable toggle chip so the user can include/exclude individual multilingual synonyms (`invoice`, `发票`, `請求書`) with real-time update to `draft.query` and live match count!
   - Renders a **Plain-Language Bilingual Query Explainer** (`SavedViewAiQueryExplanation`) that translates the current `draft.query` (whether written by AI or edited manually by the user!) into human-readable EN / ZH-Hans bullets:
     - Included criteria (sender, read state, VIP, attachments, date window, category, multilingual keyword group),
     - Broadness / zero-match diagnostic warning if local preview shows `0` matches with one-click **"Broaden Date / Remove Strictest Filter"** suggestion.
3. **One-Click Apply (Name + Query + Icon + Color) & Instant Undo**:
   - Suggests a clean localized view title, matching SF Symbol from `SavedViewQueryBuilderEngine.editorIconOptions`, and matching color from `SavedViewFormDraft.colorOptions`.
   - Applies to `draft` in one click while saving `previousDraftSnapshot` for instant **Undo AI Apply**.
4. **SQLite Cache, Offline `--demo` Mode & AI-Disabled Graceful Fallback**:
   - Caches AI architect results by normalized prompt + locale + cross-language toggle (`saved_view_ai:<fnv1a>:<locale>:<xlang>`) via `translation.cache_get`/`cache_set` outside `--demo`.
   - In `--demo` mode, compiles natural-language EN/ZH prompts deterministically with rich bilingual synonyms, plain-language explanations, and realistic local demo mailbox matches without calling the network or poisoning cache.
   - Outside `--demo` with `!store.settings.ai.enabled`, still provides instant local heuristic NL parsing + 24-cluster `CrossLanguageSearchEngine` bilingual expansion + live plain-language query explainer, alongside a subtle `@Environment(\.openSettings)` button to enable cloud Responses API parsing.

### Non-Goals
- No changes to Rust daemon RPCs (`ai.parse_search` already exists and is wired in `PlumeClient+AI.swift`).
- No overlap with `RulesAuditorAndSimulatorView` or `MailRuleAiCopilot*` in-flight files.
- No changes to `SavedViewQueryBuilderEngine.swift` or `CrossLanguageSearchEngine.swift`.

## 3. Architecture & File Ownership

### `PlumeTriageKit` (Pure Swift, `Sendable`, Zero UI Imports)
1. `apple/Sources/PlumeTriageKit/SavedViewAiArchitectModels.swift`
   - `SavedViewAiStarterIdea`: `id`, `titleKey`, `promptKey`, `icon`, `color` (4 cross-language starter prompts).
   - `SavedViewAiSynonymCandidate`: `id`, `term`, `languageTag` (`en`/`zh`/`ja`), `isSelected`
   - `SavedViewAiProposal`: `suggestedName`, `structuredQuery`, `baseQuery`, `suggestedIcon`, `suggestedColor`, `aiExplanation`, `synonymCandidates: [SavedViewAiSynonymCandidate]`, `usedLiveAi: Bool`
   - `SavedViewAiExplanationBullet`: `id`, `icon`, `text`, `isExclusionOrWarning`
   - `SavedViewAiQueryExplanation`: `summarySentence`, `bullets: [SavedViewAiExplanationBullet]`, `broadeningTip: String?`, `broadenedQuery: String?`
2. `apple/Sources/PlumeTriageKit/SavedViewAiArchitectL10n.swift`
   - `public enum SavedViewAiArchitectL10n: Sendable` with 100% 1:1 EN/zh-Hans key parity under `saved_view_ai.*`.
3. `apple/Sources/PlumeTriageKit/SavedViewAiArchitectEngine.swift`
   - Cache key helper (`saved_view_ai:...`) + JSON encode/decode.
   - `parsePromptHeuristically(prompt:, localeCode:, includeCrossLanguage:, referenceDate:) -> SavedViewAiProposal`: deterministic NL parser handling EN & ZH phrases for unread/未读, VIP/重要, starred/星标, attachment/附件/PDF, recency (`7天`/`30天`/`last week`/`last 30 days`), sender domains/names, categories (`updates`/`newsletters`), plus `CrossLanguageSearchEngine` bilingual synonym lookup and automatic name/icon/color inference.
   - `buildProposal(from parseResult: AiParseSearchResult, originalPrompt:, localeCode:, includeCrossLanguage:, extraSynonyms:) -> SavedViewAiProposal`: merges live `ai.parse_search` result with sanitized cross-language OR-group expansion (using `CrossLanguageSearchEngine.applyingAllExpandedTerms`), validated icon (constrained to `SavedViewQueryBuilderEngine.editorIconOptions`), and validated color (constrained to `SavedViewFormDraft.colorOptions`).
   - `explainQuery(_ rawQuery: String, matchCount: Int, localeCode: String) -> SavedViewAiQueryExplanation`: deterministic, instant bilingual plain-language explainer of any Search 2.0 query (including `a|b|c` multilingual OR-groups) + smart zero-match broadening tip (e.g., removing `after:` date cutoff or `is:unread` filter).
   - `extractAiSynonymCandidates(from rawTranslation:, sourceTerm:) -> [SavedViewAiSynonymCandidate]` for enriching live AI synonym suggestions cleanly.

### `PlumeTriageUI` (Native SwiftUI Atelier)
4. `apple/Sources/PlumeTriageUI/Views/SavedViewEditorSheet.swift`
   - Minimal surgical edits (keep total <= 530 lines):
     - Promote ONLY the needed existing properties (`draft`, `localeCode`, `selectedTint`, `matchPreview`, `palette`, `reduceMotion`) from `private` to `internal` for sibling extension access.
     - Add `internal` `@State` properties (`showAiArchitect`, `aiPromptText`, `aiIncludeCrossLanguage`, `aiProposal`, `isRunningAiArchitect`, `aiErrorMessage`, `undoDraftSnapshot`, `aiArchitectTask`).
     - Place compact **"AI Architect"** toggle pill in `sheetHeader` (and optional **"Undo AI"** button when `undoDraftSnapshot != nil`).
     - Render `SavedViewAiArchitectCardView` above `nameSection` inside the scroll view when `showAiArchitect` is active (plus always render the compact **Plain-Language Query Explainer** strip directly beneath `livePreviewSection` whenever `!draft.trimmedQuery.isEmpty`).
     - Widen sheet gently to `520` when `showAiArchitect` is true (or fixed `508` with responsive padding) and cancel `aiArchitectTask` in `.onDisappear`.
5. `apple/Sources/PlumeTriageUI/Views/SavedViewEditorSheet+AiArchitect.swift`
   - Async orchestration (`runAiArchitect()`, `applyAiProposal(_ proposal:)`, `toggleSynonymCandidate(_ candidate:)`, `applyBroadenedQuery(_ query:)`, `undoAiApply()`).
   - Live AI path: calls `store.client.aiParseSearch(query: prompt, locale: localeCode, todayDate: todayUtc)` first, then if `aiIncludeCrossLanguage` and a primary free-text keyword exists with sparse local lexicon hits, calls `store.client.aiTranslateText(subject: keyword, body: ..., targetLanguage: oppositeLang)` to discover additional bilingual synonyms cleanly.
   - Uses SQLite `getTranslationCache`/`setTranslationCache` only outside `--demo`.
6. `apple/Sources/PlumeTriageUI/Views/SavedViewAiArchitectCardView.swift`
   - Crisp Plume Atelier card with:
     - Natural-language prompt field + Enter-to-generate + **"Include Cross-Language Synonyms (`a|b|c`)"** toggle.
     - 4 one-click starter idea chips.
     - Proposal result box: suggested Name + Icon/Color preview badge, live AI explanation, interactive cross-language synonym toggle pills (`EN`/`ZH`/`JA` tags), and **"Apply to View"** primary button.
     - Compact `SavedViewQueryExplainerStripView` (defined in the same file) showing human-readable bilingual breakdown of the active query + zero-match **"Broaden Query"** quick-fix button.
     - Subtle `@Environment(\.openSettings)` link when AI is disabled outside `--demo`.

## 4. Verification Plan (Deferred to Consolidated Verification Round)
- Fast-dev zero-compile mode: compilation, file-size checks, unit tests, and Zero-Hijack Peekaboo UI checks (`--view unified_inbox --lang en`, `--lang zh-Hans`, `--appearance dark` opening Sidebar -> New/Edit Saved View) are deferred to the scheduled 3-round verification pass.
