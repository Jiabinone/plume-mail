# Sidebar Quick Filter & Multi-Account Unread Rollup

## Problem Statement

Multi-account email users frequently configure 2–5 accounts (Work, Personal Gmail, Fastmail, iCloud, QQ), each with nested folders, plus custom color labels and saved smart views. In Plume Mail's current sidebar (`SidebarView.swift`), finding a specific folder, label, or saved view requires scrolling through multiple collapsible sections, and when account sections are collapsed, users cannot see at a glance which account has unread messages or jump straight into a specific account's Inbox.

## Solution

Add a zero-dependency, pure-Swift **Sidebar Quick Filter & Multi-Account Unread Rollup** integrated cleanly into the left sidebar:

1. **Compact Quick Filter Bar (`SidebarQuickFilterBarView`)**:
   - Sits unobtrusively at the top of the sidebar scroll area (preserving the exact 56pt titlebar clearance) with a magnifying glass icon, live filter input, `Esc` / clear-button reset, and a subtle match-count badge while filtering.
   - Deterministically filters across all sidebar entities simultaneously (case- and diacritic-insensitive, matching both EN & ZH localized titles):
     - **Smart Folders** (Focus, Smart Tools, Mailboxes)
     - **Saved Smart Views** (by name and query string)
     - **Custom Color Labels** (by label name)
     - **Accounts & Folders** (by account display name, email address, and folder path/display name; auto-expands accounts that have matching folders while filtering is active, without mutating the user's persisted collapse state when cleared).
   - Displays a clean localized empty state ("No matching folders or views" + one-click Clear Filter button) when no sidebar item matches.

2. **Multi-Account Unread Rollup Strip**:
   - Rendered automatically when 2+ accounts exist (and hidden cleanly during active text filtering to maximize result space, or when Focus Mode hides unread badges):
   - Shows compact per-account color-dot pills (`Work · 4`, `Gmail · 2`) computed deterministically from each account's Inbox unread count (falling back to total folder unread when no Inbox special-use folder is present).
   - Clicking an account pill selects that account's Inbox directly (expanding the account if needed), giving single-click multi-account triage.

## User Stories

1. As a multi-account user with 30+ folders and labels, I want to type `receipt` or `github` into the sidebar quick filter so only matching folders, labels, and saved views remain visible immediately.
2. As a bilingual user, I want the sidebar filter to match both English and Chinese smart folder names (e.g., typing `snooze` or `稍后` both find Snoozed).
3. As a user with 2+ accounts whose sidebar sections are collapsed, I want a compact account unread rollup strip at the top of the sidebar so I can see unread counts per account at a glance and click straight into that account's Inbox.
4. As a user in Focus Mode with unread badges hidden, I want the rollup strip to respect `FocusModeController.shared.shouldHideUnreadBadges` so focus hygiene is never broken.

## Architecture & Constraints

- **Zero External Dependencies**: Pure Swift `Foundation` + `SwiftUI` only.
- **Dedicated Localization**: `SidebarFilterL10n.swift` with 100% EN/ZH-Hans key and placeholder parity (no contention on `Localizable.strings`).
- **File Size Compliance**: `SidebarView.swift` (515 lines) and `SidebarView+Sections.swift` (518 lines) stay well under 600 lines (redline 800). Core matching and rollup math live in `SidebarFilterEngine.swift` (≤ 260 lines) and UI subviews in `SidebarQuickFilterBarView.swift` (≤ 280 lines).
- **Zero Overlap**: Does not touch `MessageListView.swift`, `SavedViewEditorSheet.swift`, `Compose*`, or Rust demo files. Works out-of-the-box with existing `--demo --view unified_inbox` multi-account demo seed data.

## Acceptance Criteria

- Filtering matches Smart Folders (EN & ZH titles), Saved Views (name + query), Custom Labels (name), and Accounts/Folders (account name, email, folder name/path) case- and diacritic-insensitively.
- Matching an account's folder automatically reveals that account's matched folders while filtering, and clearing the filter restores the original expansion state.
- Multi-account unread rollup computes deterministic per-account unread counts (preferring `\Inbox` special-use folder, with fallback to folder sum) and sorts or preserves account order cleanly; clicking a pill navigates to that account's Inbox.
- Respects `FocusModeController.shared.shouldHideUnreadBadges` by hiding numeric unread counts while Focus Mode suppresses badges.
- All unit tests in `SidebarFilterEngineTests.swift` pass, `bash scripts/check-file-lines.sh` passes, and `swift build --package-path apple` succeeds with zero warnings.
