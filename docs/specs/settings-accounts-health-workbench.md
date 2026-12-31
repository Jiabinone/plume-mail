# Settings Accounts Sync Health & Quick Diagnostics Workbench

## Problem Statement

In `Settings → Accounts` (`SettingsView+Accounts.swift`), each account row displays only its display name, email, protocol, signature badge, and Edit/Delete icons. Multi-account users cannot tell at a glance whether an account is healthy, stale, errored, or disabled, how many unread messages or folders it currently has, or trigger an immediate single-account or all-accounts sync without leaving the Accounts tab.

## Solution

Add a cohesive **Accounts Sync Health & Diagnostics Workbench** directly inside `Settings → Accounts`, reusing existing daemon diagnostics (`store.syncHealthReport`, `store.refreshDiagnostics()`) and sync APIs (`store.syncAccount(_:)`, `store.syncAllAccounts()`) with zero new backend RPCs:

1. **Pure-Swift Telemetry Engine (`AccountHealthWorkbenchEngine.swift`)**:
   - Joins `accounts: [AccountInfo]`, `syncHealthEntries: [AccountSyncHealth]`, `folders: [FolderInfo]`, and `syncingAccountIds: Set<String>` into deterministic `AccountHealthSnapshot` records:
     - `status`: `.syncing`, `.disabled`, `.error(String)`, `.stale` (last sync older than 60 minutes), `.healthy`, or `.neverSynced`.
     - `unreadCount`: summed across Inbox / account folders (avoiding double-counting Archive/All Mail where appropriate, using Inbox/standard folders cleanly).
     - `folderCount`: number of synced folders for the account.
     - `freshnessText(now:localeCode:)`: deterministic localized relative sync age (`Just now`, `5m ago`, `2h ago`, `Never synced`).
   - Computes an aggregate `AccountsOverviewSummary` (`totalAccounts`, `healthyCount`, `issueCount`, `totalUnread`, `totalFolders`).
2. **Bilingual Localization (`AccountHealthWorkbenchL10n.swift`)**:
   - Self-contained EN / ZH-Hans string dictionary with 100% key and format-placeholder parity verified by unit tests.
3. **Native Atelier Workbench UI (`AccountHealthWorkbenchView.swift`)**:
   - **Overview Summary Card** rendered above the accounts list in `AccountsSettingsTab`: compact 3-column KPI strip (`Healthy 2/2`, `Unread`, `Folders`) + one-click **Sync All** button with inline spinner while syncing.
   - **Per-Account Health Telemetry Row & Sync Action**: compact status dot + freshness label + unread/folder badges + inline error callout (when errored) + per-account **Sync Now** icon button (`PlumeIconButton` with spinner state) embedded cleanly into `SettingsView+Accounts.swift`'s `accountRow(_:)` (keeping `SettingsView+Accounts.swift` ≤ 800 lines).
   - Automatically refreshes diagnostics on tab appear via `.task { await store.refreshDiagnostics() }` so `--demo --open-settings accounts` renders live health metrics immediately.

## Acceptance Criteria

- `AccountHealthWorkbenchEngine` deterministically computes per-account health status, relative freshness labels, unread/folder rollups, and overall summary metrics.
- `Settings → Accounts` displays the compact overview strip with **Sync All** and per-account health telemetry + **Sync Now** button cleanly in both Light/Dark and EN/ZH-Hans without clipping.
- `AccountHealthWorkbenchL10n` has 100% EN/ZH key and format-placeholder parity.
- `SettingsView+Accounts.swift` stays ≤ 800 lines; zero third-party Swift dependencies.
- All new unit tests in `AccountHealthWorkbenchTests.swift` pass.
