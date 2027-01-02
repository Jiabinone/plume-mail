# AI Bilingual Calendar Invite Architect & Cross-Timezone Agenda Localizer Studio

## 1. Problem & User Value

Scheduling cross-border meetings across Tokyo, Shanghai, Singapore, Berlin, London, New York, and San Francisco is one of the highest-friction tasks in international email work. In `ComposeCalendarInviteSheetView`, users can craft RFC 5545 `.ics` invites manually, but they still have to:
- Manually convert messy natural-language scheduling notes (or the email thread they are replying to) into structured title, duration, timezone, attendees, and numbered agenda items;
- Manually calculate whether their proposed slot lands in the middle of the night for overseas attendees;
- Manually write and double-check bilingual meeting titles and dual-language agendas (`EN + ZH`, `EN + JA`, `EN + KO`, `EN + FR`, `EN + DE`, `EN + ES`) without accidentally corrupting dates, times, durations, or Zoom/Meet/Teams URLs.

This feature embeds an **AI Bilingual Calendar Invite Architect & Cross-Timezone Agenda Localizer Studio** directly inside `ComposeCalendarInviteSheetView`, turning a one-line mother-tongue prompt (or the current compose/reply email context) into a verified, cross-timezone-aware, bilingual `.ics` invite and email summary in seconds.

## 2. Goals & Non-Goals

### Goals
1. **Natural-Language & Context-Aware Invite Architect Drawer (`CalendarInviteAiArchitectDrawerView`)**:
   - Accessible via a compact **"AI Architect"** toggle button in `ComposeCalendarInviteSheetView`'s header bar.
   - Accepts either:
     - Free-form natural-language instructions in any language (e.g., `"下周三下午3点东京时间跟田中和Sarah开45分钟Q3合同复盘会，包含里程碑、付款条款和本地化排期"`), with quick one-click starter prompt chips, OR
     - **"Extract from Email Context"** using `store.composeState.subject` + `store.composeState.body` + `store.selectedDetail` (when replying) + current `draft.attendees`.
   - Calls Responses API (`store.client.aiDraftReply` anchored to `store.selectedMessageId ?? store.messages.first?.id`, with graceful fallback to `store.client.aiTranslateText` when mailbox has zero messages) to synthesize a structured `CalendarInviteAiPlan`:
     - Bilingual or target-language `title` + structured `agendaItems` (with per-item minute allocations summing cleanly to `duration`) + `preReadChecklist` + `suggestedDuration` (`CalendarInviteDuration`) + `suggestedTimeZoneId` (validated against IANA `TimeZone(identifier:)`) + `suggestedRecurrence` + `suggestedLocationOrLinkHint` + extracted attendee emails.
2. **Cross-Timezone Attendee Impact Radar (Deterministic + AI Context)**:
   - Computes exact local meeting times for key attendee / selected reference timezones (auto-inferred from attendee email domain/TLD heuristics + `draft.timeZoneId` + user local timezone + customizable global hubs such as `Asia/Shanghai`, `Asia/Tokyo`, `Europe/Berlin`, `America/Los_Angeles`, `America/New_York`).
   - Classifies each timezone slot into **Business Hours** (`09:00–18:00`, green), **Early/Evening Stretch** (`07:30–08:59` or `18:01–21:00`, amber), or **Off-Hours / Late Night** (`21:01–07:29`, red), displaying a crisp visual timezone strip right inside the Architect drawer and suggesting a fairer slot offset when conflicts exist.
3. **Bilingual Agenda Localizer, Token Guard & Back-Translation Verification (`CalendarInviteAiBilingualPreviewSheetView`)**:
   - Supports **Bilingual Dual-Language Mode** (e.g., `English + 简体中文` or `日本語 + 简体中文`) and **Single Target Language Mode** across all 7 `TranslationTargetLanguage` options, with tone presets (`executive`, `collaborative`, `clientFormal`, `concise`).
   - Runs **Invite Token & Schedule Fact Guard** (`CalendarInviteAiEngine.verifyScheduleTokens`): guarantees that exact meeting times, dates, timezone abbreviations, durations (`45 min`), and meeting URLs (`https://...`) remain 100% preserved between the source draft and the bilingual output.
   - Displays a **Native Back-Translation Verification** panel so organizers writing in Japanese/German/French/English can verify every agenda nuance in their native language before sending.
   - Uses `TranslationGlossaryStore.shared.enabledEntries` to preserve product/project proper nouns verbatim.
