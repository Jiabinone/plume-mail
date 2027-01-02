# Spec: Reader Reminders Nominal View Extraction & macOS App Bundle Freshness Hygiene

## Overview
Clear two Fast QA #14 follow-up items in one clean, orthogonal maintenance slice:
1. Extract `detailActionReminders`, `snoozePickerPopover`, `followUpPickerPopover`, and `reminderPresetRow` out of opaque `@ViewBuilder` methods on `MessageDetailView` into nominal SwiftUI `View` structs in a dedicated sibling file (`MessageDetailActionRemindersView.swift`), continuing the SwiftUI type-checker de-escalation started in commit `5374b288`.
2. Harden `scripts/build-macos-app.sh` with a `--skip-build` / `--repackage-only` mode and `Info.plist` freshness metadata (`PlumeGitCommit`, `PlumeBuildMode`) so QA passes that already built `apple/.build/debug/PlumeApp` and `target/debug/plume` can refresh `/Applications/Plume Mail.app` in under a second and verify bundle freshness reliably without drift.

## Scope & Architecture

### 1. Nominal `DetailActionRemindersView` Extraction (`PlumeApp`)
- **New file**: `apple/Sources/PlumeApp/Views/MessageDetailActionRemindersView.swift`
  - `DetailActionRemindersView: View`:
    - Inputs: `@Bindable var store: AppStore`, `let detail: MessageDetail`, `let isDraft: Bool`, `@Binding var showSnoozePopover: Bool`, `@Binding var showCustomSnoozePicker: Bool`, `@Binding var customSnoozeDate: Date`, `@Binding var showFollowUpPopover: Bool`, `@Binding var showCustomFollowUpPicker: Bool`, `@Binding var customFollowUpDate: Date`.
    - Renders the Snooze (`clock` / `clock.fill`, opens `SmartSnoozeController.shared.open(for: [detail.summary])` while retaining `.popover(isPresented: $showSnoozePopover, arrowEdge: .bottom)`) and Follow-Up (`bell` / `bell.badge.fill`, toggles `showFollowUpPopover` with initialized `customFollowUpDate`) icon buttons when `!isDraft`.
    - Keeps exact existing accessibility labels, help texts, active tints (`palette.accentAi` / `palette.accentWarning`), and popover arrow edges so layout and interaction remain pixel-identical in both `MessageDetailView+Header` (`detailActionTriageCluster`) and `MessageDetailView+Toolbar` (`compactDetailActionBar`).
  - `SnoozePickerPopoverView: View`:
    - Moves `snoozePickerPopover(_ detail:)` verbatim into a nominal struct, with a private `static func tomorrowNineAm() -> Date` helper so `MessageDetailView.swift` requires zero edits.
  - `FollowUpPickerPopoverView: View`:
    - Moves `followUpPickerPopover(_ detail:)` verbatim into a nominal struct.
  - `ReminderPresetRowView: View`:
    - Moves `reminderPresetRow(icon:title:accent:action:)` into a reusable nominal struct used by both popovers.
- **Modified**: `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`
  - Change `func detailActionReminders(_ detail: MessageDetail) -> some View` to return concrete `DetailActionRemindersView` (removing `@ViewBuilder` and delegating all 6 existing `@State` bindings from `MessageDetailView`).
  - Callers in `MessageDetailView+Header.swift` and `MessageDetailView+Toolbar.swift` continue calling `detailActionReminders(detail)` with zero caller churn.
- **Modified**: `apple/Sources/PlumeApp/Views/MessageDetailView+Cards.swift`
  - Remove `snoozePickerPopover(_:)`, `followUpPickerPopover(_:)`, and `reminderPresetRow(icon:title:accent:action:)` (shrinking the file from ~530 lines down to ~310 lines).

### 2. macOS `.app` Bundle Freshness & Fast Repackaging (`scripts/build-macos-app.sh`)
- Add `--skip-build` (alias `--repackage-only`) CLI option (and env override `PLUME_SKIP_BUILD=1`):
  - When enabled, skip step 1 (`cargo build` and `swift build`), verify that `$RUST_BIN_PATH` and `$SWIFT_OUT_DIR/PlumeApp` already exist and are executable (exiting with a clear actionable error message if missing), and proceed directly to bundle assembly, signing, and optional `/Applications/Plume Mail.app` installation.
  - Update usage help text to document `--skip-build`.
- Embed bundle freshness metadata into generated `Contents/Info.plist`:
  - `PlumeGitCommit`: resolved via `git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown"`.
  - `PlumeBuildMode`: `$BUILD_MODE` (`fast` | `release` | `dist`).
  - Print a concise freshness summary (`Bundle metadata: commit=<sha> mode=<mode>`) after bundle assembly/install so QA rounds can immediately confirm `/Applications/Plume Mail.app` matches the built revision.
- Preserve all existing signing, `lsregister`, staging atomic swap, and `--fast` / `--dist` / `--install` / `--no-install` / `--install-dir` / `--open` behaviors unchanged.

## Constraints & Non-Goals
- Zero third-party Swift dependencies; zero changes to `MessageDetailView.swift`, `MessageDetailView+Header.swift`, or `MessageDetailView+Translation.swift`.
- Keep every modified and new file strictly ≤ 800 lines.
- Preserve exact EN/ZH-Hans localization keys (no new user-facing copy required).
