# Ticket: thread-decisions-and-qa-brief-01 — 零 Token 长邮件会话决策与待定问题简报提取器

- **Slug**: `thread-decisions-and-qa-brief`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)
- **Blocking edges**: none

## Owned Paths
- `apple/Sources/PlumeModels/ThreadBriefModels.swift` (new)
- `apple/Sources/PlumeModels/ThreadBriefEngine.swift` (new)
- `apple/Sources/PlumeModels/ThreadBriefL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ThreadBriefSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift` (minimal hook + sheet presentation, currently 550 lines)
- `apple/Sources/PlumeApp/Views/ThreadTimelineFilterBarView.swift` (compact Brief button beside Copy Digest, currently 387 lines)
- `apple/Tests/PlumeModelsTests/ThreadBriefTests.swift` (new)

## Acceptance Criteria
1. Implement pure-Swift `ThreadBriefEngine` stripping quoted reply blocks and signatures before extracting bilingual Decisions, Questions (`.open` vs `.likelyAnswered` based on subsequent replies from other participants), Deadlines, Amounts, and Participant Pulse metrics.
2. Provide `exportMarkdown(_:localeCode:)` generating a structured Executive Brief with `[ ]` / `[x]` status markers and `plume://message/<id>` deep links.
3. Provide rich bilingual `--demo` showcase synthesis when the active thread has minimal extracted items, clearly tagged with `isDemoSample` badge.
4. Implement `ThreadBriefSheetView` (760×560 Atelier sheet) with Overview / Decisions / Questions / Commitments tabs, open-only question toggle, participant pulse cards, copy brief button, and one-click jump to source message.
5. Wire compact Brief trigger cleanly into `ThreadTimelineFilterBarView` and `ThreadTimelineView` without modifying `MessageDetailView*`.
6. Guarantee 100% EN / ZH-Hans parity in `ThreadBriefL10n`, zero third-party deps, and full compliance with file-line redlines (`bash scripts/check-file-lines.sh`).
7. Verify with `swift build --package-path apple`, `swift test --package-path apple --disable-xctest --filter ThreadBriefTests`, and `bash scripts/check-file-lines.sh`.
