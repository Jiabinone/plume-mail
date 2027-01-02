# Ticket: `ai-studios-cost-export-fact-guard-and-workflow-hardening-01`

## Goal
Digest seven concrete Swift AI studio cleanup items from `CLOSING_CLEANUP_QUEUE` per [spec](../../specs/ai-studios-cost-export-fact-guard-and-workflow-hardening.md):
1. Include optional per-scenario `$/1M` cost estimates and spend breakdown in `AiRoutingObservabilityEngine.buildSanitizedJsonReport` and wire `pricingPrefs` from `AiRoutingAndObservabilitySheetView`.
2. Mark `aiPlan` stale with an inline refresh prompt on task add/complete/delete in `ActionItemsHubSheetView`, and persist `ActionAiFollowUpDraft` per `(entryId, intent)` in memory while the hub sheet stays open.
3. Show a dirty-state warning badge and highlighted Refresh button when a localized Mail Merge subject/body is edited after back-translation in `ComposeMailMergeAiStudioSheetView`.
4. Reuse `ComposeCrossLangEngine.matchesSpelledNumber` inside `DraftEvolutionAiEngine.isTokenPreserved` for cross-language Arabic/English/Chinese numeral verification.
5. Upgrade `TrackersAiConciergeEngine.verifyIdentifierPreservation` to recognize equivalent currency formats (`$148.50` ↔ `USD 148.50` / `US$148.50` / `148.50 USD`, EUR/€, GBP/£, CNY/RMB/JPY/¥, KRW/₩).
6. Add a compact per-row quick Opt-Out shortcut button in `TrackerRadarHostRowView` wired directly to `openOptOutStudio(for: TrackerRadarOptOutTarget(hostItem:))` in `TrackerRadarSheetView`.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeProductivityKit/AiRoutingObservabilityEngine.swift`
- `apple/Sources/PlumeProductivityUI/Views/AiRoutingAndObservabilitySheetView.swift`
- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotL10n.swift`
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView.swift`
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView+AiCopilot.swift`
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsAiCopilotDrawerView.swift`
- `apple/Sources/PlumeProductivityUI/Views/ActionItemAiFollowUpSheetView.swift`
- `apple/Sources/PlumeComposeKit/DraftEvolutionAiEngine.swift`
- `apple/Sources/PlumeComposeKit/MailMergeAiL10n.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView.swift`
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeEngine.swift`
- `apple/Sources/PlumePrivacyKit/TrackerRadarAiL10n.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarRowViews.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView.swift`

## Implementation Steps
1. **Sanitized Telemetry JSON Cost Breakdown**:
   - In `AiRoutingObservabilityEngine.swift`, add `pricing: AiPricingPreferences? = nil` to `buildSanitizedJsonReport(summary:config:pricing:)`. When non-nil, compute `AiCostEstimationEngine.estimateCost(summary: summary, pricing: pricing)` and serialize a `cost_estimation` object (`currency: "USD"`, `total_estimated_usd`, `unpriced_record_count`, `scenarios: [...]`) into `ExportEnvelope`.
   - In `AiRoutingAndObservabilitySheetView.swift`, pass `pricing: pricingPrefs` in the Copy JSON action.
2. **Action Items Hub Stale Plan & In-Memory Follow-Up Drafts**:
   - Add symmetric EN / ZH-Hans keys (`action_ai.drawer.stale_notice`, `action_ai.drawer.stale_refresh`) to `ActionItemsAiCopilotL10n.swift`.
   - In `ActionItemsHubSheetView.swift` and `ActionItemsHubSheetView+AiCopilot.swift`, track `@State var isAiPlanStale = false` and `@State var cachedFollowUpDrafts: [String: ActionAiFollowUpDraft] = [:]`. Set `isAiPlanStale = true` whenever tasks are added, toggled, or deleted while `aiPlan != nil`, and clear it when `runAiExecutionPlan` completes.
   - In `ActionItemsAiCopilotDrawerView.swift`, accept `isStale: Bool = false` and render a compact stale-notice strip with a Refresh button when `isStale && plan != nil && !isLoading`.
   - In `ActionItemAiFollowUpSheetView.swift`, accept optional `initialDraftsByIntent: [ActionAiFollowUpIntent: ActionAiFollowUpDraft] = [:]` and `onDraftUpdated: ((ActionAiFollowUpIntent, ActionAiFollowUpDraft) -> Void)? = nil`, restoring saved drafts on appear and on intent switch, and saving both newly generated and user-edited subject/body drafts back to `ActionItemsHubSheetView`.
3. **Mail Merge Dirty Back-Translation Indicator**:
   - Add symmetric EN / ZH-Hans keys (`merge_ai.inspector.back_translation_stale`, `merge_ai.inspector.back_translation_stale_hint`) in `MailMergeAiL10n.swift`.
   - In `ComposeMailMergeAiStudioSheetView.swift` (keep total lines strictly `<= 800`), add `@State private var dirtyBackTranslationLanguages: Set<MailMergeAiLanguage> = []`, mark `selectedLanguage` dirty on manual localized subject/body edits, clear on refresh/re-localize, display the stale warning pill when dirty, and elevate the Refresh Back-Translation button to `.primary`.
4. **Cross-Language Spelled Numeral & Currency Fact Guards**:
   - In `DraftEvolutionAiEngine.swift`, invoke `ComposeCrossLangEngine.matchesSpelledNumber(token: digits, in: newLower)` inside `isTokenPreserved` when `kind == .number || kind == .amount`.
   - In `TrackersAiConciergeEngine.swift`, replace the raw `combined.contains($0)` check inside `verifyIdentifierPreservation` with a currency-aware identifier matcher supporting symbol/ISO code equivalence (`$`/`US$`/`USD`, `€`/`EUR`, `£`/`GBP`, `¥`/`CNY`/`RMB`/`JPY`, `₩`/`KRW`) and prefix/suffix placement with comma/decimal normalization.
5. **Tracker Surveillance Radar Per-Row Quick Opt-Out**:
   - Add symmetric EN / ZH-Hans keys (`tracker_ai.row.quick_optout`, `tracker_ai.row.quick_optout_help`) in `TrackerRadarAiL10n.swift`.
   - In `TrackerRadarRowViews.swift`, add optional `let onQuickOptOut: ((AttributedTrackerHost) -> Void)? = nil` to `TrackerRadarHostRowView` and render a compact non-truncating Opt-Out button in the row action strip.
   - In `TrackerRadarSheetView.swift`, pass `onQuickOptOut: { hostItem in openOptOutStudio(for: TrackerRadarOptOutTarget(hostItem: hostItem)) }`.

## Verification & Delivery Rules (Zero-Compile Fast-Dev Mode)
- **DO NOT** write unit tests and **DO NOT** run `swift test`, `swift build`, or `scripts/check-file-lines.sh` in this turn.
- Statically verify:
  - Every modified `.swift` file is strictly `<= 800` lines (`wc -l` only), paying close attention to `ComposeMailMergeAiStudioSheetView.swift` and `AiRoutingAndObservabilitySheetView.swift`.
  - Zero third-party Swift imports; Swift 6 `Sendable` / `@MainActor` safety; backward-compatible default parameters on all updated APIs.
  - 100% EN / ZH-Hans key parity across `ActionItemsAiCopilotL10n.swift`, `MailMergeAiL10n.swift`, and `TrackerRadarAiL10n.swift`.
- Commit cleanly on the assigned branch once static verification is complete.
