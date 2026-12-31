# Ticket 01: Daily Briefing 2.0 — Interactive Morning Catch-Up Action Deck

## Goal
Upgrade the Daily Briefing tab in `InboxBriefingSheet` from a read-only summary into an interactive **Morning Catch-Up Action Deck** with inline per-item triage (Mark Read, Archive, Star, Snooze Tomorrow 9:00, Open), section-level batch actions, a live catch-up progress bar with Hide Handled toggle, one-click Markdown export (with `plume://message/<id>` links), EN/ZH parity, and unit tests.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeModels/DailyBriefingActionEngine.swift` (new)
- `apple/Sources/PlumeModels/DailyBriefingActionL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/DailyBriefingActionRowView.swift` (new)
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet.swift` (modify — wire hero progress/export bar, section batch pills, and `DailyBriefingActionRowView`)
- `apple/Tests/PlumeModelsTests/DailyBriefingActionEngineTests.swift` (new)
- `docs/specs/daily-briefing-action-deck.md`
- `docs/tickets/daily-briefing-action-deck/01-daily-briefing-action-deck.md`

## Implementation Plan (TDD)
1. **Red — Unit Tests (`DailyBriefingActionEngineTests.swift`)**:
   - Write tests for progress calculation (including cross-section deduplication), `visibleItems` / `hideHandled`, `unhandledMessageIds`, `tomorrowMorningDate`, EN/ZH `renderMarkdownBriefing` (checking checkboxes & `plume://message/` links), and 100% EN/ZH `DailyBriefingActionL10n` key + placeholder parity.
2. **Green — Pure-Swift Engine & L10n (`PlumeModels`)**:
   - Implement `DailyBriefingActionEngine.swift` and `DailyBriefingActionL10n.swift`.
3. **SwiftUI Components (`DailyBriefingActionRowView.swift`)**:
   - Build `DailyBriefingHeroProgressBar` (progress meter, handled/total counter, Hide Handled pill, Copy Markdown button with checkmark confirmation).
   - Build `DailyBriefingSectionBatchBar` (Mark Section Read pill + Archive Section pill for non-urgent/informational sections).
   - Build `DailyBriefingActionRowView` (sender, subject, urgency badge, timestamp, summary, inline triage icon buttons for Mark Read / Archive / Star / Snooze Tomorrow / Open, and muted/checkmarked handled state).
4. **Minimal Wiring (`InboxBriefingSheet.swift`)**:
   - Add `@State private var handledOutcomes: [String: DailyBriefingTriageAction] = [:]`, `@State private var inFlightIds: Set<String> = []`, `@State private var hideHandled: Bool = false`, and `@State private var copiedMarkdown: Bool = false`.
   - Wire `performBriefingAction(_:on:)` and `performSectionBatch(_:section:)` using `AppStore` (matching loaded `MessageSummary` or direct `store.client` fallback for unloaded IDs, updating `handledOutcomes` and refreshing counts).
   - Keep `InboxBriefingSheet.swift` well under 750 lines; do NOT touch `InboxBriefingSheet+AskInbox.swift`.
5. **Verification**:
   - Run `bash scripts/check-file-lines.sh`.
   - Run `swift test --package-path apple --disable-xctest --filter DailyBriefingActionEngineTests` and `swift build --package-path apple`.

## Acceptance Criteria
- [ ] Every briefing item supports inline Mark Read, Archive, Star, Snooze Tomorrow, and Open without closing the sheet (except Open).
- [ ] Hero card displays live catch-up progress (`X / Y handled`), Hide Handled toggle, and one-click Copy Markdown with `plume://message/<id>` deep links.
- [ ] Section headers support one-click Mark Section Read (and Archive Section for informational sections).
- [ ] Works seamlessly in `--demo` mode with Light/Dark and EN/ZH-Hans parity.
- [ ] Zero file-size redline violations and clean `swift build` + `DailyBriefingActionEngineTests`.
