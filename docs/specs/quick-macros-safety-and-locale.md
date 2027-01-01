# Quick Action Macros: ⌘K Destructive Safety Guard & Dynamic Built-In Locale

## 1. Context & Problem
After shipping `triage-quick-action-macros-01` (`0fac15e`), two concrete UX/correctness polish items remain in the cleanup queue:
1. **[35] Destructive safety in ⌘K**: Running a macro containing a `.moveToTrash` step from the toolbar popover requires confirmation, whereas triggering the same macro directly from Command Palette (`⌘K`) executes immediately.
2. **[36] Dynamic built-in macro localization**: `QuickActionMacroStore` materializes built-in starter macro names (`builtin.bill_filed`, `builtin.handle_tomorrow`, `builtin.delegate_track`, `builtin.silence_noise`) using the locale at initialization time. Switching the app language dynamically at runtime leaves already-loaded starter macro names stuck in the old language.

## 2. Goals
- Resolve built-in starter macro display names dynamically for the active `localeCode` via a pure helper, while preserving any custom name explicitly saved by the user.
- Update all three macro display surfaces (`QuickActionMacrosPopoverView`, `QuickActionMacrosStudioSheetView`, and `CommandPaletteView+Items`) to show the dynamically localized name, and include both raw and localized names in ⌘K search keywords.
- Require an explicit, keyboard-accessible inline confirmation inside `CommandPaletteView` before executing any destructive macro (`macro.hasDestructiveStep == true`) on selected messages:
  - Selecting/pressing Enter on a destructive macro item keeps the palette open and shows a compact inline confirmation bar with macro name, target count, Cancel (`Esc`), and Confirm Trash (`Enter`).
  - Pressing `Esc` cancels confirmation first (returning to the command list) rather than closing the whole palette.
  - Confirming closes the palette (0ms `PlumeMotion.keyboard`) and executes `store.runQuickMacro(macro, on: selectedTargets)`.
  - Non-destructive macros keep instant 0ms execute-and-close behavior.

## 3. Non-Goals
- Do not change `QuickActionMacroStore` persistence schema or `UserDefaults` keys.
- Do not modify `AppStore.swift`, `MainSplitView.swift`, or `PlumeApp.swift`.
- Do not change execution semantics of destructive steps once confirmed.

## 4. Architecture & File Plan
- **`apple/Sources/PlumeModels/QuickActionMacroEngine.swift`** (currently 294 lines)
  - Add static map of built-in macro IDs (`builtin.bill_filed`, `builtin.handle_tomorrow`, `builtin.delegate_track`, `builtin.silence_noise`) to their `QuickActionMacroL10n` key (`macro.builtin.*`).
  - Add `public static func localizedName(for macro: QuickActionMacro, localeCode: String) -> String`:
    - If `macro.isBuiltIn` and `macro.id` maps to a built-in key AND `macro.name` equals either the EN or ZH-Hans canonical string for that key (trimmed), return `QuickActionMacroL10n.string(key, localeCode: localeCode)`.
    - Otherwise return `macro.name` verbatim (preserving user-customized names and non-built-in macros).
  - Add `public static func requiresPaletteConfirmation(macro: QuickActionMacro, targetCount: Int) -> Bool` returning `macro.hasDestructiveStep && targetCount > 0`.
- **`apple/Sources/PlumeModels/QuickActionMacroL10n.swift`** (currently 214 lines)
  - Add matching EN & ZH-Hans keys:
    - `macro.palette.confirm_title`
    - `macro.palette.confirm_message` (`%lld` target count + `%@` macro name — keep exact same placeholder order in both tables!)
    - `macro.palette.confirm_action`
    - `macro.palette.confirm_cancel`
- **`apple/Sources/PlumeApp/Views/QuickActionMacrosPopoverView.swift`** (currently 355 lines)
  - Replace `Text(macro.name)` display site with `QuickActionMacroEngine.localizedName(for: macro, localeCode: localeCode)`.
- **`apple/Sources/PlumeApp/Views/QuickActionMacrosStudioSheetView.swift`** (currently 655 lines)
  - Replace `Text(macro.name)` display site with `QuickActionMacroEngine.localizedName(for: macro, localeCode: localeCode)`.
- **`apple/Sources/PlumeApp/Views/CommandPaletteView.swift`** (currently 491 lines)
  - Add optional `let confirmAction: PaletteConfirmation?` (containing `title`, `message`, `confirmLabel`, `cancelLabel`, `onConfirm: @MainActor () -> Void`) or `keepsPaletteOpen` hook on `PaletteItem`.
  - Add `@State private var pendingConfirmation: PaletteConfirmation? = nil`.
  - When invoking a `PaletteItem` that carries `confirmAction`, store `pendingConfirmation` without closing the palette.
  - Render a compact `paletteConfirmationBar` above the list/footer (or replacing the results area smoothly with zero animation under `PlumeMotion.keyboard`) showing warning icon, title, message, Cancel (`Esc`), and destructive Confirm (`Enter`) button.
  - Update `.onKeyPress(.return)` to trigger `confirmPendingAction()` when `pendingConfirmation != nil`, and `.onKeyPress(.escape)` to clear `pendingConfirmation` first before closing the palette.
- **`apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift`** (currently 707 lines)
  - Use `displayName = QuickActionMacroEngine.localizedName(for: macro, localeCode: localeCode)` for title and include both `displayName` and `macro.name` in `searchKeywords`.
  - Populate `confirmAction` on macro `PaletteItem` when `QuickActionMacroEngine.requiresPaletteConfirmation(macro: macro, targetCount: selectedTargets.count)` is true.
- **`apple/Tests/PlumeModelsTests/QuickActionMacrosTests.swift`** (currently 228 lines)
  - Add unit tests for:
    - Dynamic EN <-> ZH-Hans resolution across all 4 built-in starter macros.
    - Custom-renamed built-in macro preserving user title across locale switches.
    - Custom non-built-in macro always returning `macro.name`.
    - `requiresPaletteConfirmation(macro:targetCount:)` true only for destructive macros with > 0 targets.
    - Existing `localizationParity()` test automatically covers the 4 new `macro.palette.confirm_*` keys.

## 5. Verification Plan
- `bash scripts/check-file-lines.sh` passes (all modified files stay ≤ 800 lines; test file ≤ 1,000 lines).
- `swift test --package-path apple --disable-xctest --filter QuickActionMacros` passes.
- Incremental macOS build check succeeds with zero errors.
- Visual/interactive check under `--demo --view unified_inbox` verifies dynamic EN/ZH starter macro names and ⌘K destructive inline confirmation flow.
