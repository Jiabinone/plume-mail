# Ticket: Sender Screener 2.0 — Domain-Grouped Batch Screening (`screener-domain-batch-and-rules-01`)

## Objective
Upgrade `ScreenerSheetView` with deterministic sender intent tagging, domain-grouped batch screening (with consumer-domain safety guardrails), quick filter chips, search, and 1-click domain/bulk batch actions.

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/ScreenerBatchEngine.swift` (new)
- `apple/Sources/PlumeModels/ScreenerBatchL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ScreenerDomainGroupView.swift` (new)
- `apple/Sources/PlumeApp/Views/ScreenerSheetView.swift`
- `apple/Sources/PlumeApp/State/AppStore+Screener.swift`
- `apple/Tests/PlumeModelsTests/ScreenerBatchEngineTests.swift` (new)
- `docs/specs/screener-domain-batch-and-rules.md`
- `docs/tickets/screener-domain-batch-and-rules/01-screener-domain-batch-and-rules.md`

## Implementation Steps
1. **Pure-Swift Engine & Localization (`PlumeModels`)**:
   - Create `ScreenerBatchEngine.swift` implementing `ScreenerSenderIntent`, `ScreenerPendingFilter`, `ScreenerViewMode`, `ScreenerDomainGroup`, intent classification, search/filter logic, domain grouping with consumer-domain isolation (`gmail.com`, `icloud.com`, `outlook.com`, `qq.com`, `163.com`, etc. never batch-grouped), and `bulkFeedCandidates`.
   - Create `ScreenerBatchL10n.swift` with complete EN & ZH-Hans strings.
2. **Store Batch Orchestration (`PlumeApp/State`)**:
   - Extend `AppStore+Screener.swift` with `applyScreenerBatchDecision(candidates:decision:scopeLabel:) async` reusing `client.decideScreener`, tracking `busyScreenerSenders`, updating state once per candidate, and triggering a single `loadMessages()` refresh when `affectedMessages > 0`.
3. **SwiftUI Domain Group & Toolbar UI (`PlumeApp/Views`)**:
   - Create `ScreenerDomainGroupView.swift` containing the pending toolbar (search, Flat/Grouped toggle, intent filter chips, "Feed All Bulk" action) and collapsible domain group cards with 1-click domain batch Inbox/Feed/Block buttons + per-sender intent badges.
   - Wire `ScreenerDomainGroupView` into `ScreenerSheetView.swift` while preserving existing `Y` / `F` / `N` keyboard shortcuts and keeping `ScreenerSheetView.swift` well under the 800-line redline.
4. **Unit Tests (`PlumeModelsTests`)**:
   - Add `ScreenerBatchEngineTests.swift` covering:
     - Intent classification across newsletter/bulk, no-reply/automated, receipt/billing, and personal senders.
     - Domain grouping: corporate/SaaS multi-sender grouping & ordering vs. consumer domain isolation guardrail.
     - Search + filter combinations and `bulkFeedCandidates` selection.
     - EN/ZH localization key parity.

## Acceptance Criteria
- [ ] `swift test --package-path apple --disable-xctest --filter ScreenerBatchEngineTests` passes.
- [ ] Opening Sender Screener in `--demo --view unified_inbox` renders the domain-grouped view, intent badges, filter chips, and working batch Inbox/Feed/Block actions without breaking existing `Y`/`F`/`N` shortcuts.
- [ ] Consumer domains (`gmail.com`, etc.) are never merged into a single batch domain card.
- [ ] `bash scripts/check-file-lines.sh` passes (all prod files ≤ 800 lines).
