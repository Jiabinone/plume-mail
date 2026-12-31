# Ticket: Settings Accounts Sync Health Workbench (`settings-accounts-health-workbench-01`)

## Objective
Bring live multi-account sync health, unread/folder rollups, and one-click Sync All / per-account Sync Now actions directly into `Settings → Accounts` via a pure-Swift telemetry engine and compact Plume Atelier UI components.

## Owned Paths
- `apple/Sources/PlumeModels/AccountHealthWorkbenchEngine.swift` (new)
- `apple/Sources/PlumeModels/AccountHealthWorkbenchL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/AccountHealthWorkbenchView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift` (edit — minimal wiring, keep ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/AccountHealthWorkbenchTests.swift` (new)
- `docs/specs/settings-accounts-health-workbench.md`
- `docs/tickets/settings-accounts-health-workbench/01-settings-accounts-health-workbench.md`

## Implementation Tasks
1. **Pure-Swift Telemetry Engine (`AccountHealthWorkbenchEngine.swift`)**:
   - Define `AccountHealthStatus` (`.healthy`, `.syncing`, `.stale`, `.error(String)`, `.disabled`, `.neverSynced`), `AccountHealthSnapshot`, `AccountsOverviewSummary`, and `AccountHealthWorkbenchEngine`.
   - Implement `evaluate(accounts:syncHealth:folders:syncingAccountIds:now:)` and `relativeFreshness(lastSyncTs:now:localeCode:)`.
2. **Bilingual L10n (`AccountHealthWorkbenchL10n.swift`)**:
   - Add EN and ZH-Hans strings for overview KPI titles, status badges, relative freshness phrases, `Sync All`, and `Sync Now` tooltips.
3. **SwiftUI Workbench Views (`AccountHealthWorkbenchView.swift`) & Minimal Wiring (`SettingsView+Accounts.swift`)**:
   - Create `AccountsHealthOverviewCardView` (3-metric compact Atelier summary strip + `Sync All` button) and `AccountHealthTelemetryRowView` (status dot + freshness + unread/folder pills + error caption) + `AccountSyncActionButton` (per-account sync trigger with busy spinner).
   - Wire into `AccountsSettingsTab` in `SettingsView+Accounts.swift` (calling `.task { await store.refreshDiagnostics() }` when accounts exist, and tracking per-account `syncingAccountIds` around `await store.syncAccount(acct.id)` and `await store.syncAllAccounts()`). Keep `SettingsView+Accounts.swift` ≤ 800 lines.
4. **Unit Tests (`AccountHealthWorkbenchTests.swift`)**:
   - Test all 6 health states (`syncing`, `disabled`, `error`, `stale`, `healthy`, `neverSynced`), relative freshness formatting in EN/ZH, folder & unread rollups, aggregate `AccountsOverviewSummary`, and 100% EN/ZH L10n key/placeholder parity.

## Verification
- `swift test --package-path apple --disable-xctest --filter AccountHealthWorkbenchTests`
- `bash scripts/check-file-lines.sh`
- Zero-Hijack Visual QA target: `--demo --open-settings accounts` (Light/Dark × EN/ZH-Hans).
