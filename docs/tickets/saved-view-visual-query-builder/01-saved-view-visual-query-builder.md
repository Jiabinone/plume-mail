# Ticket: saved-view-visual-query-builder-01

## Goal
Enhance `SavedViewEditorSheet` with a visual Search 2.0 query builder, 6 one-click starter presets, removable preview chips, and live local match count/sample preview so users can build Saved Views without memorizing raw query syntax.

## Owned Paths
- `apple/Sources/PlumeModels/SavedViewQueryBuilderEngine.swift` (new)
- `apple/Sources/PlumeModels/SavedViewQueryBuilderL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/SavedViewQueryBuilderView.swift` (new)
- `apple/Sources/PlumeApp/Views/SavedViewEditorSheet.swift` (embed builder + removable preview chips + live match preview)
- `apple/Tests/PlumeModelsTests/SavedViewQueryBuilderTests.swift` (new)
- `docs/specs/saved-view-visual-query-builder.md`
- `docs/tickets/saved-view-visual-query-builder/01-saved-view-visual-query-builder.md`

## Implementation Steps
1. **Create `SavedViewQueryBuilderEngine.swift` (`PlumeModels`)**:
   - Define `SavedViewStarterPreset` (6 presets: Unread VIPs, Files & Attachments, Starred Action Items, Updates & Receipts, Recent Unread 7d, Pinned Focus), `SavedViewToggleFilter`, `SavedViewRecencyWindow`, and `SavedViewMatchPreview`.
   - Implement pure bidirectional query mutators (`toggleBooleanFilter`, `applyRecencyWindow`, `detectRecencyWindow`, `appendScopedFilter`, `removeChip`) strictly aligned with `SearchQueryParser` syntax (`is:unread`, `is:starred`, `is:vip`, `is:pinned`, `has:attachment`, `category:updates`, `after:YYYY-MM-DD`, `from:`, `label:`).
   - Implement `evaluateLocalMatches(query:messages:sampleLimit:)` matching all `StructuredSearchQuery` fields against `[MessageSummary]`.
2. **Create `SavedViewQueryBuilderL10n.swift` (`PlumeModels`)**:
   - Provide full EN and ZH-Hans localized strings with format helpers and exposed key sets for parity tests.
3. **Create `SavedViewQueryBuilderView.swift` (`PlumeApp`)**:
   - Render horizontal Starter Presets pills, Visual Filter Toggle chips, Recency segmented pills, compact `from:` / `label:` quick-add row, and Live Local Match Preview banner (match count + up to 2 sample subjects).
   - Follow Plume Atelier tokens (`plumePalette`, `PlumeMetrics`, `PlumeTypography`) and `accessibilityReduceMotion`.
4. **Integrate into `SavedViewEditorSheet.swift`**:
   - Embed `SavedViewQueryBuilderView` above/around the raw query field, wire preset application into `draft`, upgrade `readOnlyPreviewChip` to support one-click `×` removal, and keep total file size well below 600 lines.
5. **Write `SavedViewQueryBuilderTests.swift`**:
   - Cover presets, boolean toggles, recency window round-trip, scoped filter quoting/dedup, chip removal, local match evaluation, and 100% EN/ZH localization parity.

## Acceptance Criteria
- [ ] Clicking any of the 6 presets populates name, icon, color, and valid Search 2.0 query.
- [ ] Toggling visual filter chips, recency window, or clicking `×` on a preview chip updates `draft.query` bidirectionally without corrupting other terms.
- [ ] Live Local Match Preview accurately shows match count and sample subjects from `store.messages` in `--demo` mode.
- [ ] `swift test --package-path apple --disable-xctest --filter SavedViewQueryBuilderTests` passes 100%.
- [ ] `bash scripts/check-file-lines.sh` passes with all files well within line limits.
