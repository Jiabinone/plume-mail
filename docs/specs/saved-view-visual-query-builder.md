# Saved View Visual Query Builder & Starter Presets

## Problem Statement

Plume Mail supports custom Saved Views (Smart Searches) pinned in the sidebar and powered by Search 2.0 structured queries (`is:unread`, `is:vip`, `is:starred`, `has:attachment`, `from:`, `label:`, `category:`, `after:YYYY-MM-DD`). Today, `SavedViewEditorSheet` requires users to manually type raw query operators into a monospace text field and only displays a read-only preview of parsed chips. Most users do not memorize query syntax, cannot click a chip to remove a filter, have no one-click starter templates, and cannot tell whether their query actually matches any emails before saving.

## Solution

Upgrade `SavedViewEditorSheet` with a pure-Swift, zero-dependency **Visual Query Builder, Starter Presets & Live Local Match Preview**:

1. **Starter Presets Strip (`SavedViewPreset`)**:
   - 6 high-frequency one-click presets localized in EN & ZH-Hans:
     - **Unread VIPs** (`is:unread is:vip`, icon `crown.fill`, color `amber`)
     - **Files & Attachments** (`has:attachment`, icon `paperclip`, color `blue`)
     - **Starred Action Items** (`is:starred`, icon `star.fill`, color `amber`)
     - **Updates & Receipts** (`category:updates`, icon `doc.text.fill`, color `teal`)
     - **Recent Unread (7d)** (`is:unread after:<7d-ago>`, icon `clock.badge.exclamationmark`, color `indigo`)
     - **Pinned Focus** (`is:pinned`, icon `pin.fill`, color `purple`)
   - Clicking a preset populates the view's name (when blank or matching another preset), icon, color tint, and structured query immediately.
2. **Interactive Visual Filter Builder (Bidirectional with `draft.query`)**:
   - **Quick Toggle Chips**: One-click toggles for `is:unread`, `is:starred`, `is:vip`, `has:attachment`, and `is:pinned` that add/remove the exact token in `draft.query` while preserving unrelated tokens and free-text keywords.
   - **Recency Window Selector**: Segmented pills (`Any time` / `Last 7d` / `Last 30d`) that cleanly inject or clear `after:YYYY-MM-DD` (computed deterministically from a reference `Date`).
   - **Quick Sender / Label Append**: Compact inline field + `+` action to append `from:<sender>` or `label:<name>` (automatically quoting values containing spaces).
   - **Removable Preview Chips**: Each parsed chip in the live preview gains a crisp `×` button to remove that exact filter from `draft.query`.
3. **Live Local Match Preview (`SavedViewQueryBuilderEngine.evaluateMatches`)**:
   - Deterministically evaluates `StructuredSearchQuery` against the currently loaded in-memory messages (`store.messages`) in <1ms, displaying a live pill ("Matches N loaded messages" + up to 2 matching subject previews, or a helpful zero-match hint) so users get instant visual feedback before clicking Save.

## Implementation Decisions

- **Pure-Swift Engine (`apple/Sources/PlumeModels/SavedViewQueryBuilderEngine.swift`)**:
  - `SavedViewStarterPreset`: deterministic catalog of 6 presets with `query(referenceDate:)` computing `after:YYYY-MM-DD` in UTC via `Calendar(identifier: .gregorian)`.
  - `SavedViewRecencyWindow`: `.any`, `.last7Days`, `.last30Days` with bidirectional detection and canonical `after:YYYY-MM-DD` mutation.
  - `SavedViewQueryBuilderEngine`:
    - `toggleBooleanFilter(_ kind: ToggleFilterKind, in rawQuery: String) -> String`
    - `applyRecencyWindow(_ window: SavedViewRecencyWindow, in rawQuery: String, referenceDate: Date) -> String`
    - `appendScopedFilter(prefix: String, value: String, to rawQuery: String) -> String` (quotes values with whitespace, deduplicates case-insensitively)
    - `removeChip(_ chip: SearchFilterChip, from rawQuery: String) -> String`
    - `evaluateLocalMatches(query: StructuredSearchQuery, messages: [MessageSummary], sampleLimit: Int = 2) -> SavedViewMatchPreview` (evaluates `from`, `to`, `hasAttachment`, `isRead`, `isStarred`, `isVip`, `isPinned`, `isMuted`, `category`, `labels`, `afterTs`, `beforeTs`, `account`, and case-insensitive `textTerms` against subject/snippet/from).
- **Bilingual Localization (`apple/Sources/PlumeModels/SavedViewQueryBuilderL10n.swift`)**:
  - Self-contained EN (`en`) and Simplified Chinese (`zh-Hans`) dictionary with 100% key and format-placeholder parity verified by unit test.
- **SwiftUI View (`apple/Sources/PlumeApp/Views/SavedViewQueryBuilderView.swift`)**:
  - Styled with Plume Atelier tokens (`plumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumeFlowLayout`), supporting Light/Dark modes and `accessibilityReduceMotion`.
  - Embedded cleanly inside `SavedViewEditorSheet.swift` (adjust sheet width from `404` to `468` and wrap content in `ScrollView` so all controls stay unclipped at standard macOS heights).
- **Demo Mode Compatibility**: Works immediately in `--demo --view unified_inbox` whenever opening "+ New Smart View" or editing an existing saved view from the sidebar, with live local match counts against seeded demo messages.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/SavedViewQueryBuilderTests.swift`)**:
  - Preset generation (including deterministic `after:YYYY-MM-DD` calculation for `Recent Unread (7d)`).
  - Toggle boolean filters on/off without clobbering existing `from:` or text keywords.
  - Recency window switching (`any -> 7d -> 30d -> any`) and detection.
  - Appending `from:` / `label:` with whitespace quoting and case-insensitive deduplication.
  - Removing individual `SearchFilterChip` items from raw queries.
  - `evaluateLocalMatches` accuracy across unread, VIP, starred, attachment, sender, label, date range, and text terms.
  - 100% EN/ZH key and format-placeholder parity for `SavedViewQueryBuilderL10n`.
- **Verification**: `swift test --package-path apple --disable-xctest --filter SavedViewQueryBuilderTests` and `bash scripts/check-file-lines.sh`.

## Out of Scope

- Adding new Rust FTS5 query operators (strictly targets the exact Search 2.0 operators already supported by `SearchQueryParser` and `plume-daemon`).
- Modifying `SidebarView.swift` or `MessageListView.swift`.
