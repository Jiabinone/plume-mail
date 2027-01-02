# Spec: AI Telemetry Cost JSON Export, Cross-Language Fact Guards, Action Hub State Persistence & Tracker Quick Opt-Out Hardening

## Background & Goals
Seven concrete Swift AI studio cleanup items from `CLOSING_CLEANUP_QUEUE` close UX rough edges and false-positive Fact Guard warnings across Productivity, Compose, and Privacy studios with zero overlap against in-flight work:

1. **Cost Estimates in Sanitized AI Telemetry JSON Export**: `AiRoutingObservabilityEngine.buildSanitizedJsonReport` exports routing config and raw token/latency telemetry, omitting the user's configured per-scenario `$/1M` rates and estimated USD spend breakdown.
2. **Action Items Hub Stale Plan Awareness & Follow-Up Draft Preservation**: Adding, completing, or deleting tasks while the AI Execution Plan drawer is open leaves the displayed plan silently out of sync; likewise, closing and reopening the Follow-Up / Delegation sheet for an entry+intent discards user edits.
3. **Mail Merge Dirty Back-Translation Indicator**: After manually editing a localized email subject/body in `ComposeMailMergeAiStudioSheetView`, the right-hand back-translation pane shows the previous back-translation without signaling that it is now stale.
4. **Spelled-Out Cross-Language Numeral Verification in Draft Evolution**: `DraftEvolutionAiEngine.verifyFactPreservation` currently checks only literal digits, flagging valid cross-language translations where an LLM writes `3` as `三` or `three`. `ComposeCrossLangEngine.matchesSpelledNumber` already lives in the same `PlumeComposeKit` module and can be reused directly.
5. **Currency-Equivalent Identifier Preservation in Life Trackers Concierge**: `TrackersAiConciergeEngine.verifyIdentifierPreservation` uses exact substring checks, flagging valid LLM currency formatting like `USD 148.50` or `US$148.50` when the source token is `$148.50`.
6. **Per-Row Quick Opt-Out Shortcut in Tracker Surveillance Radar**: Users currently open the Opt-Out studio from the sheet header or AI Auditor drawer; adding a compact per-row Opt-Out button in `TrackerRadarHostRowView` lets users jump directly into `TrackerRadarAiOptOutSheetView` for any tracker host.

## Functional Design

### 1. Per-Scenario Cost Estimates in Sanitized Telemetry JSON Export
- **`apple/Sources/PlumeProductivityKit/AiRoutingObservabilityEngine.swift`**:
  - Extend `buildSanitizedJsonReport` with backward-compatible optional parameter `pricing: AiPricingPreferences? = nil`:
    ```swift
    public static func buildSanitizedJsonReport(
        summary: AiTelemetrySummaryResult,
        config: AiConfig,
        pricing: AiPricingPreferences? = nil
    ) -> String
    ```
  - When `pricing` is provided, compute `let cost = AiCostEstimationEngine.estimateCost(summary: summary, pricing: pricing)` and include a sanitized `cost_estimation` object in `ExportEnvelope` containing:
    - `currency`: `"USD"`
    - `total_estimated_usd`: `cost.totalEstimatedUsd`
    - `unpriced_record_count`: `cost.unpricedRecordCount`
    - `scenarios`: array of `{ scenario, calls, input_tokens, output_tokens, reasoning_tokens, input_usd_per_1m, output_usd_per_1m, has_custom_override, estimated_usd }`
  - Never include API keys, base URLs, proxies, or vault IDs.
- **`apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView.swift`**:
  - Pass `pricing: pricingPrefs` at the `Copy JSON` button call site.

### 2. Action Items Hub Stale Plan Invalidation & In-Memory Draft Persistence
- **`apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView.swift` & `ActionItemsHubSheetView+AiCopilot.swift`**:
  - Add `@State var isAiPlanStale: Bool = false` and `@State var cachedFollowUpDrafts: [String: ActionAiFollowUpDraft] = [:]` (keyed by `"\(entryId)::\(intent.rawValue)"`).
  - Whenever a user adds a quick task, toggles completion, or deletes a task inside `ActionItemsHubSheetView`:
    - If `aiPlan != nil`, set `isAiPlanStale = true` (and if `showAiDrawer && !isGeneratingAiPlan`, optionally clear stale error and surface the stale indicator with a one-click Refresh CTA in `ActionItemsAiCopilotDrawerView`).
  - Reset `isAiPlanStale = false` whenever `runAiExecutionPlan` finishes updating `aiPlan`.
- **`apple/Sources/PlumeProductivityUI/Views/ActionItemsAiCopilotDrawerView.swift`** & **`apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotL10n.swift`**:
  - Add `package let isStale: Bool = false` (default value preserving compatibility) to `ActionItemsAiCopilotDrawerView`.
  - When `isStale && plan != nil && !isLoading`, render a compact warning strip (`exclamationmark.arrow.trianglehead.counterclockwise`) telling the user tasks changed since the last plan with a one-click Refresh button.
  - Add symmetric EN / ZH-Hans keys (`action_ai.drawer.stale_notice`, `action_ai.drawer.stale_refresh`) to `ActionItemsAiCopilotL10n.swift`.
