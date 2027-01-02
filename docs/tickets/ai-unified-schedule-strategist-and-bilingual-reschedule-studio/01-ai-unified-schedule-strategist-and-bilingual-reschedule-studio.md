# Ticket: AI Unified Schedule Strategist & Bilingual Reschedule Studio

- **ID**: `ai-unified-schedule-strategist-and-bilingual-reschedule-studio-01`
- **Spec**: `docs/specs/ai-unified-schedule-strategist-and-bilingual-reschedule-studio.md`
- **Target Modules**: `PlumeProductivityKit`, `PlumeProductivityUI`

## Fast-Dev Zero-Compile Delivery Contract (MUST FOLLOW)
- **DO NOT** write unit tests or test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Focus on producing clean, warning-free, Swift 6 compilable production code with strict `Sendable` / `@MainActor` discipline, exact EN/ZH-Hans L10n key symmetry, and rich `--demo` offline fixtures.
- Self-check line counts with `wc -l` across every modified/created file to guarantee **every file is <= 800 lines** (aim <= 750 lines).

## Owned Paths (Strict — Do Not Modify Any Other Files)
1. `apple/Sources/PlumeProductivityKit/UnifiedScheduleAiModels.swift` (NEW)
2. `apple/Sources/PlumeProductivityKit/UnifiedScheduleAiEngine.swift` (NEW)
3. `apple/Sources/PlumeProductivityKit/UnifiedScheduleAiL10n.swift` (NEW)
4. `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleCalendarSheetView.swift` (MODIFY)
5. `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleToolbarView.swift` (MODIFY)
6. `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleEventCardView.swift` (MODIFY)
7. `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleCalendarSheetView+AiStrategist.swift` (NEW)
8. `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleAiStrategistDrawerView.swift` (NEW)
9. `apple/Sources/PlumeProductivityUI/Views/UnifiedScheduleAiRescheduleSheetView.swift` (NEW)

## Implementation Checklist

### 1. `PlumeProductivityKit` Pure Domain Layer
- **`UnifiedScheduleAiModels.swift`**:
  - Define `public` `Sendable`, `Codable`, `Equatable` types:
    - `UnifiedScheduleOverloadTier` (`balanced`, `tight`, `overloaded`, `critical`)
    - `UnifiedScheduleActionKind` (`keep`, `reschedule`, `switchAsync`, `batchFollowUp`, `delegate`)
    - `UnifiedScheduleAiConflictAdvice` (`id`, `eventId`, `eventTitle`, `action`, `rationale`, `suggestedWindow`)
    - `UnifiedScheduleAiFocusBlock` (`id`, `timeRange`, `purpose`, `protectedMinutes`)
    - `UnifiedScheduleAiPlan` (`overloadTier`, `headline`, `summary`, `topPriorities`, `conflictAdvices`, `focusBlocks`, `deadlineAlerts`, `targetLanguage`, `generatedAtTs`, `isDemoFallback`)
    - `UnifiedScheduleRescheduleIntent` (`proposeNewSlot`, `switchToAsync`, `gracefulDelayUpdate`, `preMeetingAgendaPing`)
    - `UnifiedScheduleRescheduleTone` (`warm`, `diplomatic`, `executive`, `concise`)
    - `UnifiedScheduleProposedSlot` (`id`, `startDate`, `endDate`, `localLabel`, `counterpartyLabel`, `isSelected`)
    - `UnifiedScheduleTimeFactCheck` (`verifiedTokens`, `missingTokens`, `isAllPreserved`)
    - `UnifiedScheduleRescheduleDraft` (`recipientEmail`, `subject`, `body`, `backTranslation`, `targetLanguage`, `intent`, `tone`, `factCheck`, `isDemoFallback`)
    - `UnifiedScheduleAiCacheEnvelope` (`cachedAtTs`, `plan`)
- **`UnifiedScheduleAiEngine.swift`**:
  - Implement deterministic FNV-1a 64-bit hash & cache key builder `planCacheKey(events:viewMode:targetLanguage:glossaryFingerprint:)` with 12-hour TTL validation.
  - Implement `buildCompactDigest(events:viewMode:periodTitle:now:calendar:)` prioritizing overdue, conflicting, and nearest events (cap <= 28 events, <= 6,000 chars).
  - Implement `proposeAlternativeSlots(for:existingEvents:recipientTimeZoneId:locale:calendar:)` returning 3 realistic non-conflicting future slots (30–60 min) formatted in both local and optional counterparty timezone.
  - Implement `detectPreferredLanguage(for:fallbackLocale:)` inspecting CJK/Japanese/Korean/Latin script cues in event title/subtitle.
  - Implement Responses API prompt builders (`buildStrategistPrompt(...)`, `buildReschedulePrompt(...)`) injecting active `TranslationGlossaryEntry` rules and enforcing strict JSON output schema.
  - Implement fault-tolerant JSON parsers (`parsePlan(from:targetLanguage:nowTs:)`, `parseRescheduleDraft(from:...)`) stripping markdown fences, `<think>` blocks, and recovering valid JSON objects, with safe deterministic heuristic fallback if parsing fails.
  - Implement `verifyTimeFacts(draftText:selectedSlots:recipientTimeZoneId:)` verifying key time tokens (HH:MM / date numbers / timezone tags) appear faithfully in the generated draft.
  - Implement `exportPlanMarkdown(plan:periodTitle:localeCode:)` and rich `--demo` offline fixtures (`demoPlan(...)`, `demoRescheduleDraft(...)`).
