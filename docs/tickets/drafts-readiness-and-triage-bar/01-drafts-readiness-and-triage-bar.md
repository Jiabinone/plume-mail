# Ticket 01: Drafts Readiness & Stale Triage Bar (`drafts-readiness-and-triage-bar-01`)

## Objective
Ship an end-to-end Drafts Readiness & Stale Triage Bar for `--view drafts` so users can immediately filter drafts by readiness (`All` / `Ready` / `Needs Info` / `Stale >7d`), sort by edit recency or readiness, and bulk-clean stale drafts with one click.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeModels/DraftsTriageEngine.swift` (new)
- `apple/Sources/PlumeModels/DraftsTriageL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/DraftsTriageBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (modify — keep ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/DraftsTriageEngineTests.swift` (new)
- `crates/plume-daemon/src/demo/drafts.rs` (new)
- `crates/plume-daemon/src/demo/mod.rs` (modify — wire `demo::drafts`)
- `docs/specs/drafts-readiness-and-triage-bar.md`
- `docs/tickets/drafts-readiness-and-triage-bar/01-drafts-readiness-and-triage-bar.md`

## Implementation Checklist
1. **Models & Engine (`PlumeModels`)**:
   - Create `DraftsTriageEngine.swift`:
     - `DraftReadinessState`: `.ready`, `.needsAttention`, `.stale` (with `sfSymbol` and priority rank).
     - `DraftsTriageFilter`: `.all`, `.ready`, `.needsAttention`, `.stale` (`CaseIterable`, `Identifiable`, `systemImage`, `localizedTitle(localeCode:)`).
     - `DraftsTriageSort`: `.newestEdited`, `.oldestFirst`, `.readyFirst` (`CaseIterable`, `Identifiable`, `localizedTitle(localeCode:)`).
     - `DraftsTriageSummary`: `totalCount`, `readyCount`, `needsAttentionCount`, `staleCount`, `staleDraftIds`, `count(for:)`.
     - Static pure functions: `classify(_:now:staleAfterDays:)`, `summarize(_:now:staleAfterDays:)`, `filterAndSort(_:filter:sort:now:staleAfterDays:)`, `isMissingSubject(_:)`.
   - Create `DraftsTriageL10n.swift`:
     - Complete `"en"` and `"zh-Hans"` dictionaries with `string(_:localeCode:)` and `format(_:localeCode:_:)`.
2. **SwiftUI View (`PlumeApp`)**:
   - Create `DraftsTriageBarView.swift`:
     - Horizontally scrollable `ScrollView(.horizontal, showsIndicators: false)` filter pill strip (matching `SnoozedQueueBarView` aesthetic & narrow-column safety).
     - Sort menu button and conditional destructive-tinted **Clean Stale (N)** capsule button when `summary.staleCount > 0`.
   - Wire into `MessageListView.swift`:
     - Add `@State var draftsFilter: DraftsTriageFilter = .all`, `@State var draftsSort: DraftsTriageSort = .newestEdited`, `@State var isCleaningStaleDrafts: Bool = false`.
     - Add `isDraftsView` computed property (`store.selection == .smart(.drafts)`), apply `DraftsTriageEngine.filterAndSort` inside `displayedMessages`, render `draftsTriageBar` below the header divider when `isDraftsView && !store.messages.isEmpty`, reset `draftsFilter = .all` on selection change, and add filtered empty state case in `contextualEmptyStateView`.
3. **Demo Fixtures (`plume-daemon`)**:
   - Create `crates/plume-daemon/src/demo/drafts.rs` returning 3 deterministic demo drafts (`work:Drafts:206` ready, `gmail:Drafts:207` incomplete/missing subject, `work:Drafts:208` stale 10d, `gmail:Drafts:209` stale 19d — or 3 drafts covering all states alongside `work:Drafts:205`).
   - Wire `mod drafts;` and extend seeded messages in `crates/plume-daemon/src/demo/mod.rs`.
4. **Tests (`PlumeModelsTests` & `plume-daemon`)**:
   - Add `DraftsTriageEngineTests.swift` testing classification boundaries (6d vs 7d, empty/placeholder subject EN & ZH, empty snippet), filtering, all 3 sort orders, `staleDraftIds`, and EN/ZH localization key parity.
   - Verify `swift test --package-path apple --disable-xctest --filter DraftsTriageEngineTests`, `cargo check -p plume-daemon`, and `bash scripts/check-file-lines.sh`.

## Acceptance Criteria
- Opening `--demo --view drafts` shows the Drafts Triage Bar with non-zero counts in `All`, `Ready`, `Needs Info`, and `Stale`.
- Clicking each filter pill filters the draft list cleanly without text truncation at 300pt column width.
- Clicking **Clean Stale (N)** moves stale drafts to Trash and updates counts/list immediately.
- All unit tests pass and all modified/created files pass `scripts/check-file-lines.sh`.
