# Ticket: quick-reply-smart-chips-01 — Instant Context-Aware Smart Reply Chips

## Objective
Implement zero-latency, context-aware EN/ZH Smart Reply Chips in `QuickReplyBarView` backed by a pure Swift deterministic `SmartReplyChipEngine` in `PlumeModels`, with automatic suppression on automated/OTP/newsletter emails, 1-click expand-and-fill, full EN/ZH localization parity, and unit tests.

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/SmartReplyChipsModels.swift` (new)
- `apple/Sources/PlumeModels/SmartReplyChipsL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/QuickReplySmartChipsView.swift` (new)
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift`
- `apple/Tests/PlumeModelsTests/SmartReplyChipsTests.swift` (new)

## Implementation Plan
1. Create `SmartReplyChipsModels.swift` implementing `SmartReplyChipEngine` (automated-sender/OTP/newsletter/draft suppression, EN/ZH language detection, 5-way intent classification, and 3-chip suggestion generation).
2. Create `SmartReplyChipsL10n.swift` with complete EN/ZH chip labels, bodies, and accessibility strings.
3. Create `QuickReplySmartChipsView.swift` using Plume Atelier design primitives (`PlumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumePressButtonStyle`) with hover states, full-body tooltip preview, and `accessibilityReduceMotion` compliance.
4. Wire a concise (~20-line) integration in `QuickReplyBarView.swift` so chips appear when the draft is empty, and clicking a chip fills `draftText` and calls `expandAndFocus(consumeLaunchFlag: false)`. Keep `QuickReplyBarView.swift` well under 800 lines.
5. Add comprehensive unit tests in `SmartReplyChipsTests.swift` and run Swift tests + app build + Zero-Hijack visual QA.

## Verification
- `bash scripts/build-macos-app.sh --fast --install`
- `swift test --package-path apple --disable-xctest --filter SmartReplyChipsTests`
- `bash scripts/check-file-lines.sh`
- Zero-Hijack UI verification (`--view unified_inbox`) + `decision-gate`
