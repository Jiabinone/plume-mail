# Ticket 01: Quick Action Macros ⌘K Destructive Guard & Dynamic Built-In Locale

- **ID**: `quick-macros-safety-and-locale-01`
- **Spec**: `docs/specs/quick-macros-safety-and-locale.md`
- **Type**: Cleanup / Safety & L10n Polish (`is_cleanup: true`)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)

## Owned Paths
- `apple/Sources/PlumeModels/QuickActionMacroEngine.swift`
- `apple/Sources/PlumeModels/QuickActionMacroL10n.swift`
- `apple/Sources/PlumeApp/Views/QuickActionMacrosPopoverView.swift`
- `apple/Sources/PlumeApp/Views/QuickActionMacrosStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView.swift`
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`
- `apple/Tests/PlumeModelsTests/QuickActionMacrosTests.swift`

## Must NOT Touch
- `apple/Sources/PlumeApp/PlumeApp.swift` (in-flight)
- `apple/Sources/PlumeApp/Views/MainSplitView.swift`
- `apple/Sources/PlumeApp/State/AppStore.swift`
- Any file owned by `scheduled-detail-preview-and-card-wrap-01`.

## Implementation Steps
1. In `QuickActionMacroEngine.swift`:
   - Add `builtInNameKeys: [String: String]` mapping the 4 built-in IDs (`builtin.bill_filed`, `builtin.handle_tomorrow`, `builtin.delegate_track`, `builtin.silence_noise`) to their `macro.builtin.*` L10n keys.
   - Add `public static func localizedName(for macro: QuickActionMacro, localeCode: String) -> String` (resolves to localized string only when `macro.isBuiltIn` and `macro.name` matches either the EN or ZH-Hans canonical name; otherwise returns `macro.name`).
   - Add `public static func requiresPaletteConfirmation(macro: QuickActionMacro, targetCount: Int) -> Bool`.
2. In `QuickActionMacroL10n.swift`, add matched EN & ZH-Hans keys:
   - `macro.palette.confirm_title`: `"Confirm Destructive Macro"` / `"确认执行含删除步骤的宏"`
   - `macro.palette.confirm_message`: `"Run \"%@\" on %lld message(s)? Items will be moved to Trash."` / `"确定对 %lld 封邮件执行“%@”吗？相关邮件将移至废纸篓。"` (Verify exact placeholder order matches! Use `"Run \"%@\" on %lld message(s)?"` and `"确定将“%@”应用于 %lld 封邮件？相关邮件将移至废纸篓。"` so `%@` then `%lld` match identically and satisfy the existing `localizationParity()` test!)
   - `macro.palette.confirm_action`: `"Run & Trash"` / `"确认移至废纸篓"`
   - `macro.palette.confirm_cancel`: `"Cancel"` / `"取消"`
3. Update `Text(macro.name)` in `QuickActionMacrosPopoverView.swift` and `QuickActionMacrosStudioSheetView.swift` to use `QuickActionMacroEngine.localizedName(for: macro, localeCode: localeCode)`.
4. In `CommandPaletteView.swift`:
   - Add `struct PaletteConfirmation` (`title`, `message`, `confirmLabel`, `cancelLabel`, `action: @MainActor () -> Void`) and optional `confirmAction: PaletteConfirmation? = nil` field on `PaletteItem`.
   - Add `@State private var pendingConfirmation: PaletteConfirmation? = nil`.
   - Intercept item execution (both click and `executeSelected`): if `target.confirmAction != nil`, set `pendingConfirmation` without closing the palette.
   - Render a clean destructive inline confirmation card using `PlumePalette` tokens (`accentDanger` / `accentDangerSoft`, `PlumeTypography`, `PlumeKeycapBadge` for `⏎` and `Esc`).
   - Update `.onKeyPress(.return)` to confirm when `pendingConfirmation != nil`, and `.onKeyPress(.escape)` to dismiss `pendingConfirmation` first before closing the palette. Also clear `pendingConfirmation` if `query` changes.
5. In `CommandPaletteView+Items.swift`:
   - Resolve macro `displayName = QuickActionMacroEngine.localizedName(for: macro, localeCode: localeCode)` for title and include both `displayName` and `macro.name` in `searchKeywords`.
   - Attach `confirmAction` when `QuickActionMacroEngine.requiresPaletteConfirmation(macro: macro, targetCount: selectedTargets.count)` is true.
6. Extend `QuickActionMacrosTests.swift` with unit tests for dynamic built-in localization, custom-renamed built-in preservation, non-built-in macros, and `requiresPaletteConfirmation(macro:targetCount:)`.

## Acceptance Criteria
- [ ] All 4 built-in starter macros dynamically render in EN or ZH-Hans across the Popover, Studio Sheet, and ⌘K Command Palette when app language changes.
- [ ] Renaming a built-in macro preserves the custom name across language switches.
- [ ] Triggering a destructive macro from ⌘K opens an inline confirmation card without closing the palette; `Esc` cancels back to the palette, `Enter` or clicking Confirm closes the palette and runs the macro.
- [ ] Non-destructive macros still execute immediately in 0ms from ⌘K.
- [ ] `QuickActionMacroL10n` passes 100% EN/ZH key and placeholder-order parity.
- [ ] All modified files pass `bash scripts/check-file-lines.sh` and compile cleanly.
