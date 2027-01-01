# Ticket: Trackers Hub Responsive Controls & Card Layout

- **ID**: `trackers-hub-controls-and-card-layout-01`
- **Spec**: `docs/specs/trackers-hub-controls-and-card-layout.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Objective
Fix horizontal crowding, label truncation, and footer action collisions in `TrackersHubSheetView` (`740 × 580`, 771 lines) across EN and ZH (light & dark), while decomposing the sheet well below the 800-line redline and adding pure presentation unit tests.

## Owned Paths
- `apple/Sources/PlumePrivacyKit/TrackersHubL10n.swift`
- `apple/Sources/PlumePrivacyKit/TrackersHubPresentationModel.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubControlsBarView.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubCardView.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubSheetView.swift`
- `apple/Tests/PlumePrivacyKitTests/TrackersHubPresentationTests.swift`

## Implementation Tasks
1. **Pure Presentation Model (`PlumePrivacyKit/TrackersHubPresentationModel.swift`)**:
   - Implement `TrackersHubBadgeDescriptor`, `TrackersHubCopyActionDescriptor`, `TrackersHubCardPresentation`, and `TrackersHubControlsPresentation` (`Sendable`).
   - Resolve deterministic badges for parcel, travel, bill, hidden, and demo-sample items; resolve ordered copy actions + open/hide labels; compute active-filter reset state and hidden-toggle text.
2. **Symmetric Localization (`PlumePrivacyKit/TrackersHubL10n.swift`)**:
   - Add any new symmetric EN/ZH key (such as `"trackers.controls.clear_filters"`) in both `enTable` and `zhHansTable`, preserving all existing keys.
3. **Extracted Controls Bar (`PlumePrivacyUI/Views/TrackersHubControlsBarView.swift`)**:
   - Split single-row crowded `controlsBar` into Row 1 (spacious search input + clear button + non-truncating `Show Hidden (N)` toggle) and Row 2 (`PlumeFlowLayout` category pills for `All`, `Packages`, `Trips`, `Bills` + optional inline clear-filters pill).
   - Ensure every tab label, count badge, and toggle uses `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`.
4. **Extracted Tracker Card (`PlumePrivacyUI/Views/TrackersHubCardView.swift`)**:
   - Use `PlumeFlowLayout` for header badges with a `.fixedSize(horizontal: true, vertical: false)` right-aligned timestamp.
   - Protect parcel ETA, travel departure time, and bill formatted amount with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`, and wrap long secondary metadata cleanly.
   - Use `ViewThatFits(in: .horizontal)` in the footer row so `senderName · subject` and the action cluster (`Copy`, secondary copy button, `Open Email`, Hide/Restore) never collide or clip text in EN or ZH.
5. **Slim `TrackersHubSheetView.swift` (≤ 400 lines)**:
   - Delegate controls and card rendering to the new sibling views, resize sheet to `780 × 590`, protect header `demo_badge` and `Close` button with `.fixedSize(horizontal: true, vertical: false)`, and add comfortable bottom scroll padding (`PlumeMetrics.space4`).
6. **Unit Tests (`PlumePrivacyKitTests/TrackersHubPresentationTests.swift`)**:
   - Verify badge ordering for parcel/travel/bill + dismissed + demo sample items, primary/secondary copy descriptors, active-filter detection, and full EN/ZH key parity in `TrackersHubL10n`.

## Verification
- `bash scripts/check-file-lines.sh`
- `bash scripts/test-all.sh --swift-only --filter PlumePrivacyKitTests`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack macOS UI verification + `decision-gate` (`ui-qa`) in `zh-Hans` light, `en` light, and `zh-Hans` dark (launch `--demo --view unified_inbox`, open Trackers Hub via background peekaboo AX click on the sidebar Trackers row).
