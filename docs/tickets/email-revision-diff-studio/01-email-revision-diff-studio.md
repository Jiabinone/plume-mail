# Ticket 01: Email Revision & Reply Diff Studio

- **ID**: `email-revision-diff-studio-01`
- **Spec**: `docs/specs/email-revision-diff-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Scope
Build a pure-Swift **Email Revision & Reply Diff Studio** sheet hooked into `ThreadTimelineView.swift`, enabling users to compare two messages in a thread (or a realistic `--demo` revision pair) with line-level and CJK/Latin word-level LCS diffing, quote/signature stripping, hunk jumping, and Markdown diff export.

## Owned Paths
- `apple/Sources/PlumeModels/EmailRevisionDiffModels.swift`
- `apple/Sources/PlumeModels/EmailRevisionDiffEngine.swift`
- `apple/Sources/PlumeModels/EmailRevisionDiffL10n.swift`
- `apple/Sources/PlumeApp/Views/EmailRevisionDiffSheetView.swift`
- `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift`
- `apple/Tests/PlumeModelsTests/EmailRevisionDiffTests.swift`

## Hard Constraints
- Do NOT touch `MessageDetailView+Header.swift` (791 lines — near redline) or `MessageDetailView.swift`.
- Zero third-party Swift dependencies.
- Keep every production file ≤ 800 lines and test file ≤ 1,000 lines (`ThreadTimelineView.swift` is 580 lines).
- Provide full EN + ZH-Hans key parity in `EmailRevisionDiffL10n.swift`.

## Implementation Steps
1. Create `EmailRevisionDiffModels.swift` defining view modes, line kinds, word spans, stats, diff input/result, and demo data container.
2. Create `EmailRevisionDiffEngine.swift` with HTML-to-text fallback, EN/ZH quote & signature stripper, mixed CJK/Latin tokenizer, bounded LCS line + word diff with `modified` pairing, context collapsing, suggested pair helper, Markdown exporter, and demo pair builder.
3. Create `EmailRevisionDiffL10n.swift` with full EN and ZH-Hans parity.
4. Create `EmailRevisionDiffSheetView.swift` with Atelier aesthetics, Base/Compare pickers + Swap, Unified/Side-by-Side/Changes Only switcher, Strip Quotes toggle, prev/next hunk jump, async body hydration via `store.client` (fallback to snippet), and Copy Markdown Diff Report.
5. Hook compact diff trigger button and `.sheet(isPresented: $showRevisionDiffSheet)` into `ThreadTimelineView.swift` (visible when `orderedMessages.count >= 2 || store.isDemoMode || store.launchDemoMode`).
6. Write unit tests in `EmailRevisionDiffTests.swift` covering diff accuracy, CJK/Latin spans, quote stripping, HTML fallback, Markdown export, demo pair, and L10n parity.

## Verification
- `bash scripts/check-file-lines.sh`
- `swift build --package-path apple --build-tests --disable-index-store`
- `swift test --package-path apple --disable-xctest --filter EmailRevisionDiffTests`
