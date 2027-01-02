# Ticket: ai-inbox-insights-bilingual-strategist-studio-01

## Objective
Implement the **AI Inbox Insights Executive Strategist & Bilingual Work-Habits Digest Studio** in `PlumeReaderKit` and `PlumeReaderUI`, turning local `InboxInsightsSheetView` charts into actionable bilingual executive audits, one-click sender triage actions, and 7-language stakeholder digests verified by Back-Translation and a deterministic Metric Fact Guard.

## Strictly Owned Paths (Do Not Modify Other Files)
- `apple/Sources/PlumeReaderKit/InboxInsightsAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/InboxInsightsAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/InboxInsightsAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/InboxInsightsSheetView.swift` (edit — keep ≤ 780 lines!)
- `apple/Sources/PlumeReaderUI/Views/InboxInsightsSheetView+AiStrategist.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/InboxInsightsAiStrategistDrawerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/InboxInsightsAiDigestSheetView.swift` (new)

## Zero-Compile Fast-Dev Rules (Mandatory)
- **Do NOT write unit tests** and **do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`**. Compilation, tests, line-count gate, and Peekaboo UI QA are consolidated into the scheduled 3-round verification batch.
- Instead, carefully self-audit before committing:
  1. Verify every owned `.swift` file is **≤ 780 lines** (check with `wc -l`).
  2. Verify `InboxInsightsSheetView.swift` stays **≤ 780 lines** (currently 754 lines; promote only needed `@State`/helper members to internal so `+AiStrategist.swift` compiles cleanly in Swift 6, and optionally relocate small helpers like `cardBackground`/`categoryColor` into `+AiStrategist.swift` to stay well under 780 lines).
  3. Verify 100% EN / ZH-Hans key parity in `InboxInsightsAiL10n.swift`.
  4. Verify zero hardcoded secrets/API keys and zero third-party imports.

## Implementation Plan

### 1. `PlumeReaderKit` Pure-Swift Models, Engine & L10n
- **`InboxInsightsAiModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
  - `InboxInsightsAiHealthGrade` (`a`, `b`, `c`, `d`, `f`)
  - `InboxInsightsAiFindingKind` (`overload`, `noise`, `latency`, `focus`) & `InboxInsightsAiSeverity` (`high`, `medium`, `tip`)
  - `InboxInsightsAiFinding` (`id`, `kind`, `severity`, `title`, `detail`, `targetSenderAddr: String?`, `targetSenderDisplay: String?`, `recommendedActionLabel`)
  - `InboxInsightsAiPlaybookStep` (`id`, `windowLabel`, `title`, `rationale`)
  - `InboxInsightsAiAuditReport` (`grade`, `headline`, `executiveSummary`, `secondarySummary: String?`, `findings: [InboxInsightsAiFinding]`, `playbook: [InboxInsightsAiPlaybookStep]`, `outputLanguage`, `isHeuristicFallback`, `generatedAtTs`)
  - `InboxInsightsAiDigestKind` (`weeklyOpsDigest`, `focusBoundaryNotice`, `delegationHandoffBrief`) & `InboxInsightsAiDigestTone` (`executive`, `collaborative`, `concise`, `boundary`)
  - `InboxInsightsAiDigestDraft` (`kind`, `tone`, `targetLanguage: TranslationTargetLanguage`, `subject`, `body`, `backTranslationSubject: String?`, `backTranslationBody: String?`, `isHeuristicFallback`, `generatedAtTs`)
  - `InboxInsightsAiMetricGuardItem` (`label`, `expectedToken`, `isPreserved`) & `InboxInsightsAiMetricGuardReport` (`items`, `allPreserved`, `preservedCount`, `totalCount`)
- **`InboxInsightsAiEngine.swift`** (`public enum InboxInsightsAiEngine: Sendable`):
  - Deterministic FNV-1a 64-bit hash for stable cache keys (`insights_ai_audit:<hash>:<lang>` and `insights_ai_digest:<hash>:<lang>:<kind>:<tone>`), plus 24-hour TTL wrapper (`InboxInsightsAiCacheEnvelope<T>`).
  - `buildCompactReportDigest(report:scopeLabel:localeCode:)` summarizing `overview` (`windowDays`, `totalReceived`, `unreadCount`, `starredCount`, `needsReplyCount`, `formattedReadRate`, `formattedAvgPerDay`, `formattedPeakHourLocal()`), `categories`, top 8 `topSenders`, and peak daily volume day.
  - Responses API prompt builders (`buildAuditInstruction(...)`, `buildDigestInstruction(...)`, `buildBackTranslationPrompt(...)`) requesting strict JSON (no markdown chatter) and supporting glossary terms if provided.
  - Tolerant JSON extractor (`extractJsonObject(from:)`) handling code fences and partial fields, cleanly decoding `InboxInsightsAiAuditReport` and `InboxInsightsAiDigestDraft`.
  - `verifyMetricPreservation(report:subject:body:localeCode:)`: checks key grounded report metrics (`windowDays`, `totalReceived`, `needsReplyCount`, `formattedReadRate`) using comma/space-tolerant numeric matching so the user immediately sees whether the generated digest stayed faithful to local SQLite facts.
  - `formatBilingualMarkdown(draft:report:localeCode:)`: clean copyable Markdown with primary draft + back-translation section + metric footer.
  - Deterministic `heuristicAudit(report:scopeLabel:localeCode:)` and `heuristicDigestDraft(report:scopeLabel:kind:tone:targetLanguage:customNote:localeCode:)` plus rich `--demo` fixtures covering EN and ZH-Hans (and all 7 target languages cleanly).
