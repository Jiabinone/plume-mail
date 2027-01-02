# Compose AI Native-Fluency Proofreader, L1-Interference & Honorifics Studio

## Background & User Pain
Non-native professionals frequently compose or hand-edit foreign-language emails directly in English, Japanese, German, French, Spanish, Korean, or Chinese. Even when the meaning is understandable, subtle non-native patterns undermine executive credibility:
- **L1 Interference / Calques** ("Chinglish", "Japanglish", "Denglisch", "Frenglish"): literal transfers like *"Please kindly do the needful"*, *"According to your requirement"*, *"I am looking forward to receive your feedback"*, *"Sorry to trouble you"*, or *"ご苦労様です"* used upward to a client/manager.
- **Grammar, Article, Preposition & Tense Slips**: missing articles, wrong prepositions, subject-verb mismatches, or inconsistent conditional politeness.
- **Honorific & Register Consistency**: mixing Japanese 尊敬語/謙譲語/丁寧語 levels, drifting between German `Sie` and `du`, or mixing French `vous` and `tu`.
- **False Friends & Collocation Friction**: `demand` instead of `request`, `actual` instead of `current`, `eventually` instead of `possibly`, `sensible` instead of `sensitive`.

Existing Compose studios rewrite full emails by style (`ComposePolishAiStudio`), tighten length (`ComposeClarityAi`), adjust diplomacy (`ComposeDiplomaticLadder`), translate from native notes (`ComposeBulletsArchitect`), or audit over-promises (`ComposeCommitmentGate`), but none act as a **surgical, span-level Native-Fluency Proofreader** that pinpoints exact non-native spans, explains *why* a native speaker notices each issue in the writer's native language, preserves all numbers/dates/URLs, and lets the user check/uncheck individual fixes before applying them back into the draft.

## Goals
1. **Zero-Latency Local Pre-Detector**: Scan `store.composeState.body` (excluding quoted replies and signatures) for high-confidence L1 calques, duplicated words, spacing/punctuation slips, and register mismatches (`Sie`/`du`, `vous`/`tu`, upward `ご苦労様`) to show a compact live badge count on the Compose toolbar button.
2. **Live Responses API Surgical Proofread**: Call `store.client.aiCompleteText(system:prompt:scenario:"polish", outputLanguage:..., responseFormat:"json")` with the writer's selected L1 background (`auto`, `zh`, `ja`, `en`, `de`, `fr`, `ko`), target language, and target honorific/business register (`intlBusiness`, `usExecutive`, `ukFormal`, `japaneseKeigo`, `germanSie`, `frenchVous`, `chineseBusiness`).
3. **4-Axis Native Fluency Scorecard & Span-Level Diagnostics**:
   - Four `0...100` scores: **Grammar Accuracy**, **Native Idiomaticity**, **Honorific & Register Consistency**, and **Natural Flow** (plus overall score).
   - Categorized span findings (`grammar`, `l1Calque`, `honorificRegister`, `falseFriend`, `punctuationFlow`) with severity (`critical`, `moderate`, `polish`).
   - Each card displays: exact **Original Span** (red strikethrough tint) → **Native Replacement** (green highlight tint), **Why Native Speakers Notice This** (bilingual explanation in UI language), **Rule / Takeaway Tag**, fact-preservation verification badge, and a checkbox for selective application.
4. **Safe Selective Apply + Undo Snapshot**:
   - **Apply Selected Fixes (N)**: Applies only the checked span replacements cleanly to the user's own draft text (preserving quoted thread & signature intact) with a built-in fact-token guard (warns if a replacement would alter numbers, currencies, dates, or URLs).
   - **Apply Full Native Rewrite**: Applies the AI's cohesive full-body fluent revision while keeping quoted thread/signature intact.
   - **Restore Original Draft**: Stores the pre-apply snapshot in session state so the user can revert in one click inside the sheet.
5. **Privacy Guard & `--demo` Support**:
   - Respects `store.composeTranslateLocalOnly && store.settings.ai.enabled && !store.settings.ai.isLocalEndpoint` with a clear privacy banner (no silent cloud leak).
   - Rich deterministic `--demo` proofreading report (highlighting realistic Chinglish/grammar/register/false-friend fixes with bilingual explanations) when `--demo` is active.

