# Ticket: AI Bilingual Calendar Invite Architect & Cross-Timezone Agenda Localizer Studio

- **ID**: `ai-bilingual-calendar-invite-architect-studio-01`
- **Spec**: `docs/specs/ai-bilingual-calendar-invite-architect-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Fast-Dev Zero-Compile Contract (MANDATORY)
- **DO NOT** write unit test files (`*Tests.swift`).
- **DO NOT** run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.
- Focus on clean, warning-free, Swift 6–strict production code.
- Keep EVERY created or modified file strictly **<= 750 lines** (hard redline is 800). Verify with `wc -l` on your owned files before committing.
- Never write any real API key or private endpoint URL anywhere in code, comments, or fixtures.

## Owned Paths (Strictly Bounded)
Create / modify ONLY these 7 files:
1. `apple/Sources/PlumeComposeKit/CalendarInviteAiModels.swift` (new)
2. `apple/Sources/PlumeComposeKit/CalendarInviteAiL10n.swift` (new)
3. `apple/Sources/PlumeComposeKit/CalendarInviteAiEngine.swift` (new)
4. `apple/Sources/PlumeComposeUI/Views/ComposeCalendarInviteSheetView.swift` (edit)
5. `apple/Sources/PlumeComposeUI/Views/ComposeCalendarInviteSheetView+AiArchitect.swift` (new)
6. `apple/Sources/PlumeComposeUI/Views/CalendarInviteAiArchitectDrawerView.swift` (new)
7. `apple/Sources/PlumeComposeUI/Views/CalendarInviteAiBilingualPreviewSheetView.swift` (new)

## Implementation Checklist

### Step 1: Pure-Swift Domain Models, L10n & Engine (`PlumeComposeKit`)
- [ ] **`CalendarInviteAiModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
  - Define `CalendarInviteAiLanguageLayout` (`bilingualDual`, `singleTarget`), `CalendarInviteAiTone` (`executive`, `collaborative`, `clientFormal`, `concise`), `CalendarInviteTimezoneHealth` (`businessHours`, `stretchHours`, `offHours`), `CalendarInviteTimezoneImpactRow`, `CalendarInviteAiAgendaItem`, `CalendarInviteTokenGuardItem`, `CalendarInviteTokenGuardResult`, `CalendarInviteAiPlan`, and `CalendarInviteAiStarterPrompt` (4 curated cross-border meeting presets).
- [ ] **`CalendarInviteAiL10n.swift`**:
  - Provide `public enum CalendarInviteAiL10n: Sendable` with `string(_ key: String, localeCode: String)` and `format(_ key: String, localeCode: String, _ args: CVarArg...)`.
  - Guarantee 100% 1:1 key parity between `en` and `zhHans` dictionaries for all drawer labels, language/layout/tone controls, timezone comfort badges, starter prompt titles/texts, token guard statuses, verification sheet labels, and AI-disabled CTA.
- [ ] **`CalendarInviteAiEngine.swift`**:
  - Import `Foundation`, `PlumeModels`.
  - Implement deterministic timezone radar `evaluateTimezoneImpact(draft: CalendarInviteDraft, localeCode: String) -> [CalendarInviteTimezoneImpactRow]`:
    - Always includes `draft.timeZoneId` and `TimeZone.current.identifier`, plus smart hub zones inferred from attendee domains (`.jp` -> `Asia/Tokyo`, `.cn`/`.hk` -> `Asia/Shanghai`, `.kr` -> `Asia/Seoul`, `.de`/`.eu`/`.fr` -> `Europe/Berlin`, `.uk` -> `Europe/London`, default global triad `America/Los_Angeles` / `Europe/London` / `Asia/Tokyo` capped at 4–5 deduplicated rows).
    - Computes exact local time range (`HH:mm–HH:mm`), day rollover tag (`+1d` / `-1d`), and `CalendarInviteTimezoneHealth` (`09:00–18:00` `.businessHours`, `07:30–08:59` or `18:01–21:00` `.stretchHours`, else `.offHours`).
    - Provide `suggestBetterShiftHours(for draft: CalendarInviteDraft) -> Int?` that checks shifts `-4...4` hours to minimize off-hours attendees when any row is `.offHours`.
  - Implement FNV-1a cache key helper (`cal_invite_ai:...`) + JSON encode/decode.
  - Implement prompt builders `buildArchitectPrompt(promptText:, composeSubject:, composeBody:, currentDraft:, targetLanguage:, secondaryLanguage:, layout:, tone:, glossaryEntries:)` and `buildLocalizeCurrentDraftPrompt(...)` requesting strict JSON output with primary/secondary title, timed agenda items, pre-read checklist, suggested duration/timezone/recurrence, attendees, and native back-translation summary.
  - Implement resilient JSON parser `parseAiPlan(raw:, fallbackDraft:, targetLanguage:, secondaryLanguage:, layout:, localeCode:)` that strips code fences, validates `TimeZone(identifier:)`, snaps duration minutes to nearest `CalendarInviteDuration` (`15/30/45/60/90`), and falls back gracefully to `buildHeuristicPlan(...)`.
  - Implement `formatBilingualTitle(...)`, `formatBilingualNotes(...)`, `applyPlan(_ plan:, to draft:) -> CalendarInviteDraft`, and `verifyScheduleTokens(draft:, plan:) -> CalendarInviteTokenGuardResult` (verifying meeting URL, duration minutes, numbers, and preserved glossary terms).
  - Implement rich `--demo` fixtures (`demoArchitectPlan(...)`) adapting cleanly to EN, ZH-Hans, JA, KO, FR, DE, ES selections.

