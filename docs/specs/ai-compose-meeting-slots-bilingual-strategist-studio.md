# AI Cross-Timezone Meeting Slot Strategist & Bilingual Proposal Studio

## 1. Goal & User Value

Inside Compose, `ComposeMeetingTimesPopoverView` (`calendar.badge.plus` toolbar button) reads the user's open calendar slots and inserts a rigid, mechanically formatted bullet list in the local UI language. For cross-border teams scheduling calls across Tokyo, Shanghai, Berlin, London, and San Francisco, this still leaves three painful manual steps:

1. **Cross-Timezone Fairness Guesswork**: Users have to mentally calculate whether 10:00 AM local is midnight or 6:00 AM for recipients across multiple timezones.
2. **Multilingual Etiquette & Dual-Language Formatting**: Proposing times politely in Japanese (Keigo), German (Sie), French (Vous), Spanish, Korean, Chinese, or English — or drafting a clean **Dual-Language Parallel Block** for mixed-region CC threads — requires rewriting every time.
3. **High-Stakes Timestamp Hallucination Risk**: Asking a generic LLM to write meeting times often flips AM/PM, shifts weekdays, or drifts timezone abbreviations.

This feature upgrades `ComposeMeetingTimesPopoverView` (distinct from `.ics` invite creation in `ComposeCalendarInviteSheetView`) with an **AI Cross-Timezone Meeting Slot Strategist & Bilingual Proposal Studio** backed by a strict **Time/Date/Timezone Fact Guard** and live back-translation verification.

## 2. Architecture & Module Boundaries