## Architecture & Module Boundaries
- **`PlumeComposeKit`** (`public`, zero SwiftUI imports, Swift 6 `Sendable`):
  - `ComposeNativeProofreaderModels.swift`: Enums (`ProofreadIssueCategory`, `ProofreadSeverity`, `WriterNativeBackground`, `TargetRegisterProfile`), structs (`FluencyAxisScores`, `ProofreadSpanFinding`, `ProofreadFactGuardResult`, `ComposeNativeProofreadReport`).
  - `ComposeNativeProofreaderL10n.swift`: Complete symmetric EN & `zh-Hans` localization tables (`string(_:localeCode:)` and `formatArgs(_:localeCode:arguments:)`).
  - `ComposeNativeProofreaderEngine.swift`:
    - `stripQuotedAndSignature(_ body: String) -> (editable: String, suffix: String)` (cleanly separates user's draft body from quoted chain/signature so edits never corrupt quoted mail).
    - `localScan(subject:body:nativeL1:register:localeCode:) -> ComposeNativeProofreadReport` (detects classic L1 calques such as `"please kindly"`, `"do the needful"`, `"looking forward to receive"`, `"according to your requirement"`, `"revert back"`, `"sorry to trouble you"`, duplicate consecutive words, German `Sie`/`du` mixing, French `vous`/`tu` mixing, Japanese `ご苦労様` register slip).
    - `buildProofreadPrompts(subject:editableBody:nativeL1:targetLanguage:register:uiLocaleCode:) -> (system: String, prompt: String)`.
    - `parseAiResponse(_ rawText: String, editableBody: String, nativeL1: WriterNativeBackground, register: TargetRegisterProfile, localeCode: String) -> ComposeNativeProofreadReport?`.
    - `verifyFactPreservation(original: String, candidate: String) -> ProofreadFactGuardResult` (extracts numeric/currency/date/URL/email tokens and reports any missing or mutated critical tokens).
    - `applySelectedFixes(to fullBody: String, findings: [ProofreadSpanFinding], selectedIds: Set<String>) -> String` (applies non-overlapping span replacements to editable portion and reattaches signature/quoted suffix).
    - `demoReport(for editableBody: String, nativeL1: WriterNativeBackground, register: TargetRegisterProfile, localeCode: String) -> ComposeNativeProofreadReport`.
- **`PlumeComposeUI`** (`package`, SwiftUI + Plume Atelier tokens):
  - `ComposeNativeProofreaderButtonView.swift`: Compact Compose footer pill button (mirroring `ComposeCommitmentGateButtonView`) showing live local pre-scan issue count badge; presents `ComposeNativeProofreaderStudioSheetView`.
  - `ComposeNativeProofreaderCardsView.swift`: 4-axis Fluency Scorecard bar, category filter pills, surgical Before→After finding cards with bilingual linguistic explanation & checkbox, and live diff preview card showing the resulting draft + fact-guard status.
  - `ComposeNativeProofreaderStudioSheetView.swift`: `840×640` modal sheet with L1 background picker, target register picker, live Responses API proofread trigger (`store.client.aiCompleteText`), privacy local-only gate, Select All / Critical Only / Clear toggles, live preview pane, `Restore Original` button, `Apply Selected Fixes (N)` primary action, and `Apply Full Native Rewrite` secondary action.
- **`PlumeApp`**:
  - `ComposeWindowView+Toolbar.swift`: Add `ComposeNativeProofreaderButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `secondaryActionButtons(tier:)`.

## UX & Design Guardrails
- Follow Plume Atelier visual hierarchy and SwiftUI typography/spacing tokens.
- Keep every new file strictly ≤ 800 lines (target 240–580 lines); `ComposeWindowView+Toolbar.swift` grows by ≤ 5 lines (stays ~557 lines).
- Zero third-party dependencies; 100% EN/ZH localization symmetry; `Esc` cancels active AI task and closes sheet.
