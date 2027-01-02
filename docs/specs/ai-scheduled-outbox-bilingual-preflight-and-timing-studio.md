# Scheduled Outbox AI Bilingual Pre-Send Audit, Cross-Timezone Timing & Last-Mile Rewrite Studio

## Background & Problem
`--view scheduled` (`MessageDetailView+States.swift` → `scheduledDetailView(_ item: OutboxItem)`) is currently the only major smart-queue view in Plume Mail without AI intelligence. When users schedule high-stakes international emails to dispatch hours or days later, three real-world failures frequently occur right before auto-dispatch:
1. **Cross-Timezone & Off-Hours Landing**: A scheduled timestamp looks reasonable in the sender's timezone but lands at 2:30 AM or on a Sunday for a recipient in Tokyo, London, or New York.
2. **Relative-Date & Context Drift**: The queued body says "today" / "今天" / "this afternoon" / "tomorrow" even though `sendAtTs` is ≥ 18 hours away, or mentions an attachment ("attached" / "附件") when `attachments` is empty.
3. **Second-Language Tone & Meaning Anxiety**: Users scheduled a foreign-language message hurriedly and want a fast **bilingual back-translation verification**, **cultural register audit**, and **last-mile AI rewrite** before it fires—with a safe 1-click path to pull the queued message back into Compose with the AI-improved text.

## Goals
1. **Full Queued Payload Hydration**:
   - Uses existing daemon RPC `store.client.getOutboxRequest(outboxId: item.id)` (`OutboxRequestResponse`) to inspect the real queued `subject`, `textBody`, `to`/`cc`/`bcc`, `attachments`, and `sendAtTs`, seamlessly falling back to rich multilingual `--demo` fixtures when `--demo` is active or when a demo item has no backend payload.
2. **Inline AI Pre-Send Readiness Card (`ScheduledOutboxAiCardView`) inside `--view scheduled`**:
   - Mounted cleanly in `scheduledDetailView(_ item: OutboxItem)` below the delivery card.
   - Displays instant local pre-flight diagnostics:
     - Readiness verdict (`Ready to Dispatch`, `Timing Caution`, `Review Before Send`)
     - Recipient timezone / off-hours landing heuristic (inferred from recipient domains/TLDs/locale cues + `sendAtTs`)
     - Relative-date drift warning (detects "today"/"tonight"/"this afternoon"/"今天"/"今晚" when scheduled ≥ 18h out)
     - Missing attachment cue check (`attachments.isEmpty` while body references attachment)
     - Detected message language badge + one-click **"AI Pre-Send & Bilingual Review"** button launching `ScheduledOutboxAiStudioSheetView`.
3. **Full Scheduled Outbox AI Bilingual Pre-Send & Last-Mile Rewrite Studio (`ScheduledOutboxAiStudioSheetView`)**:
   - **Cross-Timezone Dispatch Strategy**: Shows the current scheduled time converted across inferred recipient zones + up to 3 recommended business-hour dispatch windows with bilingual rationale.
   - **Bilingual Back-Translation & Cultural Audit**:
     - Powered by live `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` (injecting active `TranslationGlossaryStore` entries and respecting `SenderLanguageProfileStore` preferences) + `store.client.aiPolishTextStream(...)` / `store.client.aiTranslateStream(...)` for smooth live **Responses API streaming**!
     - Renders **Side-by-Side Original Queued Email vs. Back-Translation into UI Language** so the sender verifies exact nuances before auto-dispatch.
   - **Last-Mile AI Rewrite Modes**:
     - `executiveConcise` (tighten for senior readers)
     - `warmDiplomatic` (soften phrasing & add cultural courtesy)
     - `formalClient` (polished client-ready register)
     - `fixDateAndClarity` (replace drifting relative words like "today" with explicit absolute dates anchored to `sendAtTs`)
     - `localizeRecipientLanguage` (glossary-locked translation into recipient's native language with automatic back-translation verification)
   - **Fact Guard Audit**: Verifies all numbers, currencies, absolute dates, URLs, email addresses, and glossary terms remain intact across rewrites/translations.
   - **Safe Last-Mile Action Loop**:
     - **Pull Back to Compose with AI Rewrite**: cancels the scheduled item (`store.undoSend(outboxId: item.id)` or discards failed item cleanly), opens the `"compose"` window pre-populated with all original recipients (`to`, `cc`, `bcc`), `inReplyTo`, `references`, and the AI-revised subject & body so the user can re-schedule at the recommended time or send immediately.
     - **Copy Bilingual Pre-Send Brief (Markdown)**.
4. **SQLite KV Cache, `--demo` Showcase & EN/ZH Parity**:
   - Persists live AI audits via `store.client.getTranslationCache` / `setTranslationCache` (`scheduled_ai_v1:<fnv1a64>`, 6h TTL; never caches `--demo` or fallback).
   - Full EN & ZH-Hans strings in `ScheduledOutboxAiL10n`.

## Architecture & Module Boundaries
- **`PlumeProductivityKit`** (depends only on `PlumeModels`):
  - `ScheduledOutboxAiModels.swift`: `ScheduledPreflightVerdict`, `ScheduledRiskKind`, `ScheduledRiskFinding`, `ScheduledTimingRecommendation`, `ScheduledRewriteGoal`, `ScheduledOutboxPayloadSnapshot`, `ScheduledPreflightReport`, `ScheduledRewriteResult`, `ScheduledFactGuardReport`, `ScheduledOutboxAiCacheEnvelope`.
  - `ScheduledOutboxAiL10n.swift`: Full EN & ZH-Hans string table & formatting helper.
  - `ScheduledOutboxAiEngine.swift`: Pure Foundation + `NaturalLanguage` engine for timezone/off-hours inference, relative-date drift detection, missing-attachment detection, optimal business-hour window calculator, Responses API prompt builders, Fact Guard verifier, FNV-1a 6h cache helpers, Markdown exporter, and rich `--demo` fixtures.
- **`PlumeProductivityUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeProductivityKit`):
  - `ScheduledOutboxAiCardView.swift`: Inline Atelier pre-flight card shown inside `scheduledDetailView`.
  - `ScheduledOutboxAiStudioSheetView.swift`: Full 780x620 Atelier sheet with Timing Optimizer, Side-by-Side Back-Translation, Last-Mile Rewrite lab (supporting live streaming preview via `store.client.aiPolishTextStream` / `aiTranslateText`), Fact Guard strip, and Pull-Back-to-Compose workflow.
- **`PlumeApp`**:
  - `MessageDetailView+ScheduledAi.swift`: Extension mounting `scheduledOutboxAiCard(for:)` and wiring `onPullBackToCompose` (cancels/restores scheduled item, populates `store.composeState`, opens `"compose"` window).
  - `MessageDetailView+States.swift`: Minimal ≤ 10-line hook adding `scheduledOutboxAiCard(for: item)` inside `scheduledDetailView(_ item: OutboxItem)`.

## Non-Goals & Redlines
- No third-party Swift packages; no Rust backend changes required (reuses existing `outbox.get_request`, `ai.translate_text`, `ai.polish_text_stream`, `translation.cache_get`, `translation.cache_set`).
- Keep every file ≤ 800 lines (`MessageDetailView+States.swift` stays ~518 lines; every new file ≤ 720 lines).
- Do not overlap with `SnoozedQueueBarView` (`--view snoozed`) or `ComposeMeetingTimesPopoverView`.
