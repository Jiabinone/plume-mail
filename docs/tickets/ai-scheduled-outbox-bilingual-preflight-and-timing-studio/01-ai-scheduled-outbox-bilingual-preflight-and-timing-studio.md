# Ticket: Scheduled Outbox AI Bilingual Pre-Send Audit, Cross-Timezone Timing & Last-Mile Rewrite Studio (`ai-scheduled-outbox-bilingual-preflight-and-timing-studio-01`)

## Objective
Bring an end-to-end AI Pre-Send Bilingual Audit, Cross-Timezone Dispatch Strategist, and Last-Mile Rewrite Studio to Plume Mail's Scheduled Outbox (`--view scheduled`), spanning `PlumeProductivityKit`, `PlumeProductivityUI`, and a minimal hook in `PlumeApp` (`MessageDetailView+States.swift`).

## Fast Zero-Compile Mode Notice (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Focus on producing clean, idiomatic, Swift 6 concurrency-safe (`Sendable`, `@MainActor`), directly compilable production code with ≤ 800 lines per file, complete EN/ZH localization parity, and rich `--demo` data.

## Owned Paths (Strict — Do Not Touch Files Outside This List)
1. `apple/Sources/PlumeProductivityKit/ScheduledOutboxAiModels.swift` (new)
2. `apple/Sources/PlumeProductivityKit/ScheduledOutboxAiL10n.swift` (new)
3. `apple/Sources/PlumeProductivityKit/ScheduledOutboxAiEngine.swift` (new)
4. `apple/Sources/PlumeProductivityUI/Views/ScheduledOutboxAiCardView.swift` (new)
5. `apple/Sources/PlumeProductivityUI/Views/ScheduledOutboxAiStudioSheetView.swift` (new)
6. `apple/Sources/PlumeApp/Views/MessageDetailView+ScheduledAi.swift` (new)
7. `apple/Sources/PlumeApp/Views/MessageDetailView+States.swift` (minimal hook ≤ 10 lines)
8. `docs/specs/ai-scheduled-outbox-bilingual-preflight-and-timing-studio.md`
9. `docs/tickets/ai-scheduled-outbox-bilingual-preflight-and-timing-studio/01-ai-scheduled-outbox-bilingual-preflight-and-timing-studio.md`

## Implementation Checklist

### 1. `PlumeProductivityKit` (depends ONLY on `PlumeModels` & Foundation/`NaturalLanguage`)
- **`ScheduledOutboxAiModels.swift`**:
  - Define `ScheduledPreflightVerdict` (`ready`, `timingCaution`, `reviewBeforeSend`), `ScheduledRiskKind` (`offHoursTimezone`, `weekendDelivery`, `relativeDateDrift`, `missingAttachmentCue`, `crossLanguageToneCheck`, `failedDeliveryRecovery`), `ScheduledRiskFinding`, `ScheduledTimingRecommendation`, `ScheduledRewriteGoal` (`executiveConcise`, `warmDiplomatic`, `formalClient`, `fixDateAndClarity`, `localizeRecipientLanguage`), `ScheduledOutboxPayloadSnapshot`, `ScheduledPreflightReport`, `ScheduledFactGuardReport`, `ScheduledRewriteResult`, and `ScheduledOutboxAiCacheEnvelope`.
  - All public types must conform to `Sendable` (and `Codable`, `Equatable`, `Identifiable` where appropriate).
- **`ScheduledOutboxAiL10n.swift`**:
  - Implement `ScheduledOutboxAiL10n.string(_:localeCode:)` and `format(_:localeCode:_:)` with 100% EN & ZH-Hans parity for verdicts, risk findings, timezone windows, rewrite goals, Fact Guard badges, buttons, and status messages.
- **`ScheduledOutboxAiEngine.swift`**:
  - `analyzeLocally(item:payload:now:preferredRecipientLanguage:localeCode:)`:
    - Infers likely recipient timezone(s) from email domains/TLDs (e.g., `.jp` → `Asia/Tokyo`, `.de`/`.fr`/`.eu` → `Europe/Berlin`, `.uk` → `Europe/London`, `.cn`/`.hk`/`.tw`/`.sg` → `Asia/Shanghai`, `.au` → `Australia/Sydney`, default US/local heuristic) and checks whether `item.sendAtTs` lands outside 08:30–19:00 or on a weekend in recipient local time.
    - Detects relative-date drift (e.g., body mentions `"today"`, `"tonight"`, `"this afternoon"`, `"tomorrow"`, `"今天"`, `"今晚"`, `"明天"`) when `sendAtTs` is ≥ 18 hours away from `createdAtTs` / `now`.
    - Detects missing attachment cues (`payload.attachmentNames.isEmpty` while body mentions `"attach"`, `"enclosed"`, `"附件"`, `"详见附"`).
    - Detects message language via `NLLanguageRecognizer` and checks alignment against `preferredRecipientLanguage` (sourced from `SenderLanguageProfileStore` inside `PlumeProductivityUI`).
    - Computes up to 3 `ScheduledTimingRecommendation` windows (e.g., next recipient 09:15 business morning, cross-timezone overlap slot, immediate send).
  - `verifyFactGuard(originalSubject:originalBody:revisedSubject:revisedBody:glossary:)` — preserves numbers, currencies, dates, URLs, emails, and active glossary terms.
  - `cacheKey(...)`, `encodeCache(...)`, `decodeCache(...)` using FNV-1a 64-bit hash and 6h TTL (`scheduled_ai_v1:<hex>`), refusing to cache demo/fallback outputs.
  - `demoPayloadSnapshot(for:localeCode:)` and `demoRewriteResult(for:goal:targetLanguage:localeCode:)` providing rich bilingual showcase content in `--demo --view scheduled`.
  - `exportMarkdown(report:rewrite:localeCode:)` for copying the pre-send audit brief.

