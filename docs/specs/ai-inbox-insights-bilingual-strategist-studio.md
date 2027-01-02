# AI Inbox Insights Executive Strategist & Bilingual Work-Habits Digest Studio

## Background & Problem
`InboxInsightsSheetView` (`PlumeReaderUI`) renders rich local SQLite telemetry (`InboxInsightsReport`: `overview` with `totalReceived`, `unreadCount`, `starredCount`, `needsReplyCount`, `readRatePct`, `avgPerDay`, `peakHourUtc`, `dailyVolume`, `categories`, `hourlyDistribution`, and `topSenders`). However, busy cross-border knowledge workers still have to mentally interpret raw charts and numbers:
1. They cannot immediately tell **what is causing mailbox overload or reply bottlenecks** (e.g., high newsletter/promotions noise share, concentrated unread load from noisy senders, late-night peak arrival spikes, or growing needs-reply backlog) or what concrete triage rhythm and quiet-hours schedule would fix it.
2. Executives, team leads, and cross-border collaborators often need to share a **weekly/monthly communication ops summary**, **focus-hours / SLA response-boundary notice**, or **inbox delegation brief** with international colleagues in another language—accurately citing real inbox metrics without manually drafting or risking mistranslated numbers.

## Goals
1. **AI Executive Strategist & Work-Habits Audit Drawer (`InboxInsightsAiStrategistDrawerView`)**:
   - Collapsible Plume Atelier drawer embedded directly inside `InboxInsightsSheetView` (triggered from the header toolbar and persisted per-report in SQLite KV cache `insights_ai_audit:<fnv1a>:<lang>` with 24h TTL).
   - Uses Plume's live Responses API (`/responses`) path via `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` (falling back to `store.client.aiTranslateText(subject:body:targetLanguage:)` when mailbox has no anchor message) to analyze the active `InboxInsightsReport` + window (`7d`/`30d`/`90d`) + account scope and produce:
     - **Health Grade (`A`–`F`) & Bilingual Executive Diagnosis**: concise executive summary in the selected output language with an optional EN/ZH bilingual toggle.
     - **Typed Bottleneck & Noise Audit Cards** (`overload`, `noise`, `latency`, `focus` severities: `high`, `medium`, `tip`): explains concrete patterns (e.g., top low-read-rate sender, category noise ratio, peak-hour spike) with **one-click actionable triggers** wired to `InboxInsightsSheetView`'s existing `drillDown(toQuery:)` (filter sender in inbox) and `store.toggleSenderVip(senderAddr:displayName:)`.
     - **Personalized Focus Rhythm & Quiet-Hours Playbook**: 3–4 concrete schedule/triage recommendations anchored to the user's actual local peak hour and daily volume curve.
