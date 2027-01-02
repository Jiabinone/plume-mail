# Ticket: AI Recurring Email Strategist & Multilingual Cadence Studio

- **ID**: `ai-recurring-email-strategist-and-multilingual-cadence-studio-01`
- **Spec**: `docs/specs/ai-recurring-email-strategist-and-multilingual-cadence-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast Zero-Compile Delivery Rules (Mandatory)
- **DO NOT** write unit tests or test files in this turn.
- **DO NOT** run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.
- Focus on clean, compiling Swift 6 production code with zero third-party dependencies, every `.swift` file strictly **≤ 800 lines**, 100% EN/ZH-Hans `RecurringAiStrategistL10n` key parity, and rich `--demo` offline behavior.
- Never hardcode any API key or secret anywhere.

## Owned Paths (Strict — Do Not Touch Anything Outside)
1. `apple/Sources/PlumeProductivityKit/RecurringAiStrategistModels.swift` (new)
2. `apple/Sources/PlumeProductivityKit/RecurringAiStrategistL10n.swift` (new)
3. `apple/Sources/PlumeProductivityKit/RecurringAiStrategistEngine.swift` (new)
4. `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsStudioSheetView.swift` (edit — currently 319 lines, keep ≤ 400 lines)
5. `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsStudioSheetView+AiStrategist.swift` (new)
6. `apple/Sources/PlumeProductivityUI/Views/RecurringAiStrategistDrawerView.swift` (new)
7. `apple/Sources/PlumeProductivityUI/Views/RecurringAiMultilingualSheetView.swift` (new)

## Implementation Plan

### 1. `PlumeProductivityKit` Domain Layer
- **`RecurringAiStrategistModels.swift`**:
  - Note existing `PlumeModels` field names on `RecurringSchedule`: `title`, `subject`, `textBody` (NOT `bodyText`), `cadence: RecurrenceCadence`, `hour`, `minute`, `tzOffsetMinutes`, `weekday`, `dayOfMonth`, `to`, `cc`, `bcc`, `enabled`.
  - Define `Sendable`, `Codable`, `Equatable`, `Hashable` models:
    - `RecurringAiScenario`: `weeklyExecStatus`, `monthlyBillingReminder`, `biweeklyPartnerUpdate`, `sprintStandupPrompt`, `quarterlyRenewalCheck`
    - `RecurringAiTone`: `executive`, `warm`, `concise`, `formal`
    - `RecurringAiWarningSeverity`: `caution`, `info`
    - `RecurringAiFatigueWarning`: `id`, `severity`, `title`, `detail`
    - `RecurringAiCadenceAdvice`: `cadence: RecurrenceCadence`, `hour: Int`, `minute: Int`, `weekday: Int?`, `dayOfMonth: Int?`, `rationale: String`
    - `RecurringAiBlueprint`: `title`, `subject`, `textBody`, `cadenceAdvice: RecurringAiCadenceAdvice`, `warnings: [RecurringAiFatigueWarning]`, `detectedPlaceholders: [String]`, `targetLanguage`, `tone`, `isFromCache`, `isDemoFallback`, `generatedAtTs`
    - `RecurringAiTokenGuardResult`: `expectedTokens: [String]`, `preservedTokens: [String]`, `missingTokens: [String]`, `expectedFacts: [String]`, `missingFacts: [String]`, `var isFullyPreserved: Bool`
    - `RecurringAiLocalizedVariant`: `targetLanguage`, `tone`, `localizedTitle`, `localizedSubject`, `localizedBody`, `backTranslationSubject`, `backTranslationBody`, `culturalNote`, `guardResult: RecurringAiTokenGuardResult`, `isFromCache`, `isDemoFallback`, `generatedAtTs`
    - `RecurringAiUndoSnapshot`: captures prior `title`, `subject`, `textBody`, `cadence`, `hour`, `minute`, `weekday`, `dayOfMonth` for instant 1-click Undo.
    - `RecurringAiCacheEnvelope<Payload: Codable & Sendable>`: versioned SQLite KV wrapper with 7-day TTL.
- **`RecurringAiStrategistL10n.swift`**:
  - `public enum RecurringAiStrategistL10n: Sendable` with 100% symmetric `en` and `zh-Hans` dictionaries (`rec_ai.*`).
- **`RecurringAiStrategistEngine.swift`**:
  - `shieldPlaceholders(_:)` / `restorePlaceholders(_:map:)`: shields `{{...}}` tokens as `[[REC_TOK_N]]` and restores even if spacing/casing drifted.
  - `analyzeCadenceHealth(schedule:localeCode:)`: deterministic checks (late-night / weekend hour, missing period token in recurring subject, body > 1,800 chars, no recipients).
  - `verifyTokenAndFactPreservation(sourceSubject:sourceBody:localizedSubject:localizedBody:)`: verifies every `{{token}}`, URL, email, and currency/number token survived localization.
  - `cacheKeyBlueprint(...)` and `cacheKeyVariant(...)`: deterministic FNV-1a 64-bit keys (`rec_ai_strat:` / `rec_ai_loc:`).
  - Prompt builders (with `TranslationGlossaryStore` glossary injection) + tolerant JSON parsers with graceful heuristic fallback.
  - `buildBilingualStackedBody(localizedBody:sourceBody:targetLanguage:localeCode:)` and `buildLocalizedCloneSchedule(from:variant:)` (sets `id = ""` so `upsertRecurringSchedule` inserts a new sibling schedule).
  - Rich `--demo` offline fixtures for all 5 presets and all 7 target languages.

### 2. `PlumeProductivityUI` Views & Orchestration
- **`RecurringEmailsStudioSheetView.swift`** (change `private` → internal on needed properties/methods like `draft`, `schedules`, `locale`, `isDemo`, `effectiveDraft`, `selectSchedule`, `errorMessage` so sibling extension can access them cleanly):
  - Add AI state (`showAiDrawer`, `showAiMultilingualSheet`, `aiScenario`, `aiGoalPrompt`, `aiTargetLanguage`, `aiTone`, `aiBlueprint`, `aiIsGenerating`, `aiErrorMessage`, `aiUndoSnapshot`, `aiTask`).
  - Add compact Sparkles toggle button (`AI Strategist`) and `Localize` button in `headerBar`.
  - Mount `aiStrategistDrawerSlot` at top of `editorColumn` ScrollView when `showAiDrawer` is active, and `.sheet(isPresented: $showAiMultilingualSheet) { aiMultilingualSheetContent }`.
  - Cancel `aiTask` in `.onDisappear`.
- **`RecurringEmailsStudioSheetView+AiStrategist.swift`**:
  - Wire SQLite KV cache (`getTranslationCache` / `setTranslationCache`), Responses API (`aiDraftReply` anchored to `store.messages.first?.id` with `aiTranslateText` fallback when empty), demo mode offline instant generation, Undo snapshot management, bilingual stack insertion, and `saveLocalizedCloneSchedule(_:)` via `store.client.upsertRecurringSchedule(...)` (handling demo mode locally by inserting into `schedules` if daemon rejects or when `isDemo` is true).
- **`RecurringAiStrategistDrawerView.swift`**:
  - Collapsible Atelier card with:
    - 5 scenario chips + compact goal input + Target Language (7) & Tone (4) pickers + Generate button.
    - Cadence health & fatigue warning badges.
    - Blueprint preview showing suggested title, subject, placeholder pills, body preview, and cadence recommendation badge.
    - Action bar: `Apply Copy`, `Apply Copy + Cadence`, `Undo` (when snapshot exists), and `Open Multilingual Studio`.
- **`RecurringAiMultilingualSheetView.swift`**:
  - 760×580 Atelier sheet with:
    - 7-language target selector + Tone picker + Regenerate button + glossary indicator.
    - Split side-by-side editable Localized Title/Subject/Body pane vs. Mother-Tongue Back-Translation Verification + Cultural Adaptation Note pane.
    - Token Shield & Fact Guard bar (green check when all `{{tokens}}` & facts preserved; warning pills with 1-click re-insert if any missing).
    - Footer actions: `Apply to Draft`, `Insert Bilingual Body`, and `Save as Localized Clone`.

## Verification Checklist (Static / Zero-Compile Mode)
- Verify every file is strictly ≤ 800 lines (`RecurringEmailsStudioSheetView.swift` ≤ 400 lines).
- Verify `RecurringSchedule.textBody` (not `bodyText`) is used consistently everywhere.
- Verify Swift 6 `Sendable` conformance and explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeProductivityKit`).
- Verify 1:1 `en` / `zh-Hans` key parity in `RecurringAiStrategistL10n.swift` and full `--demo` offline usability.