- **`InboxInsightsAiL10n.swift`** (`public enum InboxInsightsAiL10n: Sendable`):
  - Complete `en` and `zh-Hans` dictionaries with 100% key parity (`string(_:localeCode:)` and `format(_:localeCode:_:)`) covering drawer UI, health grades, finding kinds, digest studio controls, back-translation status, Metric Fact Guard, empty/error states, and Settings → AI CTA.

### 2. `PlumeReaderUI` Integration & Studio Views
- **`InboxInsightsSheetView.swift`** (keep ≤ 780 lines!):
  - Import `PlumeReaderKit`.
  - Add `@Environment(\.openWindow) var openWindow` and internal `@State` properties for AI drawer expansion, audit loading/report/error, bilingual secondary toggle, and digest sheet presentation (`showAiDigestSheet`, `initialDigestKind`).
  - Promote `localeCode`, `selectedWindow`, `request`, `result`, `drillDown(toQuery:)` to internal access as needed by `+AiStrategist.swift`.
  - Add a compact **AI Strategist** pill button in `headerBar` (using `palette.accentAi` / `palette.accentAiSoft`, `sparkles` icon) that expands/runs the AI strategist drawer.
  - Inside `case .loaded(let report)`'s `ScrollView`, render `aiStrategistDrawerSection(for: report)` right above or below `InboxInsightsDigestCardView`.
  - Attach `.sheet(isPresented: $showAiDigestSheet)` presenting `InboxInsightsAiDigestSheetView`.
  - Reset/clear transient AI error when `activeRequest` changes so window switches stay in sync.
- **`InboxInsightsSheetView+AiStrategist.swift`**:
  - Implements `aiStrategistHeaderButton`, `aiStrategistDrawerSection(for:)`, `runAiStrategistAudit(for:forceRefresh:)`, SQLite KV cache lookup/write (`store.client.getTranslationCache(key:)` / `setTranslationCache(key:contentJson:)`), live Responses API call (`store.client.aiDraftReply(messageId:instruction:outputLanguage:)` using `store.messages.first?.id`, falling back to `store.client.aiTranslateText(subject:body:targetLanguage:)` if mailbox has no messages), `--demo` and AI-disabled heuristic fallback, and `openDigestInCompose(subject:body:targetLanguage:)`:
    ```swift
    store.prepareNewCompose()
    store.composeState.subject = subject
    store.composeState.body = body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
    store.composeState.suggestedTranslateLanguage = targetLanguage
    showAiDigestSheet = false
    dismiss()
    openWindow(id: "compose")
    ```
- **`InboxInsightsAiStrategistDrawerView.swift`**:
  - Clean Plume Atelier collapsible card showing:
    - Header row with Health Grade pill (`A`–`F`), AI/Heuristic/Demo provenance badge, Bilingual toggle (when `secondarySummary != nil`), Refresh button, and **Digest Studio** button.
    - Executive Diagnosis block (primary + optional bilingual secondary summary).
    - Typed Bottleneck & Noise Audit cards with severity color accents (`accentDanger` / `accentWarning` / `accentPrimary`) and 1-click **Filter Sender** (`onFilterSender`) + **Toggle VIP** (`onToggleVip`) buttons when `targetSenderAddr` is present.
    - Focus Rhythm Playbook horizontal/wrapped cards with local time-window pills.
    - Inline Settings → AI CTA banner when AI is disabled outside `--demo`.
- **`InboxInsightsAiDigestSheetView.swift`** (`820×600`):
  - Left configuration column (~280pt): Digest Kind picker (`Weekly Ops Digest`, `Focus-Hours / SLA Notice`, `Delegation Brief`), Tone chips (`Executive`, `Collaborative`, `Concise`, `Boundary`), 7-language `TranslationTargetLanguage` picker, optional custom focus/recipient context `TextField`, grounded metrics summary card, and **Generate / Regenerate** button.
  - Right studio column: editable Subject & Body fields, live **Back-Translation Verification** card (with Refresh Back-Translation trigger via `store.client.aiTranslateText` in live mode or deterministic back-translation in `--demo`), deterministic **Metric Fact Guard** badge strip (green check or warning pills listing any altered/missing numbers), and footer with **Copy Bilingual Markdown** + **Open in Compose**.

## Acceptance Checklist (Self-Audit Only — No Build/Test Execution)
- [ ] All 7 files created/updated within `owned_paths`; no other files touched.
- [ ] Every file ≤ 780 lines (`wc -l`), especially `InboxInsightsSheetView.swift`.
- [ ] 100% EN / ZH-Hans key parity in `InboxInsightsAiL10n.swift`.
- [ ] Swift 6 `Sendable` / access-level consistency verified across `PlumeReaderKit` (`public`) and `PlumeReaderUI` (`package`/`internal`).
- [ ] Works seamlessly in `--demo` (zero network), AI-disabled (heuristic + CTA), and live Responses API (`/responses`) modes with SQLite KV cache.
