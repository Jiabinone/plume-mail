# Ticket 01: Thread Timeline 2.0 — In-Thread Search, Participant/Attachment Filters & Markdown Digest

- **ID**: `thread-timeline-filter-and-digest-01`
- **Spec**: `docs/specs/thread-timeline-filter-and-digest.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--view unified_inbox --expand-thread`

## Objective

Upgrade `ThreadTimelineView` with a pure-Swift `ThreadTimelineInsightsEngine`, collapsed header unread/attachment badges, an expanded `ThreadTimelineFilterBarView` (All / Unread / Attachments pills, participant filter chips, inline keyword search, and Copy Markdown Digest), 100% EN/ZH localization, and comprehensive unit tests.

## Owned Paths (Strict)

- `apple/Sources/PlumeModels/ThreadTimelineInsightsEngine.swift` (new)
- `apple/Sources/PlumeModels/ThreadTimelineInsightsL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ThreadTimelineFilterBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift` (modify — keep strictly ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/ThreadTimelineInsightsEngineTests.swift` (new)
- `docs/specs/thread-timeline-filter-and-digest.md`
- `docs/tickets/thread-timeline-filter-and-digest/01-thread-timeline-filter-and-digest.md`

## Implementation Checklist

1. **Engine & Models (`ThreadTimelineInsightsEngine.swift`)**:
   - Define `ThreadTimelineFilterMode` (`.all`, `.unread`, `.withAttachments`), `ThreadTimelineFilterState`, `ThreadParticipantSummary`, and `ThreadSnapshotMetrics`.
   - Implement `ThreadTimelineInsightsEngine.metrics(for:vipAddresses:)` computing counts and deduplicated participants (case-insensitive normalized address, sorted by count desc then latest date desc).
   - Implement `ThreadTimelineInsightsEngine.filter(_:state:)` preserving chronological order (`ThreadTimelineHelper.orderedChronologically`) and applying mode + participant + case-insensitive query (matching `from.displayLabel`, `from.address`, `subject`, `snippet`).
   - Implement `ThreadTimelineInsightsEngine.exportMarkdownDigest(messages:localeCode:)` generating a crisp Markdown summary suitable for clipboard export.
2. **Localization (`ThreadTimelineInsightsL10n.swift`)**:
   - Add complete `en` and `zh-Hans` keys for filter pills, search placeholder, participant chip tooltips, copy digest button/copied feedback, empty-filter state, reset button, and Markdown digest headings.
3. **Filter Bar UI (`ThreadTimelineFilterBarView.swift`)**:
   - Compact Atelier bar with filter pills (`All`, `Unread`, `Attachments`), inline search field with clear button, Copy Digest button with transient checkmark feedback, and scrollable participant chips (highlighting the active participant filter).
4. **Timeline Integration (`ThreadTimelineView.swift`)**:
   - Add compact unread/attachment summary badges to `headerBar` when counts > 0.
   - Embed `ThreadTimelineFilterBarView` above `expandedTimelineList`, render filtered rows (with an empty-match card + Reset Filters button when filtered list is empty), and reset `filterState` whenever the thread message IDs change.
   - Respect `accessibilityReduceMotion`.
5. **Unit Tests (`ThreadTimelineInsightsEngineTests.swift`)**:
   - Test metrics & participant deduplication/ordering, every filter mode & combination, Markdown digest output (EN & ZH-Hans), and 100% EN/ZH localization parity.

## Acceptance Criteria

- `swift test --package-path apple --disable-xctest --filter ThreadTimelineInsightsEngineTests` passes 100%.
- `swift build --package-path apple` succeeds with zero warnings/errors.
- `bash scripts/check-file-lines.sh` passes (every modified/created file within redlines).
- `--demo --view unified_inbox --expand-thread` displays the upgraded thread timeline header badges and expanded filter bar cleanly in Light/Dark × EN/ZH-Hans.