- **`UnifiedScheduleAiL10n.swift`**:
  - Provide complete `en` and `zh-Hans` string tables with 100% matching key sets and `string(_:localeCode:)` / `format(_:localeCode:_:)` helpers.

### 2. `PlumeProductivityUI` Views & Wiring
- **`UnifiedScheduleToolbarView.swift`**:
  - Extend `UnifiedScheduleHeaderBar` with optional default-valued parameters (`isAiDrawerOpen: Bool = false`, `isAiLoading: Bool = false`, `onToggleAiStrategist: (() -> Void)? = nil`) and render a crisp Plume Atelier sparkle button when `onToggleAiStrategist != nil`.
- **`UnifiedScheduleEventCardView.swift`**:
  - Add optional default-valued callback `onOpenAiReschedule: ((UnifiedScheduleEvent) -> Void)? = nil`. For `.meeting`, `.followUp`, and `.snoozed` events (or conflicting items), render a compact sparkle action pill opening the reschedule studio without cluttering compact rows.
- **`UnifiedScheduleCalendarSheetView.swift`**:
  - Expose needed `@State` / computed helpers (`allEvents`, `filteredEvents`, `viewMode`, `periodTitle`, `localeCode`, `isDemoActive`, `calendar`, `reduceMotion`, `dismiss`, `palette`) at `internal` access so `+AiStrategist.swift` compiles cleanly under Swift 6.
  - Add compact `@State` properties for AI Strategist drawer (`showAiStrategist`, `aiPlan`, `isRunningAiPlan`, `aiPlanError`, `aiTargetLanguage`, `aiPlanTask`, `rescheduleTargetEvent`).
  - Wire `UnifiedScheduleHeaderBar` toggle, insert `aiStrategistDrawerSlot` cleanly above `contentBody`, pass `onOpenAiReschedule` into `UnifiedScheduleEventCardView`, cancel `aiPlanTask` in `onDisappear`, and attach `.sheet(item: $rescheduleTargetEvent)` presenting `UnifiedScheduleAiRescheduleSheetView`.
- **`UnifiedScheduleCalendarSheetView+AiStrategist.swift`**:
  - Implement `runAiScheduleStrategist(forceRefresh:)`:
    1. Configure `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)`.
    2. If `isDemoActive && !store.settings.ai.enabled`, return `UnifiedScheduleAiEngine.demoPlan(...)`.
    3. If `!store.settings.ai.enabled` (non-demo), set heuristic fallback plan + show AI Settings CTA.
    4. Check SQLite cache via `store.client.translationCacheGet(key:)` unless `forceRefresh`.
    5. Anchor live Responses API call via `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLang.code)` where `anchorId` is first event `messageId` or `store.messages.first?.id`; if mailbox has zero anchor messages, fall back to `store.client.aiTranslateText(text: scaffold, targetLanguage: targetLang.code, ...)`.
    6. Parse response, persist non-demo result to `store.client.translationCacheSet(...)`, and update UI state.
  - Implement `copyAiPlanMarkdown()` using `store.copyWithToast(...)`.
- **`UnifiedScheduleAiStrategistDrawerView.swift`**:
  - Collapsible Atelier card with overload risk pill, target language menu (7 languages), Refresh / Copy MD / Collapse controls, executive summary, prioritized focus blocks, scrollable conflict resolution cards with one-click **"AI Reschedule"** CTA, and disabled-AI Settings CTA.
- **`UnifiedScheduleAiRescheduleSheetView.swift`**:
  - 760x580 Plume Atelier modal with:
    - Event header context (title, original time, conflict badge, recipient).
    - Intent segmented pills, Tone chips, Target Language picker (7 languages), Recipient Timezone picker, and selectable alternative time slot chips.
    - Optional custom instruction input + Generate / Regenerate button.
    - Editable Subject & Body output, **Time & Timezone Fact Guard** status pill (verified vs missing token warning chips), and collapsible **Back-Translation Verification** panel (automatically translated into user's UI language via `store.client.aiTranslateText` when target != UI locale, or rich demo back-translation).
    - Footer actions: Copy Draft, **Open in Compose** (`store.prepareNewCompose()`, set `store.composeTo`, `store.composeSubject`, `store.composeBody` — verify exact `AppStore` compose draft fields before writing — and call `openWindow(id: "compose")`), and Close.

## Verification (Zero-Compile Mode)
- Verify every modified/created file is <= 800 lines via `wc -l`.
- Verify 100% key parity between `en` and `zh-Hans` tables in `UnifiedScheduleAiL10n.swift`.
- Double-check exact `AppStore` compose properties (`composeTo` / `composeSubject` / `composeBody` / `prepareNewCompose()`) and `PlumeAPIClient` method signatures (`aiDraftReply`, `aiTranslateText`, `translationCacheGet`, `translationCacheSet`) by reading existing callers (e.g., `RenewalAiNegotiationSheetView.swift`) before writing code.
- **Do NOT** run `swift build`, `swift test`, `cargo check`, or `scripts/check-file-lines.sh`.