2. **Bilingual Stakeholder Digest & Focus-Boundary Studio Sheet (`InboxInsightsAiDigestSheetView`, `820×600`)**:
   - Dedicated dual-pane modal sheet supporting 3 cross-language communication templates (`weeklyOpsDigest`, `focusBoundaryNotice`, `delegationHandoffBrief`), 4 tone presets (`executive`, `collaborative`, `concise`, `boundary`), and all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`).
   - Generates a polished Subject + Body via Responses API (cached via SQLite KV `insights_ai_digest:<fnv1a>:<lang>:<kind>:<tone>`), plus **Live Back-Translation Verification** into the user's UI language (`localeCode`) so the user can verify nuances before sending.
   - **Metric Fact Guard**: deterministically verifies that key grounded report numbers (e.g., `windowDays`, `totalReceived`, `needsReplyCount`, `formattedReadRate`, `formattedAvgPerDay`, and top sender domains cited) are preserved faithfully and flags any missing or altered figures.
   - One-click **Copy Bilingual Markdown** (original + back-translation) and **Open in Compose** (`store.prepareNewCompose()`, populating `store.composeState.subject`, `store.composeState.body`, `store.composeState.suggestedTranslateLanguage`, and calling `openWindow(id: "compose")`).
3. **Offline `--demo` & AI-Disabled Support**:
   - In `--demo` mode (`store.isDemoMode || store.launchDemoMode`), delivers rich deterministic bilingual audits, actionable sender shortcuts, and multi-language digest/back-translation fixtures with zero network calls.
   - Outside `--demo` when cloud AI is disabled, provides a deterministic heuristic work-habits audit + template digest fallback along with an inline CTA banner guiding the user to Settings → AI.

## Architecture & Module Boundaries
- **`PlumeReaderKit` (Pure Swift, `public`, `Sendable`)**:
  - `InboxInsightsAiModels.swift`: `InboxInsightsAiHealthGrade`, `InboxInsightsAiFindingKind`, `InboxInsightsAiSeverity`, `InboxInsightsAiFinding`, `InboxInsightsAiPlaybookStep`, `InboxInsightsAiAuditReport`, `InboxInsightsAiDigestKind`, `InboxInsightsAiDigestTone`, `InboxInsightsAiDigestDraft`, `InboxInsightsAiMetricGuardReport`, `InboxInsightsAiCacheEnvelope`.
  - `InboxInsightsAiEngine.swift`: FNV-1a 64-bit stable fingerprint & SQLite KV cache key builders (with 24h TTL expiry helper), bounded report digest builder (overview + top 8 senders + categories + peak/trough hours), Responses API strict-JSON prompt builders for audit & digest, tolerant JSON/markdown-fence parser, `verifyMetricPreservation(report:subject:body:)`, bilingual Markdown exporter, deterministic `heuristicAudit(report:scopeLabel:localeCode:)` and `heuristicDigestDraft(...)`, and rich `--demo` fixtures.
  - `InboxInsightsAiL10n.swift`: Complete `en` and `zh-Hans` tables with 100% key parity.
- **`PlumeReaderUI` (SwiftUI, `package` / internal)**:
  - `InboxInsightsSheetView.swift` (currently 754 lines — **must stay ≤ 780 lines**): Add `import PlumeReaderKit`, `@Environment(\.openWindow) var openWindow`, promote only the minimal `@State`/helpers needed by the extension to internal access, add compact **AI Strategist** toggle button in `headerBar`, render `aiStrategistDrawerSection(for: report)` inside the loaded `ScrollView`, and attach `.sheet(isPresented: $showAiDigestSheet)`. If needed for line-budget safety, move `cardBackground`/`categoryColor` helpers to `InboxInsightsSheetView+AiStrategist.swift`.
  - `InboxInsightsSheetView+AiStrategist.swift`: Orchestrates AI audit execution, SQLite KV cache lookup/write (`store.client.getTranslationCache`/`setTranslationCache`), live Responses API call (`aiDraftReply` anchored to first mailbox message or `aiTranslateText` fallback), `--demo` / heuristic degradation, digest sheet launching, and Compose handoff.
  - `InboxInsightsAiStrategistDrawerView.swift`: Compact Atelier drawer showing health grade badge, bilingual executive diagnosis with EN/ZH toggle, typed bottleneck cards with 1-click Filter Sender / Toggle VIP buttons, Focus Playbook chips, Refresh, and **Open Digest Studio** CTA.
  - `InboxInsightsAiDigestSheetView.swift`: Dual-pane 820×600 studio with template & tone pickers, 7-language `TranslationTargetLanguage` selector, optional recipient/custom-note input, editable Subject/Body, live Back-Translation Verification panel, Metric Fact Guard strip, Copy Bilingual Markdown, and Open in Compose.

## Constraints & Redlines
- Zero third-party Swift dependencies.
- Every `.swift` file **≤ 800 lines** (keep `InboxInsightsSheetView.swift` ≤ 780 lines!).
- Swift 6 strict concurrency (`Sendable` models/engines, `@MainActor` SwiftUI state).
- No hardcoded API keys or secrets.
- Full EN & ZH-Hans L10n parity, Light/Dark Atelier palette tokens, and `PlumeMotion` reduced-motion support.
