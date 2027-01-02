# AI Meeting Prep Brief & Cross-Language RSVP Studio

## 1. Problem & Product Goal
Cross-language professionals frequently receive foreign-language calendar invites (`.ics` or meeting emails in English, Japanese, German, French, etc.) inside `CalendarInviteCardView` and track upcoming meetings in `MeetingsAgendaHubView`. Currently, both surfaces only display raw ICS fields (time, platform, attendees) and static Accept / Tentative / Decline actions—leaving users to manually hunt through related threads for context, translate foreign agendas, and craft culturally appropriate foreign-language RSVP or reschedule replies.

This feature introduces an integrated **AI Meeting Prep Brief & Cross-Language RSVP Studio** directly accessible from both `CalendarInviteCardView` (Reader) and `MeetingsAgendaCardView` / `MeetingsAgendaHubView` (Meetings Hub), powered by Plume's real AI pipeline (`ai.draft_reply` via Responses API) with SQLite cache persistence (`translation.cache_get` / `translation.cache_set`), `TranslationGlossaryStore` term preservation, and rich offline `--demo` support.

## 2. User Experience & Core Flows

### 2.1 Entry Points
1. **Reader Invite Card (`CalendarInviteCardView`)**:
   - Add a compact `"AI Prep"` (`sparkles`) pill button inside `actionBar` (implemented via sibling file `CalendarInviteCardView+AiPrep.swift` to keep `CalendarInviteCardView.swift` comfortably ≤ 780 lines).
   - Clicking opens `AiMeetingPrepSheetView` (780×590 native Atelier sheet) seeded with the invite, `MessageDetail`, and live `CalendarConflictAssessment` (if already loaded).
2. **Meetings & Agenda Hub (`MeetingsAgendaHubView` / `MeetingsAgendaCardView`)**:
   - Add an optional `onAiPrep: (() -> Void)? = nil` callback on `MeetingsAgendaCardView` rendering a matching compact `"AI Prep"` pill button in its `actionBar`.
   - Clicking sets `aiPrepItem: MeetingAgendaItem?` in `MeetingsAgendaHubView`, presenting `AiMeetingPrepSheetView` initialized from `MeetingAgendaItem` + hydrated `MessageDetail` (fetched lazily via `store.client.readMessage(id:allowRemote: false)` when not in `cachedDetails`).

### 2.2 Sheet Layout (`AiMeetingPrepSheetView`, 780×590)
- **Header Bar**:
  - Meeting title, live/demo/cached status pill, detected organizer language badge, target brief language picker (`TranslationTargetLanguage`), Refresh button (bypass cache), and Close button (`Esc`).
- **Context & Conflict Strip**:
  - Time range, organizer, attendee count, count of auto-linked related mailbox emails (`relatedThreadMatches`), and conflict status badge (highlighting overlapping EventKit slots if present).
