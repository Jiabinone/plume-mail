# Sent Reply Radar AI Ghosting Risk Auditor & Bilingual Re-Engagement Studio

## Background & Problem
In `--view sent`, `SentReplyRadarBarView` currently tracks reply status counts (`awaiting`, `overdue ≥ 48h`, `tracking`, `replied`) and offers a static template nudge (`SentReplyRadarEngine.buildNudgeDraft`). For cross-border sales, partnerships, recruiting, and executive workflows, unanswered sent emails fail for subtle reasons—buried CTAs, open-ended questions, cross-language friction, or timezone/holiday slips—and a generic "just checking in" bump often lowers response rates or sounds culturally abrupt.

## Goals
1. **Inline AI Strategist Drawer in `SentReplyRadarBarView` (`--view sent`)**:
   - Compact trigger button in the action bar showing overdue/awaiting count and AI Strategist status.
   - Expandable `SentReplyAiStrategistDrawerView` surfacing:
     - Instant local structural risk scan across visible unanswered sent messages (hours waiting, buried/missing CTA, multi-question overload, cold outreach / external domain, weekend send-time slip, detected recipient language via `NaturalLanguage` + optional sender language profile hint).
     - Live AI portfolio diagnosis (`Responses API` via `store.client.aiBatchAnalyze` + `store.client.aiTranslateText` / `aiDraftReply`) assigning per-message **Ghosting Risk (`low` / `medium` / `high` / `critical`)**, root-cause category (`buriedCta`, `decisionBottleneck`, `languageFriction`, `timingSlip`, `missingContext`, `stakeholderAlignment`), concise bilingual explanation, and recommended re-engagement window.
2. **Cross-Language 3-Angle Re-Engagement Studio (`SentReplyAiNudgeSheetView`)**:
   - Lets the user inspect any unanswered sent email (defaulting to selected message or oldest overdue message) and switch between **3 high-conversion follow-up strategies**:
     - `gentleValueAdd` (warm value-add bump with concise context recap)
     - `executiveYesNo` (10-second binary decision / A-B shortener)
     - `gracefulCloseLoop` (polite break-up / close-the-loop check-in)
   - Auto-matches the recipient's language (overridable across `auto`, `en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`), locks active `TranslationGlossaryStore` entries, and generates:
     - Target-language follow-up subject & body
     - Side-by-side **Back-Translation into the user's UI language** for zero-ambiguity verification
     - **Fact Guard Audit** verifying amounts, currencies, dates, invoice/ticket IDs, percentages, and glossary terms were preserved verbatim
     - Cultural etiquette & send-window coaching note (e.g., Japanese cushion phrasing, German formal register, direct US brevity)
   - One-click **Open in Compose** (threaded with `In-Reply-To`, recipient, subject, and account signature), **Copy Bilingual Nudge**, and **Track +3 Days**.
3. **Caching, `--demo` Showcase & Bilingual Parity**:
   - Persists live AI results in SQLite KV cache via `store.client.getTranslationCache` / `setTranslationCache` (`sent_reply_ai_v1:<fnv1a64>`, 6-hour TTL; never caches `--demo` or deterministic fallback outputs).
   - Full deterministic `--demo` multilingual fixtures (EN / ZH / JA stalled sent threads) so `--demo --view sent` renders rich, interactive diagnostics and 3-angle bilingual nudges immediately.
   - Complete EN & ZH-Hans localization symmetry in `SentReplyAiStrategistL10n`.

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (depends only on `PlumeModels`):
  - `SentReplyAiStrategistModels.swift`: `SentGhostingRiskLevel`, `SentStallCause`, `SentFollowUpAngle`, `SentReplyToneOption`, `SentStructuralSignal`, `SentReplyRiskAssessment`, `SentReplyPortfolioReport`, `SentBilingualNudgeResult`, `SentFactGuardReport`, `SentReplyAiCacheEnvelope`.
  - `SentReplyAiStrategistL10n.swift`: Complete EN & ZH-Hans string dictionary + format helper.
  - `SentReplyAiStrategistEngine.swift`: Pure Foundation + `NaturalLanguage` engine for structural stall detection, language detection, FNV-1a cache key & 6h TTL envelope coding, Responses API prompt builders, resilient JSON/text parsers, Fact Guard validator, Markdown report exporter, and `--demo` fixtures.
- **`PlumeTriageUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`):
  - `SentReplyAiStrategistDrawerView.swift`: Compact inline Atelier drawer mounted below `SentReplyRadarBarView` action strip.
  - `SentReplyAiNudgeSheetView.swift`: Full sheet with stalled-message picker, AI Ghosting Risk breakdown, 3-angle strategy selector, target language & tone selector, live AI generation + side-by-side back-translation, Fact Guard badge strip, cultural etiquette callout, and Compose / Copy / Track +3d actions.
- **`PlumeApp`**:
  - `SentReplyRadarBarView.swift`: Minimal ≤ 25-line hook adding optional `messages: [MessageSummary] = []`, `store: AppStore? = nil`, `preferredLanguageResolver: ((String) -> String?)? = nil`, `onOpenAiNudgeDraft: ((SentNudgeDraft) -> Void)? = nil`, and mounting `aiStrategistTriggerButton` + `aiStrategistDrawerSection` + sheet.
  - `SentReplyRadarBarView+AiStrategist.swift`: Extension holding trigger pill, drawer wiring, sheet presentation, and `SenderLanguageProfileStore` language hint bridge from `MessageListView.sentReplyRadarBar`.

## Non-Goals & Redlines
- No third-party Swift packages.
- No modifications to Rust crates (reuses existing `ai.batch_analyze`, `ai.draft_reply`, `ai.translate_text`, `translation.cache_get`, `translation.cache_set`).
- Keep every single `.swift` file ≤ 800 lines (`SentReplyRadarBarView.swift` stays ~595 lines; each new file ≤ 720 lines).
- Do not duplicate `FollowUpRadarBarView` (`--view follow_up`) or `SnoozedQueueBarView` (`--view snoozed`).
