# Ticket 01: Sidebar Quick Filter & Multi-Account Unread Rollup

## Scope
Implement a pure-Swift sidebar filter & multi-account unread rollup engine, dedicated EN/ZH localization, and compact Atelier UI controls in the left sidebar (`SidebarView`).

## Owned Paths
- `apple/Sources/PlumeModels/SidebarFilterEngine.swift` (new, ≤ 260 lines)
- `apple/Sources/PlumeModels/SidebarFilterL10n.swift` (new, ≤ 140 lines)
- `apple/Sources/PlumeApp/Views/SidebarQuickFilterBarView.swift` (new, ≤ 280 lines)
- `apple/Sources/PlumeApp/Views/SidebarView.swift` (minimal state + filtered section wiring, ≤ 580 lines)
- `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift` (support optional folder subset & filter auto-expand in `accountSection`, ≤ 560 lines)
- `apple/Tests/PlumeModelsTests/SidebarFilterEngineTests.swift` (new, ≤ 320 lines)
- `docs/specs/sidebar-folder-filter-and-account-unread-rollup.md`
- `docs/tickets/sidebar-folder-filter-and-account-unread-rollup/01-sidebar-folder-filter-and-account-unread-rollup.md`

## Implementation Checklist
1. **Pure Engine (`SidebarFilterEngine.swift`)**:
   - Define `SidebarFilterResult`: `focusFolders: [SmartFolder]`, `toolFolders: [SmartFolder]`, `mailboxFolders: [SmartFolder]`, `savedSearches: [SavedSearch]`, `labels: [MailLabel]`, `accountMatches: [SidebarAccountMatch]` (each containing `account: AccountInfo`, `matchedFolders: [FolderInfo]`, `matchedAccountHeader: Bool`), `totalMatchCount: Int`, `isEmpty: Bool`.
   - Implement `SidebarFilterEngine.filter(...)`:
     - Normalize query via trimming + `folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)`.
     - Empty query returns all items unmodified.
     - Match Smart Folders against both `"en"` and `"zh-Hans"` localized titles as well as `rawValue`.
     - Match Saved Views against `name` and `query`; Custom Labels against `name`.
     - Match Accounts against `displayName` / `email.address` (if header matches, include all of that account's folders) OR match individual folders by `name` / `path` / localized special-use title (include only matching folders and mark account for auto-expansion during active filter).
   - Define `AccountUnreadRollupItem` (`accountId`, `displayName`, `email`, `color: AccountColor`, `inboxFolderPath: String?`, `unreadCount: Int`).
   - Implement `SidebarFilterEngine.buildAccountRollup(accounts: [AccountInfo], foldersByAccount: [String: [FolderInfo]]) -> [AccountUnreadRollupItem]`:
     - Prefer the folder with `specialUse == .inbox` (or path case-insensitively `"INBOX"`) for `inboxFolderPath` and `unreadCount`; if absent, fall back to the first folder and sum of unread counts (clamped `>= 0`).
2. **Bilingual L10n (`SidebarFilterL10n.swift`)**:
   - Dedicated EN / ZH-Hans dictionary with 100% key and placeholder parity for filter placeholder, match count badge, clear button help, empty state title/action, and account rollup tooltip.
3. **Atelier UI (`SidebarQuickFilterBarView.swift`)**:
   - `SidebarQuickFilterBarView`: compact Atelier search pill (`radiusSm`, subtle border, magnifying glass, clear `xmark.circle.fill` button, `onExitCommand` to clear, match count pill when active).
   - `SidebarAccountRollupStripView`: horizontal scrollable row of compact account pills (color dot + short display name + monospaced unread badge when `unreadCount > 0 && !hideUnreadBadges`), highlighting the currently selected account's Inbox and jumping directly on click.
   - `SidebarFilterEmptyStateView`: clean centered empty state with `Clear Filter` button.
4. **Sidebar Wiring (`SidebarView.swift` & `SidebarView+Sections.swift`)**:
   - Add `@State private var sidebarFilterQuery: String = ""` in `SidebarView.swift`.
   - Render `SidebarQuickFilterBarView` and (when `store.accounts.count >= 2 && sidebarFilterQuery.isEmpty`) `SidebarAccountRollupStripView` at the top of the sidebar `VStack`.
   - Pass filtered collections to existing sections; hide empty sections during active filtering; auto-expand accounts with folder matches when filtering; show `SidebarFilterEmptyStateView` when `filterResult.isEmpty`.
5. **Unit Tests (`SidebarFilterEngineTests.swift`)**:
   - Test EN/ZH L10n 100% key parity.
   - Test empty query passthrough.
   - Test bilingual Smart Folder matching (`"snooze"` and `"稍后"` both match `.snoozed`).
   - Test Saved View (`name` and `query`) and Custom Label matching.
   - Test Account header vs. nested folder matching and diacritic-insensitive matching.
   - Test Account Unread Rollup computation (with Inbox special-use folder, fallback without Inbox, zero unread, and multi-account ordering).

## Verification
- `bash scripts/check-file-lines.sh`
- `swift test --package-path apple --disable-xctest --filter SidebarFilterEngineTests`
- `swift build --package-path apple`
- Post-merge UI QA views: `--demo --view unified_inbox` (Light/Dark × EN/ZH-Hans).
