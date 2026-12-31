# Ticket: Reader Thread Participants Radar & External-Domain Strip

## Goal
Add a compact, zero-token **Thread Participants Radar** below the message detail header that aggregates unique participants across the message & thread, highlights external domains on corporate accounts, and opens an interactive popover for 1-click Copy / Copy All / Compose / Filter actions.

## Scope & Owned Files
- New: `apple/Sources/PlumeModels/ThreadParticipantsAnalyzer.swift`
- New: `apple/Sources/PlumeModels/ThreadParticipantsL10n.swift`
- New: `apple/Sources/PlumeApp/Views/ThreadParticipantsPopoverView.swift`
- New: `apple/Sources/PlumeApp/Views/MessageDetailView+Participants.swift`
- New: `apple/Tests/PlumeModelsTests/ThreadParticipantsAnalyzerTests.swift`
- Edit (minimal wiring only, keep < 800 lines): `apple/Sources/PlumeApp/Views/MessageDetailView.swift`

## Acceptance Criteria
1. **Pure-Swift Analyzer (`ThreadParticipantsAnalyzer`)**:
   - Deduplicates participants across `detail.summary.from`, `detail.to`, `detail.cc`, and `store.threadMessages`.
   - Accurately flags `isExternal`, `isSelf`, `isVip`, roles (`from`/`to`/`cc`), and message count; suppresses noisy external warnings on personal freemail accounts.
   - Provides deterministic ordering and `copyAllString(excludingSelf:)`.
2. **Atelier Strip & Popover UI**:
   - Renders compactly below `detailHeader(detail)` when `>= 2` unique participants exist (never on drafts).
   - Displays overlapping initials avatars, participant count, and amber external-domain badge when external participants exist on a corporate account.
   - Clicking opens `ThreadParticipantsPopoverView` grouped by External / Internal with 1-click Copy Address, Copy All Emails, Compose to Person, and Filter by Sender.
   - Respects `accessibilityReduceMotion` and Light/Dark palettes.
3. **Localization & Verification**:
   - 100% EN/ZH key and format-placeholder parity verified by unit test in `ThreadParticipantsAnalyzerTests`.
   - `swift test --package-path apple --disable-xctest --filter ThreadParticipantsAnalyzerTests` passes.
   - `bash scripts/build-macos-app.sh --fast --install` builds cleanly and Zero-Hijack UI QA on `--view unified_inbox` passes `decision-gate`.
   - `bash scripts/check-file-lines.sh` passes with zero redline violations.