### 2. `PlumeProductivityUI` (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeProductivityKit`)
- **`ScheduledOutboxAiCardView.swift`** (`package struct`):
  - Hydrates `OutboxRequestResponse` asynchronously via `try? await store.client.getOutboxRequest(outboxId: item.id)` (keyed by `item.id` so switching scheduled items refreshes cleanly; falls back to `ScheduledOutboxAiEngine.demoPayloadSnapshot` in `--demo`).
  - Resolves recipient preferred language from `SenderLanguageProfileStore` (same `PlumeProductivityKit` module!).
  - Renders an Atelier `PlumeGlassCard` showing the readiness verdict pill, detected language badge, top 2 risk findings (off-hours timezone, relative-date drift, missing attachment, or clean pass), and a prominent **"AI Pre-Send & Bilingual Review"** button that opens `ScheduledOutboxAiStudioSheetView`.
- **`ScheduledOutboxAiStudioSheetView.swift`** (`package struct`, ~780x620 Atelier sheet):
  - Header with item subject, status badge, scheduled dispatch time, detected language, and **Copy Pre-Send Brief (Markdown)** button.
  - **Pre-Send Diagnostics & Cross-Timezone Timing Section**: lists all `ScheduledRiskFinding` items + up to 3 `ScheduledTimingRecommendation` cards (showing sender local time + recipient local time + bilingual rationale).
  - **Bilingual Back-Translation & Last-Mile Rewrite Lab**:
    - Controls: 5 `ScheduledRewriteGoal` pills, Target Language picker (`TranslationTargetLanguage`), active glossary badge (`TranslationGlossaryStore.shared.entries`).
    - **Back-Translation Verification**: calls `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` into the user's UI language (or target comparison language) and caches in SQLite KV cache (`scheduled_ai_v1:...`), displaying Original vs. Back-Translation side-by-side.
    - **Last-Mile AI Rewrite**: for `executiveConcise` / `warmDiplomatic` / `formalClient` / `fixDateAndClarity`, uses `store.client.aiPolishTextStream(...)` (or `aiTranslateText` with style/glossary for `localizeRecipientLanguage`) and also fetches back-translation when target language ≠ UI language; displays live loading/streaming status, `ScheduledFactGuardReport` badge, and cultural notes.
  - **Footer Action Bar**:
    - **"Pull Back to Compose with AI Rewrite"** (enabled when a rewrite or hydrated payload is ready — invokes `onPullBackToCompose(payload, revisedSubject, revisedBody)`).
    - **"Copy Revised Draft"** & **"Close"**.

### 3. `PlumeApp` Minimal Wiring
- **`MessageDetailView+ScheduledAi.swift`**:
  - Adds `scheduledOutboxAiCard(for item: OutboxItem) -> some View` instantiating `ScheduledOutboxAiCardView` with `onPullBackToCompose`:
    - If `item.status == .scheduled || item.status == .undoWindow`, calls `await store.undoSend(outboxId: item.id)`; if `item.status == .failed`, calls `await store.discardFailedOutbox(id: item.id)` (only after capturing full payload!).
    - Populates `store.composeState = ComposeDraftState(...)` with original `accountId`, `to`, `cc`, `bcc`, `inReplyTo`, `references`, and the AI-revised `subject` & `body` (avoiding duplicate signature if already present), then calls `openWindow(id: "compose")`.
- **`MessageDetailView+States.swift`** (currently 506 lines — keep total ≤ 520 lines):
  - Import `PlumeProductivityUI` (if not already imported) and render `scheduledOutboxAiCard(for: item)` inside `scheduledDetailView(_ item: OutboxItem)` right below the existing `OutboxRecoveryDetailCard` / delivery status `PlumeGlassCard`.

## Verification Criteria (Verified in Next Batch QA Round)
- Clean Swift 6 compilation with zero warnings and zero third-party packages.
- All files strictly ≤ 800 lines.
- Full EN & ZH-Hans localization parity.
- In `--demo --view scheduled`, selecting any scheduled item displays the AI Pre-Send Readiness Card and opens the full Bilingual Pre-Send & Last-Mile Rewrite Studio; in live mode, hydrates real `outbox.get_request` payload and invokes real daemon AI RPCs with Responses API & SQLite KV cache.
