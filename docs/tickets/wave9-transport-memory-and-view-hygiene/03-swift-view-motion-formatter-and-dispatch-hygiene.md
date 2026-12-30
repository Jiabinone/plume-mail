# 03: Reader Formatter Reuse, Reduce-Motion Progress Hygiene & Cancellable Focus/Layout Polish

**What to build:** Clean up residual SwiftUI view hygiene issues without adding any new feature entry points: eliminate the last inline `RelativeDateTimeFormatter()` in `MessageDetailView`, make `IndeterminateProgressBar` react cleanly to live Reduce Motion changes, guard remaining main-queue responder focus dispatches in Compose and Quick Reply against torn-down windows/views, and verify crisp EN/ZH Light/Dark rendering.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Sources/PlumeApp/Views/SyncProgressViews.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`
- `apple/Tests/PlumeAppTests/Wave9ViewHygieneTests.swift`

## Acceptance Criteria
- [ ] `MessageDetailView.swift` replaces its inline `RelativeDateTimeFormatter()` instantiation in the scheduled/outbox detail view with `PlumeRelativeTimeFormatter.string(for:relativeTo:localeCode:unitsStyle: .short)` and ensures all view transitions respect `accessibilityReduceMotion` via `PlumeMotion` helpers.
- [ ] `SyncProgressViews.swift` (`IndeterminateProgressBar`) guards its `.onAppear` repeating animation against `reduceMotion` and handles live `.onChange(of: reduceMotion)` so enabling Reduce Motion stops/resets `pulseActive` immediately without leaking a repeating animation.
- [ ] `ComposeWindowView.swift` and `QuickReplyBarView.swift` guard all remaining `DispatchQueue.main.async` responder-focus callbacks against detached views / nil or closing `NSWindow` instances so rapid window close or message switching cannot focus stale responders; verify Compose default 660px bottom toolbar has zero label clipping or vertical wrapping in EN and ZH-Hans.
- [ ] Add `Wave9ViewHygieneTests.swift` verifying `PlumeRelativeTimeFormatter` short-style formatting in EN/ZH-Hans and regression assertions for the cleaned-up view helpers.
- [ ] `swift test --package-path apple` passes 100%, `bash scripts/build-macos-app.sh --fast --install` succeeds, and Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) passes across Light/Dark and EN/ZH-Hans on main split view, scheduled/detail view, and compose window.
