# Spec: Email Revision & Reply Diff Studio

## Problem
Plume Mail already diffs compose draft snapshots (`compose-draft-version-history-01`) and attachment pairs (`attachment-version-diff-studio-01`), but when a vendor sends a revised quote, a colleague replies with an edited proposal, or a stakeholder updates meeting terms in a thread, users still have to visually bounce between two emails to spot exact word/line changes.

## Goals
1. Provide a zero-dependency **Email Revision Diff Studio** sheet launched from a compact icon/pill control in `ThreadTimelineView.swift` (leaving `MessageDetailView+Header.swift` at 791 lines untouched!).
2. Support comparing any two messages in the current thread (and fallback to demo pair / subject-similar messages from `store.messages` when needed), with instant **Swap Base/Compare** action.
3. Implement pure-Swift **line-level + CJK/Latin mixed word-level LCS diff** with hunk grouping and collapsible unchanged context lines.
4. Provide a **Strip Quoted Replies & Signatures** toggle (`On ... wrote:`, `> ...`, `-- ` signature separator, `在 ... 写道：`) so email quoting noise never obscures real content revisions.
5. Support three view modes (**Unified**, **Side-by-Side**, **Changes Only**), summary stats pills (added / removed / modified lines + similarity %), prev/next change hunk jump controls, and **Copy Markdown Diff Report** export.
6. Provide realistic `--demo` revision pair fallback so testing or showcasing the studio in `--demo` mode immediately highlights meaningful CJK + English changes (pricing, dates, scope).

## Non-Goals
- No Rust daemon or SQLite schema changes.
- No modification to `MessageDetailView+Header.swift`, `MessageDetailView.swift`, or `AttachmentVersionDiffSheetView.swift`.
- Avoid full-mailbox background RPC crawling; compare `store.selectedDetail?.textBody` (plus fetched `try? await store.client.readMessage(id:)` for the selected base/compare pair when missing, falling back gracefully to `MessageSummary.snippet`).

## Architecture & Owned Files
- `apple/Sources/PlumeModels/EmailRevisionDiffModels.swift`: `EmailDiffViewMode` (`unified`, `sideBySide`, `changesOnly`), `EmailDiffLineKind` (`unchanged`, `added`, `removed`, `modified`), `EmailDiffTokenSpan`, `EmailDiffLine`, `EmailDiffStats`, `EmailDiffInput`, `EmailDiffResult`, `EmailDiffPairSuggestion`, `EmailDiffDemoData`.
- `apple/Sources/PlumeModels/EmailRevisionDiffEngine.swift`:
  - `normalizeBody(text: String, html: String?, stripQuotesAndSignatures: Bool) -> String` (lightweight HTML tag stripper when plain text is empty; strips `>` quotes, `On ... wrote:` / `在 ... 写道：` attribution blocks, and trailing `-- ` signature blocks)
  - `tokenizeMixed(_ line: String) -> [String]` (splits CJK characters individually, Latin words & numbers intact, preserving whitespace/punctuation so round-trip reconstruction is exact)
  - `diffLines(base: EmailDiffInput, target: EmailDiffInput, stripQuotes: Bool = true, contextLines: Int = 2) -> EmailDiffResult` (line-level LCS with safe line cap e.g. 600 lines for O(n·m) determinism, pairing adjacent removed+added lines into `modified` rows with inline word-level spans)
  - `suggestedPair(currentId: String, threadMessages: [MessageSummary]) -> (baseId: String, targetId: String)?`
  - `renderMarkdownReport(_ result: EmailDiffResult, base: EmailDiffInput, target: EmailDiffInput, localeCode: String) -> String`
  - `buildDemoPair(localeCode: String) -> (base: EmailDiffInput, target: EmailDiffInput)`
- `apple/Sources/PlumeModels/EmailRevisionDiffL10n.swift`: Full EN & ZH-Hans string keys with parity.
- `apple/Sources/PlumeApp/Views/EmailRevisionDiffSheetView.swift`: Atelier modal sheet (≈820×580):
  - Header with title, stats capsules (`+N` green, `−M` red, `~K` amber, similarity %), and Close button
  - Source bar: Base message picker, Swap button, Compare message picker, Demo Sample button (when in demo mode)
  - Toolbar: mode segmented control (Unified / Side-by-Side / Changes Only), Strip Quotes toggle, Prev/Next change jump buttons (`1 / N`), Copy Diff Report (Markdown)
  - Scrollable monospaced/clean diff body with subtle green/red/amber soft tints from `plumePalette`, inline word highlights, and safe `ScrollViewReader` hunk jumping
  - Graceful loading of missing message bodies via `store.client.readMessage(id:)` with fallback to `snippet`
- `apple/Sources/PlumeApp/Views/ThreadTimelineView.swift` (580 lines): Add a compact `doc.text.magnifyingglass` / `rectangle.split.2x1` button inside `stepperControls` (or directly next to it inside `headerBar`) when `orderedMessages.count >= 2 || store.isDemoMode`, opening `.sheet(isPresented: $showRevisionDiffSheet)`. Keeps total file well under 640 lines.
- `apple/Tests/PlumeModelsTests/EmailRevisionDiffTests.swift`: Unit tests covering identical/empty texts, pure insertions/deletions, modified lines with mixed CJK + English word-level spans, quote & signature stripping (EN & ZH), HTML fallback stripping, context collapsing, line cap safety, Markdown export, suggested pair selection, demo pair diff non-emptiness, and EN/ZH-Hans L10n key parity.

## Acceptance Criteria
1. All modified files remain ≤ 800 lines (tests ≤ 1,000 lines); zero new third-party dependencies.
2. Opening the sheet on any multi-message thread auto-selects the previous message as Base and current message as Compare, fetches full bodies cleanly (or falls back to snippets), and highlights inline word changes.
3. Strip Quotes toggle cleanly eliminates `>` quoted lines and `On ... wrote:` / `在 ... 写道：` attribution tails without removing original top content.
4. `swift test --package-path apple --disable-xctest --filter EmailRevisionDiffTests` and `swift build --package-path apple --build-tests --disable-index-store` succeed cleanly.
