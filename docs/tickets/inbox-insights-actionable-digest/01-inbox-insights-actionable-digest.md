# Ticket: `inbox-insights-actionable-digest-01` — Inbox Insights 2.0 Health Digest & Export

## Goal
Implement the **Actionable Inbox Health Digest & Report Export** upgrade for `InboxInsightsSheetView` per [docs/specs/inbox-insights-actionable-digest.md](file:///docs/specs/inbox-insights-actionable-digest.md).

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/InboxInsightsDigestEngine.swift` (new)
- `apple/Sources/PlumeModels/InboxInsightsDigestL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/InboxInsightsDigestCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/InboxInsightsSheetView.swift` (edit, minimal wiring <= 30 lines)
- `apple/Tests/PlumeModelsTests/InboxInsightsDigestTests.swift` (new)
- `docs/specs/inbox-insights-actionable-digest.md` (already planned)
- `docs/tickets/inbox-insights-actionable-digest/01-inbox-insights-actionable-digest.md` (this ticket)

## Implementation Checklist
1. **Engine (`InboxInsightsDigestEngine.swift`)**:
   - Define `InboxHealthGrade`, `InboxHealthRecommendation`, `NoisySenderCandidate`, `InboxHealthAssessment`, `InboxDigestExportFormat`, and `InboxInsightsDigestEngine`.
   - Implement `assess(report:)`, `noisySenders(from:)`, `renderMarkdownDigest(report:assessment:localeCode:generatedAt:)`, `renderJSONDigest(report:assessment:generatedAt:)`, and `suggestedFilename(windowDays:format:generatedAt:)`.
   - Handle empty reports cleanly (no division by zero).
2. **Localization (`InboxInsightsDigestL10n.swift`)**:
   - Provide complete EN and ZH-Hans tables with 100% key and format-placeholder parity.
3. **SwiftUI View (`InboxInsightsDigestCardView.swift`)**:
   - Render Health Grade badge (A–F) + score + 1–2 actionable recommendations.
   - Add Copy Markdown button (clipboard + 2s copied state) and Export menu (`.md` / `.json` via `NSSavePanel` with graceful cancel handling).
   - Render Noisy Senders quick-action strip with one-click Filter (drill-down) and VIP toggle callbacks.
4. **Minimal Wiring (`InboxInsightsSheetView.swift`)**:
   - Embed `InboxInsightsDigestCardView` in the loaded report content stack with callbacks to `drillDown(to:)` and VIP preference toggle.
   - Keep `InboxInsightsSheetView.swift` strictly <= 730 lines (under 800-line redline).
5. **Unit Tests (`InboxInsightsDigestTests.swift`)**:
   - Verify grade scoring across boundary fixtures, noisy sender extraction, Markdown/JSON export formatting & escaping, filename sanitization, and 100% EN/ZH L10n parity.

## Acceptance Criteria
- `bash scripts/check-file-lines.sh` passes with 0 violations.
- `swift test --package-path apple --filter InboxInsightsDigestTests --disable-xctest` passes 100%.
- `swift build --package-path apple` succeeds cleanly with zero warnings/errors.
- Opening Inbox Insights in `--demo` shows the Health Grade card, Copy Markdown / Export actions, and Noisy Senders quick-action strip cleanly in EN and ZH-Hans.