- **Two-Tab Workspace**:
  1. **Prep Brief & Bilingual Agenda Tab**:
     - **Bilingual Title & Agenda Card**: Side-by-side / stacked original foreign title + translated title, and structured bilingual agenda items (`original` + `translated`) honoring `TranslationGlossaryStore.shared` active entries.
     - **Executive Prep Summary**: 2–3 sentence meeting objective & stakes synthesis based on the invite + related recent emails from the organizer/attendees/topic.
     - **Open Questions & Decisions Needed**: Numbered checklist of unresolved items to clarify before or during the call.
     - **Suggested Talking Points & Pre-Read Watchouts**: Actionable bullets + timezone/conflict watchouts; one-click **"Copy Prep Brief (Markdown)"** to clipboard.
  2. **Cross-Language RSVP Composer Tab (`AiMeetingPrepSheetView+Rsvp.swift`)**:
     - **Intent Selector**: `Accept` / `Tentative` / `Decline` / `Propose New Time`.
     - **Tone Selector**: `Polite Formal` / `Direct Executive` / `Warm Collaborative`.
     - **Target Reply Language**: Auto-detected from the organizer's email (`Auto (<Lang>)` or manual override across `TranslationTargetLanguage.allCases`).
     - **Optional Note / Proposed Slot Input**: Single-line text field for user's extra instruction (e.g., "Can we move to Thursday 15:00 JST?" or "Need 10 min for API review").
     - **Generate / Regenerate Draft Button**: Calls real AI (`ai.draft_reply`) or `--demo` fixture to produce:
       - Editable foreign-language RSVP **Subject** + **Body**;
       - **Mother-Tongue Back-Translation Card** (translating the generated RSVP back into the user's UI/native language so they verify tone & commitments before sending);
       - **Deterministic Factual Preservation Strip** checking that key meeting times, dates, and URLs/codes remain intact.
     - **Actions**: **"Open in Compose"** (calls `store.prepareReply(detail:replyAll: false)` when detail is available or populates `store.composeState` directly with organizer `to`, `subject`, `body` + `openWindow(id: "compose")`) and **"Copy RSVP"**.

## 3. Architecture & Data Contracts

### 3.1 `PlumeProductivityKit` (Pure Swift, `Sendable`, Zero UI Imports)
- `AiMeetingPrepModels.swift`:
  - `AiMeetingPrepInput` (unified struct constructible from either `(MessageDetail, CalendarInvite, CalendarConflictAssessment?)` or `(MeetingAgendaItem, MessageDetail?)`).
  - `AiMeetingPrepContextItem` (compact related message excerpt: `messageId`, `sender`, `subject`, `snippet`, `date`).
  - `AiMeetingAgendaPoint` (`id`, `original`, `translated`, `ownerHint`).
  - `AiMeetingPrepReport` (`Codable`, `Sendable`, `Equatable`): `detectedLanguage`, `translatedTitle`, `executiveSummary`, `agendaPoints`, `openQuestions`, `talkingPoints`, `riskAndConflictNotes`, `recommendedRsvp`, `generatedAt`, `fromCache`.
  - `AiMeetingRsvpIntent` (`accept`, `tentative`, `decline`, `proposeNewTime`), `AiMeetingRsvpTone` (`politeFormal`, `directExecutive`, `warmCollaborative`), `AiMeetingRsvpDraft` (`Codable`, `Sendable`: `targetLanguage`, `subject`, `body`, `backTranslation`, `culturalNote`).
  - `AiMeetingFactualCheck` (`token`, `kind`, `preserved`).
- `AiMeetingPrepEngine.swift`:
  - `findRelatedContext(for:in:maxCount:)`: deterministic local relevance matcher finding up to 4 recent messages in `store.messages` sharing organizer/attendee email or normalized meeting title tokens (excluding the invite message itself).
  - `detectInviteLanguage(input:)`: uses `NaturalLanguage.NLLanguageRecognizer` + script heuristics to map to `TranslationTargetLanguage`.
  - `cacheKey(messageId:targetLanguage:glossaryFingerprint:)` -> `"meeting_prep:\(messageId):\(targetLanguage.rawValue):\(glossaryFingerprint)"`.
  - `buildPrepPrompt(input:relatedContext:targetLanguage:glossaryEntries:)` -> strict JSON-schema instruction prompt incorporating `TranslationGlossaryEntry` rules (preserve original / fixed translation) and conflict context.
  - `parsePrepResponse(rawText:input:targetLanguage:localeCode:)` -> resilient JSON extractor (handles fenced blocks, partial keys, plain-text fallback).
  - `buildRsvpPrompt(input:intent:tone:targetLanguage:userNote:nativeLanguage:glossaryEntries:)` -> structured JSON prompt returning `subject`, `body`, `back_translation`, `cultural_note`.
  - `parseRsvpResponse(rawText:input:intent:targetLanguage:localeCode:)` -> resilient parser.
  - `verifyFactualPreservation(source:draft:)` -> checks dates, times (`HH:MM`, timezone codes), amounts, and meeting IDs.
  - `renderMarkdownBrief(report:input:localeCode:)`: clean Markdown export.
  - `demoPrepReport(for:targetLanguage:localeCode:)` & `demoRsvpDraft(for:intent:tone:targetLanguage:localeCode:)`: realistic multilingual EN/ZH/JA executive demo payloads.
- `AiMeetingPrepL10n.swift`:
  - Complete `en` and `zh-Hans` dictionary with 100% key parity (zero missing keys).

### 3.2 `PlumeProductivityUI`
- `AiMeetingPrepSheetView.swift` (≤ 520 lines): Sheet container, header, context/conflict strip, Prep Brief tab, SQLite cache read/write via `store.client.getTranslationCache` / `setTranslationCache`, live AI execution via `store.client.aiDraftReply(messageId:instruction:outputLanguage:)`, privacy/AI-disabled banner (with "Open AI Settings" shortcut), and demo fallback.
- `AiMeetingPrepSheetView+Rsvp.swift` (≤ 380 lines): Cross-Language RSVP tab, intent/tone/language controls, editable draft + back-translation card, factual check badges, and Compose handoff.
- `CalendarInviteCardView+AiPrep.swift` (≤ 90 lines): Helper button + sheet modifier for `CalendarInviteCardView`.
- Minimal hooks in `CalendarInviteCardView.swift`, `MeetingsAgendaHubView.swift`, `MeetingsAgendaCardView.swift`.

## 4. Privacy & Safety Invariants
- Never make live cloud AI calls when `store.settings.ai.enabled == false` (show offline `--demo` fixture in demo mode, or a clear AI-disabled banner + heuristic baseline prep summary otherwise).
- Honor `TranslationGlossaryStore.shared.entries` (enabled terms) and include `TranslationGlossaryStore.shared.glossaryFingerprint` in SQLite cache keys so glossary edits cleanly invalidate stale prep briefs.
- Never silently send RSVP emails; "Open in Compose" always hands off an editable draft to the Compose window for explicit user review.
- Strictly zero third-party packages; all files ≤ 800 lines; full Swift 6 `Sendable` safety.
