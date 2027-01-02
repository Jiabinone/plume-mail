# AI Recurring Email Strategist & Multilingual Cadence Studio

## 1. Problem & Opportunity
Users managing recurring scheduled emails (`RecurringEmailsStudioSheetView`)—weekly executive status updates, monthly billing/KPI check-ins, biweekly partner newsletters, sprint standup nudges, and quarterly renewal reviews—must manually author copy, figure out ideal sending times across international recipient timezones, and manually duplicate & translate schedules for multilingual offices. Without token-aware translation, placeholders like `{{week}}`, `{{month}}`, or `{{recipient_name}}` are frequently mangled or translated literally by generic translators.

## 2. Goals
1. **AI Recurring Email Strategist Drawer (`RecurringAiStrategistDrawerView`)** integrated inside `RecurringEmailsStudioSheetView`:
   - Supports 5 quick scenario presets (`weeklyExecStatus`, `monthlyBillingReminder`, `biweeklyPartnerUpdate`, `sprintStandupPrompt`, `quarterlyRenewalCheck`) + freeform goal prompt + 7 `TranslationTargetLanguage` choices + 4 tones (`executive`, `warm`, `concise`, `formal`) + `TranslationGlossaryStore` glossary injection.
   - Calls live Responses API via `store.client.aiDraftReply` (anchored to the first mailbox message, with `store.client.aiTranslateText` fallback on empty mailboxes) and caches results in SQLite KV (`rec_ai_strat:<fnv1a64>`, 7-day TTL, skipping demo samples).
   - Produces:
     - Ready-to-use recurring `title`, `subject`, and `textBody` with clean dynamic tokens (`{{week}}`, `{{month}}`, `{{quarter}}`, `{{date}}`, `{{recipient_name}}`).
     - Recommended cadence (`RecurrenceCadence`), optimal `hour` / `minute` / `weekday` / `dayOfMonth` tailored to recipient domain/timezone cues, plus a bilingual scheduling rationale.
     - Cadence fatigue & deliverability warnings (e.g., weekend/late-evening dispatch, overly long recurring digest, missing period marker in subject).
     - One-click **Apply Copy Only** or **Apply Copy + Cadence** to the active `draft` (`RecurringSchedule`) with instant **Undo Snapshot** restoration.
2. **AI Multilingual Variant & Back-Translation Studio (`RecurringAiMultilingualSheetView`)**:
   - Localizes the currently edited recurring schedule (`draft.title`, `draft.subject`, `draft.textBody`) into any of the 7 target languages (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) with cultural register adaptation and glossary enforcement.
   - **Token Shield & Fact Preservation Guard (`verifyTokenAndFactPreservation`)**: shields `{{...}}` placeholders before prompting and deterministically verifies every placeholder token, URL, email address, currency figure, and date marker survived intact in the localized subject and body.
   - **Mother-Tongue Back-Translation Verification**: displays a side-by-side back-translation in the user's UI locale so cross-border teams verify tone and accuracy before automating a recurring send.
   - **Three One-Click Delivery Actions**:
     - `Apply to Current Schedule` (updates active draft with Undo snapshot)
     - `Stack Bilingual Body` (combines localized target text + clean divider + original source text)
     - `Save as Localized Clone` (creates and persists a new `RecurringSchedule` via `store.client.upsertRecurringSchedule(...)` so the user maintains parallel schedules per region/language without overwriting the source schedule).
3. **Offline `--demo` Showcase & Full EN/ZH-Hans Parity**:
   - Deterministic multilingual offline blueprints and localization samples across all 5 scenarios and languages in `--demo` mode.
   - Zero third-party Swift packages; every `.swift` file ≤ 800 lines.

## 3. Architecture & Data Flow
- **`PlumeProductivityKit` (pure logic, zero SwiftUI)**:
  - `RecurringAiStrategistModels.swift`: `RecurringAiScenario`, `RecurringAiTone`, `RecurringAiCadenceAdvice`, `RecurringAiFatigueWarning`, `RecurringAiBlueprint`, `RecurringAiTokenGuardResult`, `RecurringAiLocalizedVariant`, `RecurringAiUndoSnapshot`, `RecurringAiCacheEnvelope`.
  - `RecurringAiStrategistL10n.swift`: 1:1 symmetric `en` / `zh-Hans` dictionary (`rec_ai.*`).
  - `RecurringAiStrategistEngine.swift`:
    - Token Shield (`shieldPlaceholders(_:)` / `restorePlaceholders(_:map:)`) protecting `{{...}}` tokens across LLM calls.
    - Deterministic FNV-1a 64-bit cache keys (`rec_ai_strat:` and `rec_ai_loc:`).
    - Local heuristic cadence & fatigue analyzer (`analyzeCadenceHealth(schedule:localeCode:)`).
    - Strict-JSON prompt builders and tolerant parsers with deterministic fallback.
    - `verifyTokenAndFactPreservation(sourceSubject:sourceBody:localizedSubject:localizedBody:)`.
    - `buildBilingualStackedBody(localizedBody:sourceBody:targetLanguage:localeCode:)` and `buildLocalizedCloneSchedule(from:variant:)`.
    - Rich `--demo` fixtures for all 5 presets and multilingual variants.
- **`PlumeProductivityUI` (native macOS Atelier UI)**:
  - `RecurringEmailsStudioSheetView.swift` (currently 319 lines): add internal `@State` properties for AI drawer/sheet, undo snapshot, sparkles trigger button in `headerBar`, collapsible AI strategist drawer in `editorColumn`, and `.sheet` for `RecurringAiMultilingualSheetView`. Stays ~365 lines.
  - `RecurringEmailsStudioSheetView+AiStrategist.swift`: AI generation & localization orchestration (`runAiBlueprint(forceRefresh:)`, `runAiLocalization(targetLanguage:tone:forceRefresh:)`, `applyAiBlueprint(_:includeCadence:)`, `undoLastAiApply()`, `applyLocalizedVariant(_:bilingualStack:)`, `saveLocalizedCloneSchedule(_:)`).
  - `RecurringAiStrategistDrawerView.swift`: collapsible Atelier card/drawer at top of `editorColumn` (or side panel) showing scenario chips, goal text field, language/tone pickers, fatigue alerts, cadence recommendation pill, preview box, and Apply/Undo/Localize buttons.
  - `RecurringAiMultilingualSheetView.swift`: 760×580 sheet with 7-language target selector, tone selector, side-by-side Localized Draft vs. Mother-Tongue Back-Translation, Token & Fact Guard status bar, and 3 delivery actions (Apply / Stack Bilingual / Save Localized Clone).

## 4. Non-Goals & Constraints
- No changes to Rust `recurring.rs` RPCs or `RecurringSchedule` schema (uses existing `store.client.upsertRecurringSchedule`, `aiDraftReply`, `aiTranslateText`, `getTranslationCache`, `setTranslationCache`).
- Keep every `.swift` file ≤ 800 lines.