4. **One-Click Apply to Live `.ics` Draft + Instant Undo**:
   - Applies the AI-generated title, duration, timezone, recurrence, new valid attendees, and formatted bilingual agenda notes directly into `ComposeCalendarInviteSheetView`'s live `draft`—immediately refreshing both the human summary preview and raw RFC 5545 `.ics` preview—with a one-click **Undo AI Apply** pill restoring the exact pre-apply `CalendarInviteDraft` snapshot.
5. **Rich `--demo` Offline Mode & AI-Disabled Fallback**:
   - Works out-of-the-box in `--demo` (`--lang en` and `--lang zh-Hans`) with realistic multi-timezone Tokyo/Shanghai/San Francisco Q3 review bilingual plans and back-translations, never writing to SQLite production cache.
   - Outside `--demo` with `!store.settings.ai.enabled`, shows deterministic local timezone radar + structured bilingual scaffold preview + inline `@Environment(\.openSettings)` button.

### Non-Goals
- No changes to RFC 5545 `.ics` serializer (`ComposeCalendarInviteEngine.swift`) or existing `CalendarInviteDraft` schema.
- No new Rust daemon RPCs or third-party Swift dependencies.

## 3. Architecture & File Ownership

### `PlumeComposeKit` (Pure Swift, `Sendable`, Zero UI Imports)
1. `apple/Sources/PlumeComposeKit/CalendarInviteAiModels.swift`
   - `CalendarInviteAiLanguageLayout`: `bilingualDual`, `singleTarget`
   - `CalendarInviteAiTone`: `executive`, `collaborative`, `clientFormal`, `concise`
   - `CalendarInviteTimezoneHealth`: `businessHours`, `stretchHours`, `offHours`
   - `CalendarInviteTimezoneImpactRow`: `id`, `timeZoneId`, `regionLabel`, `localTimeRange`, `dayOffsetLabel`, `health`, `attendeeHints: [String]`
   - `CalendarInviteAiAgendaItem`: `id`, `minutes: Int`, `primaryTitle: String`, `secondaryTitle: String?`, `ownerHint: String?`
   - `CalendarInviteAiPlan`: `titlePrimary`, `titleSecondary`, `formattedTitle`, `formattedNotes`, `agendaItems`, `preReadChecklist`, `suggestedDuration`, `suggestedTimeZoneId`, `suggestedRecurrence`, `suggestedAttendees: [CalendarInviteAttendee]`, `targetLanguage`, `secondaryLanguage`, `backTranslationSummary`, `isHeuristicFallback: Bool`
   - `CalendarInviteTokenGuardItem` & `CalendarInviteTokenGuardResult`
   - `CalendarInviteAiStarterPrompt`: `id`, `titleKey`, `promptText(localeCode:)` (4 realistic workplace presets: Cross-Border QBR, Bilingual Client Kickoff, Tokyo/US Engineering Sync, Contract Sign-Off Review).
2. `apple/Sources/PlumeComposeKit/CalendarInviteAiL10n.swift`
   - `public enum CalendarInviteAiL10n: Sendable` with 100% EN/zh-Hans 1:1 key parity under `cal_invite_ai.*`.
3. `apple/Sources/PlumeComposeKit/CalendarInviteAiEngine.swift`
   - Deterministic timezone radar engine `evaluateTimezoneImpact(draft:, referenceZones:, localeCode:)` using `Calendar(identifier: .gregorian)` + `TimeZone` (computing exact local HH:mm ranges, `+1d`/`-1d` day rollover badges, and health classifications, plus `suggestBestOverlapShiftHours` heuristic).
   - Cache key builder (`cal_invite_ai:<fnv1a>:<lang>:<layout>`) + JSON encode/decode.
   - Prompt builders (`buildArchitectPrompt(...)`, `buildBilingualLocalizePrompt(...)`) injecting active `TranslationGlossaryEntry` constraints and current `CalendarInviteDraft` + Compose email context.
   - Resilient JSON extractor/parser (`parseAiPlan(raw:, fallbackDraft:, targetLanguage:, secondaryLanguage:, layout:)`) with safe IANA timezone validation and `CalendarInviteDuration` snapping (`15/30/45/60/90`).
   - `formatBilingualTitle(primary:, secondary:, layout:)` and `formatBilingualNotes(agendaItems:, preReadChecklist:, timezoneRows:, layout:, localeCode:)`.
   - `applyPlan(_ plan:, to draft:) -> CalendarInviteDraft` (merges attendees without duplicates, applies validated fields cleanly).
   - `verifyScheduleTokens(draft:, plan:) -> CalendarInviteTokenGuardResult` checking URLs, durations, numbers, and organizer/timezone tokens.
   - `buildHeuristicPlan(...)` and rich `--demo` fixtures (`demoArchitectPlan(...)`) in EN & ZH-Hans.

