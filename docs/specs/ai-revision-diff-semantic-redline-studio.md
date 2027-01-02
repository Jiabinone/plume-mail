# AI Revision Diff Semantic Redline & Cross-Language Counter-Proposal Studio

## 1. Problem & Product Goal
When negotiating contracts, SOWs, pricing quotes, or project timelines over multi-revision email threads—especially across languages—Plume's `EmailRevisionDiffSheetView` shows accurate line/token diffs (`+` / `−` / `~`), including a built-in `--demo` revision pair. However, raw line diffs bury subtle high-stakes commercial or legal shifts (e.g., payment terms quietly moved from Net 30 to Net 60, liability cap lowered, delivery SLA relaxed, or foreign-language clause wording altered) amid harmless formatting edits.

This feature elevates `EmailRevisionDiffSheetView` with an integrated **AI Semantic Redline & Cross-Language Counter-Proposal Studio** powered by Responses API (`ai.draft_reply`) + SQLite caching (`translation.cache_get`/`cache_set`) + `TranslationGlossaryStore`:
1. Translates and explains substantive revision changes side-by-side in the user's preferred language;
2. Classifies every substantive edit by business/legal domain (`Pricing`, `Timeline/SLA`, `Legal/Liability`, `Scope`, `Wording`) and severity (`Critical`, `Watch`, `Favorable`, `Neutral`), with click-to-jump directly to the matching diff hunk;
3. Generates a clause-referencing **Cross-Language Counter-Proposal Reply** in the counterparty's language with mother-tongue back-translation and deterministic numeric/currency/date preservation verification, ready to open in Compose.

## 2. User Experience & Core Flows

### 2.1 Toolbar Trigger & Collapsible AI Redline Drawer inside `EmailRevisionDiffSheetView`
- Add an **"AI Redline Brief"** (`sparkles`) toggle pill in `EmailRevisionDiffSheetView`'s toolbar (via `EmailRevisionDiffSheetView+AiRedline.swift`) plus target language switcher (`TranslationTargetLanguage`) and Refresh button.
- Clicking expands a sleek, scrollable side or top collapsible drawer (`EmailRevisionAiRedlineDrawerView.swift`) integrated cleanly inside the 840×590 sheet (without breaking unified or split diff scrolling):
  - **Executive Delta Banner**: 1–2 sentence bottom-line verdict (e.g., *"Counterparty extended payment terms to Net 60 and narrowed warranty window; pricing unchanged"*) + severity tally pills (`Critical`, `Watch`, `Favorable`).
  - **Substantive Change Cards**: Each card displays:
    - Category icon & badge (`Pricing / Financial`, `Timeline / SLA`, `Legal / Liability`, `Scope / Deliverables`, `Wording / Cosmetic`);
    - Severity pill (`Critical` danger, `Watch` warning, `Favorable` success, `Neutral` subtle);
    - **Before → After Delta** with **Bilingual Translation** (original changed clause snippet + translated plain-language explanation respecting `TranslationGlossaryStore.shared`);
    - **Impact & Watchout** 1-line analysis;
    - **"Jump to Hunk"** button that maps the change's `hunkIndex` / matched diff line to `activeHunkCursor` and scrolls the diff viewer straight to that hunk!
  - **Footer Actions inside Drawer**:
    - **"Copy Redline Memo (Markdown)"**;
    - **"Draft Counter-Proposal"** button launching `EmailRevisionAiCounterDraftSheetView`.

### 2.2 Cross-Language Counter-Proposal Sheet (`EmailRevisionAiCounterDraftSheetView.swift`)
- Dedicated 640×480 Atelier sheet allowing the user to turn redline findings directly into an executive negotiation reply:
  - **Select Clauses to Push Back On**: Checkboxes pre-selecting all `Critical` and `Watch` changes from the AI redline report.
  - **Negotiation Stance**: `Firm & Protect Terms` / `Balanced Compromise` / `Accept with Clarifications`.
  - **Reply Language**: Auto-detected from the target email (`Auto (<Lang>)` or manual `TranslationTargetLanguage`).
  - **Optional User Instruction**: e.g., "Keep Net 30 and cap liability at 12 months fees."
  - **Generate / Regenerate**: Calls `ai.draft_reply` (or `--demo` fixture) returning:
    - Editable **Subject** & **Body** in the counterparty's language;
    - **Mother-Tongue Back-Translation Card**;
    - **Deterministic Factual Preservation Strip** validating numbers, currency amounts, percentages, and dates against the selected redline items.
  - **Actions**: **"Open in Compose"** (populates `store.prepareReply` or `store.composeState` + `openWindow(id: "compose")`) and **"Copy Draft"**.

## 3. Architecture & Data Contracts

