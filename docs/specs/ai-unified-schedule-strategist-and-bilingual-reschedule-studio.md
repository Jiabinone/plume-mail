# AI Unified Schedule Strategist & Bilingual Reschedule Studio

## 1. Problem & Opportunity
Plume Mail's `UnifiedScheduleCalendarSheetView` unifies five time-bound email workstreams—Meetings (ICS), Follow-Ups, Snoozed threads, Scheduled Outbox sends, and Recurring schedules—across Week, Month, and Agenda views. Today, however, it is a purely passive viewer:
- Users facing overlapping meetings, overdue follow-ups, and stacked snoozed emails must manually figure out what to protect, move, or switch to async.
- Negotiating a reschedule, graceful delay update, or pre-meeting agenda ping with international counterparties requires manually checking timezone offsets, switching languages, and verifying dates/times weren't misstated.

This feature elevates the Unified Schedule Calendar into an **AI Bilingual Schedule Strategist & Cross-Language Reschedule Studio** powered by Plume's Responses API (`/responses`), `TranslationGlossaryStore`, and SQLite translation cache—with zero third-party dependencies and rich `--demo` offline coverage.

## 2. User Experience & Capabilities

### 2.1 AI Schedule Strategist & Congestion Audit Drawer (`UnifiedScheduleAiStrategistDrawerView`)
- **Entry Point**: Compact Atelier sparkle toggle button (`AI Strategist` / `AI 日程策略`) in `UnifiedScheduleHeaderBar` (`UnifiedScheduleToolbarView.swift`), opening a collapsible AI panel at the top of `UnifiedScheduleCalendarSheetView`.
- **Scope**: Analyzes the currently visible window (`week`, `month`, or `agenda`) and active filtered events (`filteredEvents`, capped to compact digest of top 28 events prioritized by overdue/conflict/near-term).
- **Structured AI Output (`UnifiedScheduleAiPlan`)**:
  - **Overload Risk Tier**: `balanced`, `tight`, `overloaded`, `critical` (with badge pill & congestion summary headline).
  - **Executive Game Plan**: Concise 2–3 sentence strategy in the user's selected output language (7 languages via `TranslationTargetLanguage`, defaulting to UI locale / AI settings).
  - **Conflict & Bottleneck Resolutions**: Actionable cards linking to specific conflicting/overdue `eventId`s with recommended action (`keep`, `reschedule`, `switch_async`, `batch_followup`, `delegate`), rationale, and one-click **"Draft Bilingual Reschedule"** button.
  - **Protected Focus Blocks & Priority Order**: Recommended deep-work windows and top 3–5 priority execution items.
  - **Quick Actions**: Language switcher, Refresh (bypass cache), Copy Markdown Briefing, Collapse, and Settings -> AI CTA when cloud AI is disabled outside `--demo`.
- **Caching & Glossary**:
  - Caches serialized JSON plans in SQLite KV via `store.client.translationCacheGet` / `translationCacheSet` using deterministic FNV-1a key `sched_ai_plan:<eventsHash>:<mode>:<lang>:<glossaryFp>` (TTL 12 hours; skips persisting demo fixtures).
  - Injects enabled `TranslationGlossaryStore.shared.enabledEntries` into prompt instructions so project names, VIP titles, and product terms stay consistent.

### 2.2 Cross-Language Reschedule & Time-Proposal Studio (`UnifiedScheduleAiRescheduleSheetView`)
- **Entry Point**:
  1. Compact sparkle action button (`AI Reschedule` / `AI 改期协商`) on eligible `UnifiedScheduleEventCardView` rows (meetings, follow-ups, snoozed items).
  2. Direct trigger from any conflict/bottleneck card inside `UnifiedScheduleAiStrategistDrawerView`.