### Step 2: Sheet Integration & Atelier Views (`PlumeComposeUI`)
- [ ] **`ComposeCalendarInviteSheetView.swift`** (keep total <= 680 lines!):
  - Change ONLY the minimal needed existing properties (`draft`, `localeCode`, `isDemoActive`, `actionFeedback`, `actionError`, `palette`, `reduceMotion`, `showTemporaryFeedback`) from `private` to `internal` so `+AiArchitect.swift` compiles cleanly without visibility errors.
  - Add `internal` `@State` properties for AI Architect (`showAiArchitectDrawer`, `aiPromptText`, `aiTargetLanguage`, `aiSecondaryLanguage`, `aiLayout`, `aiTone`, `aiPlan`, `isRunningAiArchitect`, `aiErrorMessage`, `undoDraftSnapshot`, `showBilingualVerifySheet`, `aiArchitectTask`).
  - In `headerBar`, add an **"AI Architect"** toggle button (sparkles icon, `palette.accentAi` highlight when active) and, when `undoDraftSnapshot != nil`, a compact **"Undo AI"** button.
  - Place `aiArchitectDrawerPane` as a trailing split pane (`width: 332`) inside the main `HStack(spacing: 0)` when `showAiArchitectDrawer` is true, expanding sheet frame smoothly (`width: showAiArchitectDrawer ? 1152 : 820, height: 600`).
  - Attach `.sheet(isPresented: $showBilingualVerifySheet)` presenting `CalendarInviteAiBilingualPreviewSheetView`.
  - Cancel `aiArchitectTask` inside `.onDisappear`.
- [ ] **`ComposeCalendarInviteSheetView+AiArchitect.swift`**:
  - Implement `aiArchitectHeaderControls`, `aiArchitectDrawerPane`, `runAiArchitect(useComposeContext:)`, `localizeCurrentDraftBilingually()`, `applyAiPlanToDraft(_ plan:)`, `applySuggestedTimeShift(hours:)`, and `undoAiPlanApply()`.
  - Configure `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)`.
  - Outside `--demo`, check/write SQLite cache (`store.client.getTranslationCache`/`setTranslationCache`).
  - In Live AI mode (`store.settings.ai.enabled && !isDemoActive`):
    - If an anchor message ID exists (`store.selectedMessageId ?? store.messages.first?.id`), call `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: aiTargetLanguage.aiLanguageCode)`.
    - If the mailbox has zero messages (`anchorId == nil`), gracefully fall back to calling `store.client.aiTranslateText(subject: ..., body: ..., targetLanguage: aiTargetLanguage.aiLanguageCode)` on the deterministic structured scaffold so Live AI still works without blocking!
  - In `--demo` mode, return `CalendarInviteAiEngine.demoArchitectPlan(...)` without touching production cache.
- [ ] **`CalendarInviteAiArchitectDrawerView.swift`**:
  - Build the 332pt trailing Atelier drawer with:
    - Header + Language Layout toggle (`Bilingual` / `Single`) + Target/Secondary Language pickers + Tone menu.
    - Prompt input (`TextEditor` / multiline `TextField`) + 4 starter prompt chips + primary **"Generate Invite"** button + secondary **"From Email"** & **"Localize Draft"** buttons.
    - Live **Cross-Timezone Impact Radar** card computed via `CalendarInviteAiEngine.evaluateTimezoneImpact(draft: draft, localeCode: localeCode)` with green/amber/red health indicators and a one-click **"Shift +Xh / -Xh for Better Overlap"** button whenever off-hours conflicts exist!
    - Generated `CalendarInviteAiPlan` preview card showing bilingual title, timed agenda rows, Token Guard badge, **"Verify Back-Translation"** button, and **"Apply to Invite"** primary CTA.
    - AI-disabled banner with `@Environment(\.openSettings)` button.
- [ ] **`CalendarInviteAiBilingualPreviewSheetView.swift`**:
  - Build the 720×540 verification sheet showing:
    - Editable Final Title & Final Bilingual Agenda/Notes alongside the **Native Back-Translation Verification** panel.
    - **Schedule Token & Glossary Guard** status chips (preserved vs flagged items).
    - **Copy Bilingual Agenda** button and **"Apply to .ics Invite"** primary button that writes back to the parent `CalendarInviteDraft` and dismisses.

## Static Pre-Commit Checks (No Build/Test Commands)
1. Check `wc -l` on all 7 owned files — every single file must be **<= 750 lines**.
2. Verify every `CalendarInviteAiL10n.string(...)` / `.format(...)` key exists in BOTH `en` and `zhHans` tables.
3. Verify Swift 6 `Sendable` / access-level consistency (`public` in `PlumeComposeKit`, `internal` across `ComposeCalendarInviteSheetView.swift` and `+AiArchitect.swift`) and explicit imports (`PlumeModels`, `PlumeAppCore`, `PlumeClient`, `PlumeComposeKit`, `SwiftUI`, `AppKit`).
4. Verify zero hardcoded API keys or private endpoints.
