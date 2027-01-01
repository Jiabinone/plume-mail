# Compose Autocomplete Merged Scroll Container

## Context & Problem
In `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`, typing a recipient prefix without `@` that matches both contact groups and individual contacts currently renders two separate stacked `PlumeGlassCard` popovers (`ComposeGroupAutocompletePopoverView` and `ContactAutocompletePopoverView`). When both lists are populated, the dual-card stack has:
- Duplicate floating shadows, borders, and redundant footer keycap hint bars;
- Uncapped combined vertical height that can overflow compact compose windows;
- No scroll-to-highlighted behavior when navigating across groups into contacts via `↑`/`↓`.

This cleanup ticket digests `CLOSING_CLEANUP_QUEUE` item `[19]` from `contact-groups-compose-expand-01` by wrapping both sections inside a single Atelier `PlumeGlassCard` with a capped-height `ScrollViewReader` + vertical `ScrollView` and one shared footer hint bar.

## Goals
1. When **both** `groups` and `suggestions` are non-empty, render a single `ComposeAutocompleteMergedPopoverView` floating card (width `400pt`, max scroll-body height `320pt`) containing:
   - The Groups section (`ComposeGroupAutocompletePopoverView` with `showsChrome: false`),
   - A crisp hairline `palette.borderSubtle` divider,
   - The Contacts section (`ContactAutocompletePopoverView` with `showsChrome: false`),
   - A single shared footer keycap hint row (`↑↓` / `↩ / Tab` / `Esc`) at the bottom, reusing existing `ComposeProductivityL10n` keys.
2. When **only** groups match (e.g., `@` prefix) or **only** contacts match, preserve the existing standalone `ComposeGroupAutocompletePopoverView` / `ContactAutocompletePopoverView` rendering identically (`showsChrome: true` default).
3. Track keyboard navigation (`highlightedIndex`) with `ScrollViewReader` so arrow-key traversal automatically scrolls the active group or contact row into view (`anchor: .center` or minimal scroll).
4. Extract a tiny pure-Swift helper `ComposeAutocompleteMergedLayout` (`Sendable`) defining canonical constants (`mergedWidth`, `maxScrollHeight`, `groupRowID`, `contactRowID`, `targetScrollID(highlightedIndex:groupCount:contactCount:)`, `clampHighlightedIndex(_:groupCount:contactCount:)`) and cover it with focused unit tests.

## Non-Goals
- Do not modify `en.lproj/Localizable.strings` or `zh-Hans.lproj/Localizable.strings` (reuse existing `ContactGroupsL10n` and `ComposeProductivityL10n` keys).
- Do not change group expansion (`ContactGroupExpander`), BCC routing semantics, pin toggle behavior, or prefix matching rules.
- Do not introduce any third-party Swift packages.

## Design
### Minimal Opt-In Chrome Parameter
- Add `var showsChrome: Bool = true` to both `ComposeGroupAutocompletePopoverView` and `ContactAutocompletePopoverView`.
  - When `showsChrome == true`: identical to current output (`PlumeGlassCard` + elevated background + fixed frame width + `footerHintRow`).
  - When `showsChrome == false`: renders only the section header + row list (`VStack(alignment: .leading, spacing: 4)`), with `.id(...)` anchors attached to each row using `ComposeAutocompleteMergedLayout.groupRowID(_:)` / `contactRowID(_:)`.
- Zero call-site breakage for any existing standalone usage.

### Merged Popover (`ComposeAutocompleteMergedPopoverView.swift`)
- Renders one `PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6), elevation: .floating)` with `palette.surfaceCardElevated` backing and fixed width `ComposeAutocompleteMergedLayout.mergedWidth` (`400pt`).
- Inside: `ScrollViewReader { proxy in ScrollView(.vertical) { VStack(alignment: .leading, spacing: 6) { groupsSection; Divider(); contactsSection } } .frame(maxHeight: ComposeAutocompleteMergedLayout.maxScrollHeight) .scrollIndicators(.automatic) }` followed by a single shared `footerHintRow`.
- Uses `onChange(of: highlightedIndex)` with `PlumeMotion.keyboard` (no spring lag during rapid arrow-key navigation) to scroll the active row ID into view.

### `ComposeWindowView+Header.swift`
- Replace the dual stacked `VStack` overlay branch when `!groups.isEmpty && !suggestions.isEmpty` with `ComposeAutocompleteMergedPopoverView(...)`, keeping the existing single-section branches unchanged.

### File Size Compliance
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`: 630 lines (limit 800).
- `apple/Sources/PlumeApp/Views/ComposeGroupAutocompletePopoverView.swift`: 399 -> ~420 lines (limit 800).
- `apple/Sources/PlumeApp/Views/ContactAutocompletePopoverView.swift`: 198 -> ~215 lines (limit 800).
- `apple/Sources/PlumeApp/Views/ComposeAutocompleteMergedPopoverView.swift`: new file, ~140 lines (limit 800).
- `apple/Tests/PlumeAppTests/ComposeAutocompleteMergedLayoutTests.swift`: new file, ~90 lines (limit 1,000).

## Verification Plan
- `bash scripts/check-file-lines.sh`
- `swift build --package-path apple`
- Visual check (post-merge / main coordinator): launch `--demo --view unified_inbox`, open Compose window, type a prefix matching both a group and contact (e.g. `p` or `i`) in Light/Dark and EN/ZH-Hans to verify single floating card, capped scroll height, clean hairline separator, single footer hint bar, and keyboard highlight visibility.
