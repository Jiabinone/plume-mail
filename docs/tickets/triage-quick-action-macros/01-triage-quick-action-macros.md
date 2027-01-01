# Ticket: Quick Action Macros Studio & One-Click Multi-Step Triage Runner

- **ID**: `triage-quick-action-macros-01`
- **Spec**: `docs/specs/triage-quick-action-macros.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)
- **Blocking Edges**: None (strictly orthogonal to all in-flight and queued tickets)

## Owned Paths
- `apple/Sources/PlumeModels/QuickActionMacroModels.swift`
- `apple/Sources/PlumeModels/QuickActionMacroEngine.swift`
- `apple/Sources/PlumeModels/QuickActionMacroL10n.swift`
- `apple/Sources/PlumeApp/State/AppStore+QuickActionMacros.swift`
- `apple/Sources/PlumeApp/Views/QuickActionMacrosPopoverView.swift`
- `apple/Sources/PlumeApp/Views/QuickActionMacrosStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`
- `apple/Tests/PlumeModelsTests/QuickActionMacrosTests.swift`

## Acceptance Criteria
1. `QuickActionMacroModels.swift` & `QuickActionMacroEngine.swift` implement all 12 step kinds, 4 bilingual curated starter macros, deterministic execution ordering (metadata first, move/hide/trash last), conflict validation, destructive detection, `1...6` step cap, and `UserDefaults` persistence isolated in-memory during `--demo`.
2. `AppStore+QuickActionMacros.swift` uses `NSMapTable<AppStore, QuickActionMacroRuntime>` (zero `AppStore.swift` edits), runs macros idempotently across single or multi-selected messages using existing `AppStore` triage methods (no blind toggle inversions for `star`/`pin`/`applyLabel`), and reports skipped optional labels clearly via toast.
3. `QuickActionMacrosPopoverView.swift` mounts cleanly via a compact bolt icon button in `MessageListView+Toolbar.swift` (~8 lines) with target count badge, step-chain icons, destructive confirmation guard, and Manage Macros CTA.
4. `QuickActionMacrosStudioSheetView.swift` (`680×520`) supports full create/edit/duplicate/delete/reorder/reset with live conflict warnings, ordered-execution preview chips, and dry-run summary.
5. `CommandPaletteView+Items.swift` surfaces saved macros (~18 lines) when messages are selected so users can trigger them straight from `⌘K` without exceeding the 800-line ceiling.
6. `QuickActionMacroL10n.swift` achieves 100% EN / ZH-Hans key and placeholder parity, and `QuickActionMacrosTests.swift` + `swift build --package-path apple` + `bash scripts/check-file-lines.sh` all pass.
