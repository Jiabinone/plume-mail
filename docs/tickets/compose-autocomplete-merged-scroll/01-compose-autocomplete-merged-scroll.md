# Ticket 01: Compose Autocomplete Merged Scroll Container

- **ID**: `compose-autocomplete-merged-scroll-01`
- **Slug**: `compose-autocomplete-merged-scroll`
- **Spec**: `docs/specs/compose-autocomplete-merged-scroll.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--view unified_inbox"]` (open Compose window and type a non-`@` prefix matching both groups and contacts)
- **Is Cleanup**: `true`
- **Digested Queue Item**:
  - `[19] [contact-groups-compose-expand-01] In ComposeWindowView+Header.swift, typing a prefix without @ surfaces both matching groups and individual contacts stacked cleanly; if needed later, a single merged section scroll container can cap combined height when both lists are full.`

## Owned Paths
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`
- `apple/Sources/PlumeApp/Views/ComposeGroupAutocompletePopoverView.swift`
- `apple/Sources/PlumeApp/Views/ContactAutocompletePopoverView.swift`
- `apple/Sources/PlumeApp/Views/ComposeAutocompleteMergedPopoverView.swift`
- `apple/Tests/PlumeAppTests/ComposeAutocompleteMergedLayoutTests.swift`

## Strict Constraints
- Do NOT edit `en.lproj/Localizable.strings` or `zh-Hans.lproj/Localizable.strings`. Reuse existing `ContactGroupsL10n` and `ComposeProductivityL10n` keys.
- Do NOT add any third-party Swift dependencies.
- Keep all production `.swift` files ≤ 800 lines and test files ≤ 1,000 lines.
- Strictly preserve 0ms keyboard response (`PlumeMotion.keyboard`) on arrow-key highlight/scroll and Enter/Tab acceptance.
- Preserve exact standalone appearance when only groups or only contacts match.

## Implementation Checklist
1. Create `apple/Sources/PlumeApp/Views/ComposeAutocompleteMergedPopoverView.swift`:
   - Define `enum ComposeAutocompleteMergedLayout: Sendable`:
     - `static let mergedWidth: CGFloat = 400`
     - `static let maxScrollHeight: CGFloat = 320`
     - `static func groupRowID(_ index: Int) -> String` -> `"group-\(index)"`
     - `static func contactRowID(_ index: Int) -> String` -> `"contact-\(index)"`
     - `static func clampHighlightedIndex(_ index: Int, groupCount: Int, contactCount: Int) -> Int`
     - `static func targetScrollID(highlightedIndex: Int, groupCount: Int, contactCount: Int) -> String?`
   - Define `struct ComposeAutocompleteMergedPopoverView: View` wrapping both sections inside a single `PlumeGlassCard` (`elevation: .floating`, `palette.surfaceCardElevated` backing, width `400pt`), `ScrollViewReader` + capped-height vertical `ScrollView` (`maxHeight: 320`), a `palette.borderSubtle` hairline divider between sections, and one shared `footerHintRow` reusing `ComposeProductivityL10n` keys (`compose.contacts.hint.navigate`, `compose.contacts.hint.insert`, `compose.contacts.hint.dismiss`).
   - Scroll to `targetScrollID(...)` on `onChange(of: highlightedIndex)` without sluggish spring animation.
2. In `apple/Sources/PlumeApp/Views/ComposeGroupAutocompletePopoverView.swift`:
   - Add `var showsChrome: Bool = true` (default preserves standalone callers).
   - Attach `.id(ComposeAutocompleteMergedLayout.groupRowID(index))` to each group row.
   - When `showsChrome == false`, omit outer `PlumeGlassCard`, elevated background, fixed `frame(width: 400)`, and `footerHintRow`.
3. In `apple/Sources/PlumeApp/Views/ContactAutocompletePopoverView.swift`:
   - Add `var showsChrome: Bool = true` (default preserves standalone callers).
   - Attach `.id(ComposeAutocompleteMergedLayout.contactRowID(index))` to each suggestion row.
   - When `showsChrome == false`, omit outer `PlumeGlassCard`, elevated background, fixed `frame(width: 380)`, and `footerHintRow`.
4. In `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`:
   - When `!groups.isEmpty && !suggestions.isEmpty`, render `ComposeAutocompleteMergedPopoverView` with `highlightedIndex: safeIndex` and existing callbacks (`acceptGroup`, `onExpandIntoBcc`, `acceptSuggestion`, `togglePin`).
   - When only one list is non-empty, keep existing single-card rendering.
5. Create `apple/Tests/PlumeAppTests/ComposeAutocompleteMergedLayoutTests.swift`:
   - Unit test `clampHighlightedIndex` (empty, negative, in-range, out-of-range), `targetScrollID` (empty, group boundary, contact boundary, clamped overflow), and height/width constants.
6. Verify:
   - `bash scripts/check-file-lines.sh`
   - `swift build --package-path apple`
   - Record UI visual check status (note deferred post-merge Compose popover check if running in isolated worktree without installing app).

## Acceptance Criteria
- Single floating glass card with one shared footer hint bar when both groups and contacts match.
- Combined scrollable area is capped at `320pt` and scrolls smoothly with arrow-key navigation across both sections.
- Group-only (`@`) and contact-only popovers remain visually unchanged.
- Zero `Localizable.strings` edits, zero third-party deps, all files well within line limits.
