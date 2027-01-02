# Ticket: cleanup-reader-reminders-nominal-view-and-app-bundle-freshness-01

## Goal
Resolve Fast QA #14 cleanup items `[0]` and `[1]`:
1. Extract `detailActionReminders`, `snoozePickerPopover`, `followUpPickerPopover`, and `reminderPresetRow` into nominal SwiftUI `View` structs in `apple/Sources/PlumeApp/Views/MessageDetailActionRemindersView.swift`.
2. Enhance `scripts/build-macos-app.sh` with `--skip-build` / `--repackage-only` support and `PlumeGitCommit` / `PlumeBuildMode` metadata in `Contents/Info.plist` so QA passes can refresh and verify `/Applications/Plume Mail.app` cleanly without redundant builds.

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeApp/Views/MessageDetailActionRemindersView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift` (modify)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Cards.swift` (modify)
- `scripts/build-macos-app.sh` (modify)

Do NOT touch any files outside `owned_paths` (especially `MessageDetailView.swift`, `MessageDetailView+Header.swift`, or `MessageDetailView+Translation.swift`).

## Implementation Tasks
1. **Create `apple/Sources/PlumeApp/Views/MessageDetailActionRemindersView.swift`**:
   - Define `DetailActionRemindersView: View` with:
     - `@Bindable var store: AppStore`
     - `let detail: MessageDetail`
     - `let isDraft: Bool`
     - `@Binding var showSnoozePopover: Bool`
     - `@Binding var showCustomSnoozePicker: Bool`
     - `@Binding var customSnoozeDate: Date`
     - `@Binding var showFollowUpPopover: Bool`
     - `@Binding var showCustomFollowUpPicker: Bool`
     - `@Binding var customFollowUpDate: Date`
   - Render the Snooze and Follow-Up `PlumeIconButton` controls inside `if !isDraft` (matching the exact current behavior in `MessageDetailView+Toolbar.swift`, including `SmartSnoozeController.shared.open(for: [detail.summary])`, popover bindings, tints, help texts, and accessibility labels).
   - Define nominal `SnoozePickerPopoverView: View`, `FollowUpPickerPopoverView: View`, and `ReminderPresetRowView: View` in the same sibling file (carrying over all preset rows, custom `DatePicker` sections, unsnooze / cancel follow-up actions, widths, padding, and `.presentationBackground(palette.surfaceCard)`).
   - Include a private `static func tomorrowNineAm() -> Date` helper on `SnoozePickerPopoverView` matching `MessageDetailView.tomorrowNineAm()`.
   - Keep `MessageDetailActionRemindersView.swift` clean and compact (~280 lines, well under 800 lines).

2. **Update `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`**:
   - Replace `@ViewBuilder func detailActionReminders(_ detail: MessageDetail) -> some View` with a concrete returning function:
     `func detailActionReminders(_ detail: MessageDetail) -> DetailActionRemindersView`
     forwarding `store`, `detail`, `isDraft: isDraftDetail(detail)`, and the 6 existing reminder bindings.

3. **Trim `apple/Sources/PlumeApp/Views/MessageDetailView+Cards.swift`**:
   - Remove `snoozePickerPopover(_ detail:)`, `followUpPickerPopover(_ detail:)`, and `reminderPresetRow(icon:title:accent:action:)`.
   - Keep `snoozeStatusBanner` and `followUpStatusBanner` intact (they still drive the shared `showSnoozePopover` / `showFollowUpPopover` bindings on `MessageDetailView`).

4. **Upgrade `scripts/build-macos-app.sh`**:
   - Add `SKIP_BUILD="${PLUME_SKIP_BUILD:-0}"` and CLI flags `--skip-build` / `--repackage-only` (and update `Usage:` message).
   - When `SKIP_BUILD=1`, skip `cargo build` and `swift build`, validate that `$RUST_BIN_PATH` and `$SWIFT_OUT_DIR/PlumeApp` exist and are executable (print a clear error with the exact build command if missing), and continue cleanly to bundle assembly, signing, and install.
   - Compute `GIT_COMMIT="$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown")"` and embed `<key>PlumeGitCommit</key><string>${GIT_COMMIT}</string>` and `<key>PlumeBuildMode</key><string>${BUILD_MODE}</string>` inside the generated `Contents/Info.plist` (switch the heredoc from `<<'PLIST'` to `<<PLIST` or safely substitute the two keys without breaking any XML).
   - Print a concise freshness summary line (`Bundle metadata: commit=${GIT_COMMIT} mode=${BUILD_MODE}`) on success.

## Fast Zero-Compile Mode Rules (Mandatory)
- **Do NOT write unit tests** in this round.
- **Do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, `scripts/build-macos-app.sh`, or `scripts/check-file-lines.sh`** in this non-QA round.
- Carefully self-review Swift syntax, imports (`PlumeAppCore`, `PlumeModels`, `PlumeTriageUI`, `SwiftUI` as needed for `SmartSnoozeController` and `PlumeIconButton`), access levels, and shell quoting (`bash -n scripts/build-macos-app.sh` is syntax-only if desired, or manual static verification — do not run builds).
- Ensure all edited/created files are ≤ 800 lines, clean, and ready to compile in the next batched QA round.