- **`apple/Sources/PlumeProductivityUI/Views/ActionItemAiFollowUpSheetView.swift`**:
  - Add optional `initialDraftsByIntent: [ActionAiFollowUpIntent: ActionAiFollowUpDraft] = [:]` and `onDraftUpdated: ((ActionAiFollowUpIntent, ActionAiFollowUpDraft) -> Void)? = nil` parameters to `init`.
  - On appear and when switching `intent`, restore the cached in-memory `ActionAiFollowUpDraft` for `(entry.id, intent)` if present (avoiding redundant regeneration and preserving manual edits to subject/body), and report every generated or edited draft back via `onDraftUpdated` so `ActionItemsHubSheetView.cachedFollowUpDrafts` retains edits across sheet close/reopen.

### 3. Mail Merge Dirty Back-Translation Indicator
- **`apple/Sources/PlumeComposeKit/MailMergeAiL10n.swift`**:
  - Add symmetric EN / ZH-Hans keys (`merge_ai.inspector.back_translation_stale`, `merge_ai.inspector.back_translation_stale_hint`).
- **`apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView.swift`** (currently 768 lines — keep additions compact, strictly `<= 800` lines):
  - Track `@State private var dirtyBackTranslationLanguages: Set<MailMergeAiLanguage> = []`.
  - When the user edits the localized subject or body for `selectedLanguage` (in the localized editor bindings), insert `selectedLanguage` into `dirtyBackTranslationLanguages`.
  - When `onRefreshBackTranslation(selectedLanguage)` or `onLocalizeLanguage` completes, remove `selectedLanguage` from `dirtyBackTranslationLanguages`.
  - When `dirtyBackTranslationLanguages.contains(selectedLanguage)` and a back-translation exists, show a subtle warning pill (`merge_ai.inspector.back_translation_stale`) in the back-translation header and elevate the Refresh Back-Translation button variant from `.secondary` to `.primary`.

### 4. Spelled-Out Numeral Equivalence in `DraftEvolutionAiEngine`
- **`apple/Sources/PlumeComposeKit/DraftEvolutionAiEngine.swift`**:
  - In `isTokenPreserved(_:kind:newLower:newCompactDigits:)`, when `kind == .number || kind == .amount` and literal/digit matching fails, check `ComposeCrossLangEngine.matchesSpelledNumber(token: digits, in: newLower)` (both files are in `PlumeComposeKit`, so `internal static func matchesSpelledNumber` is directly accessible without altering any access modifier).

### 5. Currency-Aware Identifier Preservation in `TrackersAiConciergeEngine`
- **`apple/Sources/PlumePrivacyKit/TrackersAiConciergeEngine.swift`**:
  - Upgrade `verifyIdentifierPreservation(item:subject:body:)` with a private helper `matchesIdentifier(_ token: String, in combined: String) -> Bool`:
    - Fast path: exact substring match (`combined.contains(token)`) or case-insensitive / whitespace-collapsed match.
    - Currency equivalence path: when `token` matches a currency amount (e.g., `$148.50`, `US$148.50`, `USD 148.50`, `€99.00`, `EUR 99.00`, `£40.00`, `GBP 40`, `¥500`, `CNY 500`, `RMB 500`, `JPY 500`, `₩12,000`, `KRW 12000`), normalize its currency family (`USD`, `EUR`, `GBP`, `CNY_JPY`, `KRW`) and canonical numeric value (comma-stripped, trailing `.00` optional) and match against normalized currency-amount tokens extracted from `combined` (supporting both prefix and suffix currency markers such as `148.50 USD` and `$148.50`).

### 6. Per-Row Quick Opt-Out Shortcut in Tracker Surveillance Radar
- **`apple/Sources/PlumePrivacyKit/TrackerRadarAiL10n.swift`**:
  - Add symmetric EN / ZH-Hans keys (`tracker_ai.row.quick_optout`, `tracker_ai.row.quick_optout_help`).
- **`apple/Sources/PlumePrivacyUI/Views/TrackerRadarRowViews.swift`** & **`apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView.swift`**:
  - Add optional `let onQuickOptOut: ((AttributedTrackerHost) -> Void)? = nil` to `TrackerRadarHostRowView`.
  - Render a compact, non-truncating `Opt-Out` pill action (`envelope.badge.shield.half.filled`) in the row's Tier-2 action area when `onQuickOptOut != nil`.
  - In `TrackerRadarSheetView.swift`, pass `onQuickOptOut: { hostItem in openOptOutStudio(for: TrackerRadarOptOutTarget(hostItem: hostItem)) }`.

## Non-Goals & Redlines
- Zero third-party Swift packages; pure SwiftUI / AppKit / Foundation.
- Keep every modified `.swift` file strictly `<= 800` lines (pay special attention to `ComposeMailMergeAiStudioSheetView.swift` at 768 lines and `AiRoutingAndObservabilitySheetView.swift` at 755 lines).
- Preserve 100% EN / ZH-Hans L10n key parity across all touched L10n files.
- Zero-compile fast-dev mode: do not write unit tests or run `swift test` / `swift build` / `scripts/check-file-lines.sh`.