### `PlumeComposeUI` (Native SwiftUI Atelier)
4. `apple/Sources/PlumeComposeUI/Views/ComposeCalendarInviteSheetView.swift`
   - Minimal surgical edits (keep total <= 680 lines):
     - Promote ONLY the needed existing properties (`draft`, `localeCode`, `isDemoActive`, `actionFeedback`, `actionError`, `palette`, `reduceMotion`, `showTemporaryFeedback`) from `private` to `internal` for sibling extension access.
     - Add `internal` `@State` properties for AI Architect (`showAiArchitectDrawer`, `aiPromptText`, `aiTargetLanguage`, `aiSecondaryLanguage`, `aiLayout`, `aiTone`, `aiPlan`, `isRunningAiArchitect`, `aiErrorMessage`, `undoDraftSnapshot`, `showBilingualVerifySheet`, `aiArchitectTask`).
     - Add compact **"AI Architect"** toggle button + optional **"Undo AI"** pill in `headerBar`.
     - Render `aiArchitectDrawerContainer` alongside the form/preview columns when `showAiArchitectDrawer` is open (expanding sheet width smoothly from `820` to `1140`), and attach `.sheet(isPresented: $showBilingualVerifySheet)` presenting `CalendarInviteAiBilingualPreviewSheetView`.
     - Cancel `aiArchitectTask` in `.onDisappear`.
5. `apple/Sources/PlumeComposeUI/Views/ComposeCalendarInviteSheetView+AiArchitect.swift`
   - Async orchestration (`runAiArchitectFromPrompt()`, `runAiArchitectFromComposeContext()`, `localizeCurrentDraftBilingually()`, `applyAiPlanToDraft(_ plan:)`, `undoAiPlanApply()`).
   - Anchor resolution: `store.selectedMessageId ?? store.messages.first?.id` for `store.client.aiDraftReply(...)`, falling back cleanly to `store.client.aiTranslateText(...)` + heuristic scaffold if mailbox has no messages.
   - Uses `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)` and SQLite cache (`getTranslationCache`/`setTranslationCache`) only outside `--demo`.
6. `apple/Sources/PlumeComposeUI/Views/CalendarInviteAiArchitectDrawerView.swift`
   - Sleek 320pt Atelier drawer featuring:
     - Language layout segmented picker (`Bilingual` / `Single Target`), Target + Secondary language pickers, Tone menu.
     - Natural-language prompt box + 4 one-click starter prompt chips + **"From Email Context"** and **"Localize Current Draft"** buttons.
     - Live **Cross-Timezone Impact Radar** card showing each attendee/hub timezone's local meeting time, day offset badge, and green/amber/red comfort dot (updates live as `draft.startDate` / `draft.duration` / `draft.timeZoneId` changes!).
     - Generated AI Plan preview card (bilingual title, timed agenda items, pre-read items, token-guard status pill) with **"Inspect & Verify"** and **"Apply to Invite"** primary action.
     - AI-disabled banner with `@Environment(\.openSettings)` CTA.
7. `apple/Sources/PlumeComposeUI/Views/CalendarInviteAiBilingualPreviewSheetView.swift`
   - Focused 720×540 verification modal showing:
     - Side-by-side **Final Invite Title & Bilingual Agenda** (editable) and **Native Back-Translation Verification** card.
     - **Schedule Token Guard** strip (verified URLs, duration, dates, glossary terms).
     - **Cross-Timezone Summary** copyable block and **"Apply to .ics Invite"** / **"Copy Bilingual Agenda"** actions.

## 4. Verification Plan (Deferred to Consolidated Verification Round)
- Fast-dev zero-compile mode: compilation, file-size checks, unit tests, and Zero-Hijack Peekaboo UI checks (`--view unified_inbox --lang en`, `--lang zh-Hans`, `--appearance dark` opening Compose -> Calendar Invite Studio) are deferred to the consolidated 3-round verification pass.