### 3.1 `PlumeReaderKit` (Pure Swift, `Sendable`, Zero UI Imports)
- `EmailRevisionAiModels.swift`:
  - `EmailRevisionChangeCategory` (`pricing`, `timelineSla`, `legalLiability`, `scope`, `wording`).
  - `EmailRevisionRiskSeverity` (`critical`, `watch`, `favorable`, `neutral`).
  - `EmailRevisionSemanticChange` (`Identifiable`, `Codable`, `Sendable`, `Equatable`): `id`, `title`, `category`, `severity`, `beforeExcerpt`, `afterExcerpt`, `bilingualSummary`, `impactNote`, `hunkIndex` (`Int?`), `matchedLineHint` (`String?`).
  - `EmailRevisionAiReport` (`Codable`, `Sendable`, `Equatable`): `detectedLanguage`, `executiveSummary`, `overallRisk` (`EmailRevisionRiskSeverity`), `changes`, `unchangedAssurances`, `fromCache`, `generatedAt`.
  - `EmailRevisionNegotiationStance` (`firm`, `balanced`, `clarifyAndAccept`).
  - `EmailRevisionCounterDraft` (`Codable`, `Sendable`): `targetLanguage`, `subject`, `body`, `backTranslation`, `negotiationNote`.
  - `EmailRevisionFactualToken` (`token`, `preserved`).
- `EmailRevisionAiEngine.swift`:
  - `buildCompactDiffDigest(result:base:target:maxLines:)` -> serializes changed hunks (`-`, `+`, `~` with hunk indices `#0`, `#1`, ...) cleanly for LLM prompt budgeting (≤ 6,000 chars).
  - `cacheKey(baseId:targetId:targetLanguage:glossaryFingerprint:)` -> `"rev_diff_ai:\(baseId):\(targetId):\(targetLanguage.rawValue):\(glossaryFingerprint)"`.
  - `detectRevisionLanguage(base:target:) -> TranslationTargetLanguage` via `NaturalLanguage.NLLanguageRecognizer`.
  - `buildRedlinePrompt(diffDigest:base:target:targetLanguage:glossaryEntries:)` -> strict JSON prompt referencing hunk indices and glossary rules.
  - `parseRedlineResponse(rawText:diffResult:targetLanguage:localeCode:)` -> resilient JSON parser + automatic hunk-index resolution (`resolveHunkIndex` matching `matchedLineHint` / `afterExcerpt` against `diffResult.lines` if model omits `hunk_index`).
  - `buildCounterProposalPrompt(report:selectedChanges:stance:targetLanguage:nativeLanguage:userNote:glossaryEntries:)` & `parseCounterProposalResponse(...)`.
  - `verifyFactualPreservation(changes:draft:)`: checks currency amounts, percentages, day/month numbers, and dates.
  - `renderMarkdownRedlineMemo(report:base:target:localeCode:)`.
  - `demoRedlineReport(for:base:target:targetLanguage:localeCode:)`, `demoCounterProposal(...)`, and `heuristicFallbackReport(diffResult:localeCode:)` (when AI is disabled outside `--demo`).
- `EmailRevisionAiL10n.swift`:
  - Complete `en` and `zh-Hans` dictionary with 100% key parity.

### 3.2 `PlumeReaderUI`
- `EmailRevisionAiRedlineDrawerView.swift` (≤ 380 lines): Executive summary header, severity filter chips, substantive change cards with bilingual delta & "Jump to Hunk" button, Copy Markdown Memo, and "Draft Counter-Proposal" CTA.
- `EmailRevisionAiCounterDraftSheetView.swift` (≤ 380 lines): Clause checkboxes, stance & language pickers, editable counter-proposal, mother-tongue back-translation, factual check strip, Copy & Open in Compose.
- `EmailRevisionDiffSheetView+AiRedline.swift` (≤ 260 lines): AI Redline toolbar controls, SQLite cache lookup/persist, `store.client.aiDraftReply` invocation (anchored on `targetMessageId ?? currentMessageId`), hunk-jump coordination, and demo/fallback routing.
- Minimal wiring in `EmailRevisionDiffSheetView.swift` (~25 lines, keeping it comfortably ≤ 620 lines).

## 4. Privacy & Safety Invariants
- Never invoke live AI RPCs when `store.settings.ai.enabled == false` (serve rich `--demo` fixture in demo mode, or deterministic heuristic fallback + "Enable AI" prompt otherwise).
- Cache invalidates automatically when swapping `base`/`target` pair, changing target language, or editing `TranslationGlossaryStore`.
- Counter-proposal drafts are always editable and handed off to Compose/clipboard—never auto-sent.
- Zero third-party packages; all files ≤ 800 lines; full Swift 6 `Sendable` safety.