- **Pure-Swift Domain Kit (`PlumeComposeKit`, depends only on `PlumeModels` + `Foundation` + `NaturalLanguage`)**:
  - `ComposeMeetingSlotsAiModels.swift`:
    - `MeetingSlotFairnessGrade`: `.goldenOverlap`, `.balanced`, `.stretchForRemote`, `.offHours`
    - `MeetingProposalRegister`: `.executiveConcise`, `.warmCollaborative`, `.formalDiplomatic`
    - `MeetingProposalLayout`: `.targetLanguageOnly`, `.bilingualParallel`, `.markdownTable`
    - `RankedMeetingSlot`: slotId, startDate, endDate, primaryFormatted, secondaryFormatted, fairnessScore (0...100), grade, tradeOffNoteBilingual
    - `MeetingSlotsFactGuardReport`: expectedTokens, matchedCount, missingTokens, isClean (strictly checks every selected slot's numeric day, 24h/12h hour:minute, and timezone abbreviation!)
    - `MeetingSlotsAiProposalResult`: targetLanguage, register, layout, rankedSlots, introLine, formattedProposalBlock, closingLine, fullInsertableText, backTranslationText, etiquetteTipBilingual, factGuard, appliedGlossaryCount, usedLiveAi, generatedAt
    - 6-hour TTL `MeetingSlotsAiCacheEnvelope<T: Codable & Sendable>`
  - `ComposeMeetingSlotsAiL10n.swift`: Complete symmetric EN + ZH-Hans localization tables (`meeting_slots_ai.*` keys).
  - `ComposeMeetingSlotsAiEngine.swift`:
    - **Deterministic Cross-Timezone Fairness Scorer**: Evaluates every `MeetingCandidateSlot` against `primaryTimeZone` and `secondaryTimeZone` (and any inferred recipient timezone from `RecipientTimezoneEngine` / Compose recipients), scoring 0–100 based on standard business hours (09:00–18:00), lunch avoidance, and off-hours penalty, producing `RankedMeetingSlot` cards immediately even before calling AI.
    - **Recipient Language Auto-Detection**: Infers default target language from Compose draft subject/body, reply context, or recipient domain TLD (`.jp` -> JA, `.de` -> DE, `.fr` -> FR, `.kr` -> KO, `.cn` -> ZH, etc.), overridable via target language selector.
    - **Prompt Builder & Resilient Parser**: Builds a structured JSON prompt anchored to the exact canonical slot timestamps (in both primary & secondary timezones), requested target language, cultural register, layout mode, and active Glossary rules (`TranslationGlossaryEntry` -> `TranslationGlossaryParam`).
    - **Strict Time/Date/Timezone Fact Guard**: Verifies that every selected slot's clock times (`HH:mm` / `h:mm`), day numbers, and timezone identifiers appear accurately in the AI-generated proposal block, flagging any drift before insertion.
    - **FNV-1a 64-bit SQLite KV Cache** (`meeting_slots_ai_v1:*`, 6h TTL).
    - **Rich `--demo` Engine**: Generates authentic multilingual proposals (EN, ZH, JA, DE, FR, ES, KO) with accurate timestamps, cultural etiquette notes, and full back-translation for instant `--demo` testing.
- **UI Kit (`PlumeComposeUI`, depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`)**:
  - `ComposeMeetingSlotsAiDrawerView.swift`: Compact Atelier fairness & golden-overlap strip showing top-ranked cross-timezone slot badges (`Golden Overlap 96`, `Balanced 82`), instant `Pick Golden Slots` one-click selector, and `Open AI Proposal Studio` button.
  - `ComposeMeetingSlotsAiSheetView.swift`: Two-pane Atelier Studio Sheet (`780x560`):
    - **Left Pane (Cross-Timezone Slot Fairness & Settings)**:
      - Ranked candidate slots with dual-timezone clocks, Fairness Score pill, and toggle selection (syncs with popover's selected slots).
      - Target Language picker (`EN / ZH / JA / DE / FR / ES / KO`), Cultural Register segmented control (`Executive`, `Warm`, `Formal`), Proposal Layout (`Target Only`, `Bilingual Parallel`, `Markdown Table`), Glossary lock indicator.
    - **Right Pane (Multilingual Proposal & Back-Translation Verifier)**:
      - Editable AI-generated proposal block ready for email insertion.
      - **Side-by-Side / Stacked Back-Translation Card** in the user's UI language so the sender confirms exact nuance & politeness.
      - **Time/Date/Timezone Fact Guard Strip** (green verified badge when all slot times/dates/TZs match; warning badge listing any drifted token with one-click `Regenerate`!).
      - **Cultural Etiquette Micro-Tip** tailored to the target language & register.
      - Footer actions: `Copy Proposal`, `Insert into Draft` (invokes `onInsert(text)` and dismisses both sheet & popover cleanly).
  - `ComposeMeetingTimesPopoverView.swift` + `ComposeMeetingTimesPopoverView+AiStrategist.swift`:
    - **File-Size Hygiene**: `ComposeMeetingTimesPopoverView.swift` is currently 784 lines. Extract `footerActions` and pasteboard/action helpers into `ComposeMeetingTimesPopoverView+AiStrategist.swift` so `ComposeMeetingTimesPopoverView.swift` drops to ~700 lines while gaining:
      - Compact `ComposeMeetingSlotsAiDrawerView` fairness bar above the preview section.
      - Sleek `AI Bilingual Proposal` Atelier button in the footer/header launching `ComposeMeetingSlotsAiSheetView` as a `.sheet` and wiring `onInsert` directly back into Compose!

## 3. Live AI & Caching Contract

- Live mode (`!isDemoActive && store.aiConfig.enabled`) invokes `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` (Responses API `/responses`), caching verified results in SQLite KV via `getTranslationCache`/`setTranslationCache` (6h TTL, FNV-1a hashed with `glossaryFingerprint` and slot timestamps).
- Clean `Task` cancellation on dismiss, slot/language change, or Cancel button.
- `--demo` or unconfigured AI provides instant, high-accuracy multilingual proposals and back-translations with a Demo badge.

## 4. Visual & File-Size Guardrails

- Strict Atelier tokens (`plumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion.adaptive`).
- `ComposeMeetingTimesPopoverView.swift` must end **≤ 740 lines** (shrinking from 784 via clean extension extraction), and every new file must stay **≤ 800 lines**.
