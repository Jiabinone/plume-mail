# Meetings Agenda Hub AI Cross-Meeting Bilingual Briefing & Prep Strategist Studio

## Problem Statement
Plume Mail already provides single-invite prep (`AiMeetingPrepSheetView`) and a visual calendar-grid reschedule studio (`UnifiedScheduleCalendarSheetView+AiStrategist`), but the sidebar **Meetings Agenda Hub** (`MeetingsAgendaHubView`) still lists email-derived meetings one-by-one without portfolio-level AI synthesis. Users starting their morning or planning a cross-border week need:
1. A **Cross-Meeting Bilingual Executive Briefing** across all visible meetings (Today / Needs RSVP / Conflicts / Upcoming) highlighting top high-stakes sessions, shared themes/attendees across threads, and preparation gaps (missing video links, pending RSVPs, overlapping conflicts).
2. A **Smart Prep & Conflict Triage Matrix** ranking each meeting (`must_attend`, `prep_needed`, `reschedule_candidate`, `delegate_or_async`) with bilingual rationale and instant jump to per-meeting AI Prep or source email.
3. A **One-Click Bilingual Pre-Read Reminder & EA/Team Handover Pack** generator producing either a cross-language pre-read confirmation email (opening straight in Compose) or a bilingual Markdown executive agenda digest with native back-translation verification.

## Goals
- Build a pure-Swift cross-meeting analysis and prompt/parser engine in `PlumeProductivityKit` (`MeetingsAgendaAiModels.swift`, `MeetingsAgendaAiEngine.swift`, `MeetingsAgendaAiL10n.swift`) that works deterministically in `--demo`/offline mode and upgrades seamlessly via live `store.client.aiCompleteText(...)`.
- Add a collapsible **AI Bilingual Agenda Briefing** drawer (`MeetingsAgendaAiDrawerView.swift`) and full **AI Agenda Strategist Studio** sheet (`MeetingsAgendaAiStudioSheetView.swift`) inside `MeetingsAgendaHubView` (via `MeetingsAgendaHubView+AiBriefing.swift`).
- Use `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:"json", glossary:)` for structured cross-meeting executive briefing, triage scoring, and pre-read/handover drafting; use `store.client.aiTranslateText(...)` exclusively for genuine secondary-language summary translation and native back-translation verification.
- Provide complete EN / ZH-Hans localization parity, responsive layout inside the `780 × 590` Agenda Hub sheet, and zero file-size bloat (every file ≤ 800 lines).

## Design
### 1. Domain Kit (`PlumeProductivityKit`)
- **`MeetingsAgendaAiModels.swift`**:
  - `MeetingsAgendaAiFocusScope`: `.visibleSlate`, `.todayOnly`, `.conflictsAndRsvp`.
  - `MeetingsAgendaTriageTier`: `.mustAttend`, `.prepNeeded`, `.rescheduleCandidate`, `.delegateOrAsync`.
  - `MeetingsAgendaAiDraftIntent`: `.preReadReminder`, `.conflictRescheduleNote`, `.executiveHandoverPack`.
  - `MeetingsAgendaAiMeetingRank`: `id`, `meetingId`, `title`, `organizer`, `tier: MeetingsAgendaTriageTier`, `readinessGap`, `recommendedAction`, `secondaryAction`.
  - `MeetingsAgendaAiBriefing`: `headline`, `secondaryHeadline`, `executiveSummary`, `secondarySummary`, `prepChecklist: [String]`, `crossMeetingThemes: [String]`, `rankedMeetings: [MeetingsAgendaAiMeetingRank]`, `conflictAdvice`, `source` (`.ai` / `.localFallback`), `targetLanguage: TranslationTargetLanguage`, `generatedAt: Date`.
  - `MeetingsAgendaAiDraft`: `intent`, `targetLanguage`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `source`.
- **`MeetingsAgendaAiEngine.swift`**:
  - `buildDeterministicBriefing(items:summary:scope:targetLanguage:localeCode:)`: analyzes conflict counts, pending RSVPs, missing video join URLs, VIP/external organizers, and today's density to produce ranked meetings, prep checklist, cross-meeting themes, and conflict resolution guidance.
  - `buildBriefingPrompt(items:summary:scope:targetLanguage:localeCode:)` & `parseBriefingResponse(rawText:fallback:)`: builds strict JSON prompt for `ai.complete_text` (`scenario: "analysis"`, `responseFormat: "json"`) and parses defensively with fallback.
  - `buildDeterministicDraft(items:briefing:intent:targetLanguage:localeCode:)`, `buildDraftPrompt(...)`, `parseDraftResponse(rawText:fallback:)`: drafts localized pre-read reminders, conflict reschedule notes, or bilingual Markdown EA/team handover packs (`scenario: "compose"`, `responseFormat: "json"`).
  - `buildBilingualMarkdownHandover(briefing:items:localeCode:)`: renders clean copyable Markdown executive agenda with original + target-language sections.
- **`MeetingsAgendaAiL10n.swift`**: full EN & ZH-Hans string dictionary (`meetings_agenda_ai.*`).

### 2. Productivity UI (`PlumeProductivityUI`)
- **`MeetingsAgendaHubView.swift`** (465 lines — add compact AI Briefing trigger pill in `headerBar`, mount `MeetingsAgendaAiDrawerView` cleanly above/within the agenda scroll content, and attach `.sheet(isPresented: $showAiBriefingStudio)`). Keep `MeetingsAgendaHubView.swift` ≤ 520 lines.
- **`MeetingsAgendaHubView+AiBriefing.swift`**: async AI handlers (`runAiAgendaBriefing`, `runAiAgendaDraft`, `runSecondaryTranslation`, `openAgendaDraftInCompose`, `copyBilingualHandoverPack`), honoring `TranslationGlossaryStore.shared` enabled terms and `store.openCompose(...)` + `openWindow(id: "compose")`.
- **`MeetingsAgendaAiDrawerView.swift`**: collapsible Atelier card right inside the Agenda Hub showing bilingual headline, conflict/prep-gap badges, top 2–3 prioritized actions, language switcher (`EN/ZH/JA/KO/FR/DE/ES`), Refresh AI button, and "Open Briefing Studio" CTA.
- **`MeetingsAgendaAiStudioSheetView.swift`**: dedicated `740 × 580` Atelier sheet with 3 focused sections/tabs:
  1. **Bilingual Executive Digest**: primary + collapsible secondary language summary, cross-meeting themes, and interactive prep checklist;
  2. **Meeting Triage & Conflict Matrix**: ranked meeting rows with tier badge, readiness gap, recommended action, and quick buttons to open per-meeting `AiMeetingPrepSheetView` or jump to the source email;
  3. **Bilingual Pre-Read & Handover Studio**: intent picker (`Pre-Read Reminder` / `Conflict Reschedule Note` / `Executive Handover Pack`), target language picker, editable subject & body, live **Native Back-Translation Verification** card (via `ai.translate_text`), Copy Markdown Handover, and Open in Compose.

## Non-Goals
- Do not modify `ContactsDirectorySheetView*`, `EmailActionTasksCardView*`, `ScheduledOutboxAiCardView*`, `SignatureHarvester*`, `UnifiedScheduleCalendarSheetView*`, or `AiMeetingPrepSheetView*`.
- Do not send structured JSON prompts via `ai.translate_text`.
- Do not write unit tests or run build/test commands in this fast-dev round.