- **Controls**:
  - **Intent** (`UnifiedScheduleRescheduleIntent`): `proposeNewSlot`, `switchToAsync`, `gracefulDelayUpdate`, `preMeetingAgendaPing`.
  - **Tone** (`UnifiedScheduleRescheduleTone`): `warm`, `diplomatic`, `executive`, `concise`.
  - **Target Language**: 7 `TranslationTargetLanguage` options (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`), pre-selected via heuristic auto-detection on event title/sender/context (falling back to counterparty language or user preference).
  - **Alternative Slot Selector**: Generates 3 deterministic smart alternative slots relative to the event's timestamp (avoiding existing calendar conflicts in `allEvents`), toggleable by the user, plus optional **Recipient Timezone** selector (e.g., Local, UTC, America/New_York, America/Los_Angeles, Europe/London, Asia/Tokyo, Asia/Shanghai) that renders paired local + counterparty times.
  - **Custom Context Note**: Optional single-line user instruction (e.g., "mention Q3 budget deck is attached").
- **Bilingual Generation & Verification Pipeline**:
  - Calls Responses API via `store.client.aiDraftReply` (anchored to `event.messageId` if present, otherwise first mailbox message ID, with `store.client.aiTranslateText` fallback on an empty mailbox) with Glossary rules.
  - Automatically runs **Back-Translation Verification** into the user's UI language via `store.client.aiTranslateText` whenever target language differs from UI locale, shown side-by-side / collapsible so the user can verify nuance before sending.
  - Runs **Time & Timezone Fact Guard** (`UnifiedScheduleAiEngine.verifyTimeFacts`): checks that selected proposed times/dates, timezone abbreviations/UTC offsets, and key numeric tokens present in the proposal are preserved in the generated draft, surfacing a green verified pill or amber discrepancy chips.
  - **One-Click Delivery**: Editable Subject & Body fields, Copy Draft, and **Open in Compose** (`store.prepareNewCompose()`, pre-filling recipient/subject/body and calling `openWindow(id: "compose")`).

### 2.3 Offline `--demo` Showcase
- When `--demo` is active (or AI is disabled in demo mode), both the Strategist Drawer and Reschedule Studio deliver rich, realistic bilingual EN/ZH-Hans (plus localized EN fallback for other target languages) plans, conflict advice, proposed slots, back-translations, and verified fact badges without network calls.
- When AI is disabled outside `--demo`, displays a clean non-blocking heuristic summary + localized template scaffold with an inline **Open AI Settings** button.

## 3. Architecture & Module Boundaries
- **Pure Domain Logic (`PlumeProductivityKit`, depends only on `PlumeModels`)**:
  - `UnifiedScheduleAiModels.swift`: Codable/Sendable models (`UnifiedScheduleOverloadTier`, `UnifiedScheduleActionKind`, `UnifiedScheduleAiConflictAdvice`, `UnifiedScheduleAiFocusBlock`, `UnifiedScheduleAiPlan`, `UnifiedScheduleRescheduleIntent`, `UnifiedScheduleRescheduleTone`, `UnifiedScheduleProposedSlot`, `UnifiedScheduleTimeFactCheck`, `UnifiedScheduleRescheduleDraft`, `UnifiedScheduleCacheEnvelope`).
  - `UnifiedScheduleAiEngine.swift`: Compact schedule digest builder, conflict-free alternative slot generator, FNV-1a cache key & TTL helper, Responses API prompt builders (with Glossary rules), fault-tolerant JSON extractor/parser (handling markdown fences / reasoning preambles), Time & Timezone Fact Guard, Markdown briefing exporter, and `--demo` fixtures.
  - `UnifiedScheduleAiL10n.swift`: Complete EN & ZH-Hans localized strings with strict key parity.
- **UI Layer (`PlumeProductivityUI`)**:
  - `UnifiedScheduleToolbarView.swift`: Add optional AI Strategist header toggle button (`isAiDrawerOpen`, `isAiLoading`, `onToggleAiStrategist`) to `UnifiedScheduleHeaderBar`.
  - `UnifiedScheduleEventCardView.swift`: Add optional `onOpenAiReschedule: ((UnifiedScheduleEvent) -> Void)?` sparkle action pill on meeting/follow-up/snoozed cards.
  - `UnifiedScheduleCalendarSheetView.swift`: Minimal state properties, drawer slot, and `.sheet(item: $rescheduleTargetEvent)` wiring (keeping file compact <= 470 lines).
  - `UnifiedScheduleCalendarSheetView+AiStrategist.swift`: Live Responses API orchestration, SQLite KV caching, Glossary configuration, back-translation, and Markdown export.
  - `UnifiedScheduleAiStrategistDrawerView.swift`: Plume Atelier collapsible drawer with risk badge, focus blocks, conflict resolution cards, language selector, and quick actions.
  - `UnifiedScheduleAiRescheduleSheetView.swift`: Dedicated 760x580 modal studio for cross-language reschedule/time-proposal drafting, slot & timezone picking, back-translation verification, Fact Guard badges, and Open in Compose.

## 4. Non-Goals & Redlines
- No Rust/daemon RPC changes, no `PlumeModels`/`PlumeAppCore` edits, no third-party Swift packages.
- Every file strictly <= 800 lines; Swift 6 strict concurrency (`Sendable`, `@MainActor`).
- Never hardcode any API keys or secrets.
