# 03: Motion Craft, Reduce-Motion Compliance, Formatter Caching & EN/ZH Localization Hygiene

**What to build:** Polish animation craft and accessibility across Plume Mail's interactive views and popovers so every hover, reveal, and transition strictly obeys `PlumeMotion` and `@Environment(\.accessibilityReduceMotion)`, eliminate repeated formatter allocations in `Theme` and `StorageAndSyncHealthView`, and clean up genuinely orphaned keys in EN/ZH `Localizable.strings` backed by automated parity tests.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Owned paths:**
- `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift`
- `apple/Sources/PlumeApp/Views/SenderDossierPopover.swift`
- `apple/Sources/PlumeApp/Views/ReplyTemplatesPopover.swift`
- `apple/Sources/PlumeApp/Views/StorageAndSyncHealthView.swift`
- `apple/Sources/PlumeApp/Views/SyncProgressViews.swift`
- `apple/Sources/PlumeApp/Views/LabelPickerPopover.swift`
- `apple/Sources/PlumeApp/Views/MainSplitView.swift`
- `apple/Sources/PlumeApp/Views/Theme.swift`
- `apple/Sources/PlumeModels/Resources/en.lproj/Localizable.strings`
- `apple/Sources/PlumeModels/Resources/zh-Hans.lproj/Localizable.strings`
- `apple/Tests/PlumeAppTests/MotionAndLocalizationHygieneTests.swift`

**Acceptance criteria:**
- [ ] Every `withAnimation`, `.animation`, and `.transition` in `ThreadTimelineView`, `SenderDossierPopover`, `ReplyTemplatesPopover`, `StorageAndSyncHealthView`, `SyncProgressViews`, `LabelPickerPopover`, and `MainSplitView` respects `@Environment(\.accessibilityReduceMotion)` through `PlumeMotion.adaptive`, `PlumeMotion.perform`, `PlumeMotion.revealTransition`, or `PlumeMotion.scaleRevealTransition` (no raw `withAnimation(PlumeMotion.hover)` bypassing `reduceMotion`, no harsh `nil` snap where `reducedMotionCrossfade` belongs, and clean reset of indeterminate sync progress animation on disappear).
- [ ] `StorageAndSyncHealthView` caches/reuses `RelativeDateTimeFormatter` instead of allocating a new instance on every render, and `relativeTimeString(for:localeCode:)` in `Theme.swift` preserves its exact signature while avoiding unnecessary per-call formatter/locale allocations.
- [ ] `en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings` are audited to remove only provably orphaned keys while preserving 100% of static and dynamically constructed `L10n` key families.
- [ ] `MotionAndLocalizationHygieneTests.swift` enforces 100% EN/ZH key parity, format-specifier parity (`%@`, `%lld`, `%d`), zero empty localized values, and `relativeTimeString` EN/ZH formatting correctness.
- [ ] Zero new surface UI entrypoints are added; zero third-party Swift dependencies are introduced.
- [ ] `swift test --package-path apple` passes and Zero-Hijack UI-QA (`--demo`, Light/Dark × EN/ZH across Main view and Settings → Connection) passes via `decision-gate`.
