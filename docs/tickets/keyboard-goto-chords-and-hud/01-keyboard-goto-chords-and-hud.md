# Ticket: Gmail/Superhuman-Style `G` Two-Key Chord Navigation & Floating HUD

- **ID**: `keyboard-goto-chords-and-hud-01`
- **Spec**: `docs/specs/keyboard-goto-chords-and-hud.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--view unified_inbox"]`

## Owned Paths
- `apple/Sources/PlumeModels/GoToChordModels.swift`
- `apple/Sources/PlumeModels/GoToChordL10n.swift`
- `apple/Sources/PlumeModels/ShortcutsCatalog.swift`
- `apple/Sources/PlumeApp/State/GoToChordController.swift`
- `apple/Sources/PlumeApp/Views/GoToChordHudView.swift`
- `apple/Sources/PlumeApp/Views/MainSplitView.swift`
- `apple/Tests/PlumeModelsTests/GoToChordTests.swift`

## Implementation Checklist
1. **Models & L10n (`PlumeModels`)**:
   - Create `GoToChordModels.swift` with `GoToChordTarget`, `GoToChordBinding`, `GoToChordCatalog` (13 bindings: `i`, `r`, `f`, `z`, `o`, `s`, `c`, `d`, `t`, `a`, `u`, `m`, `,`), and pure-value `GoToChordStateMachine`.
   - Create `GoToChordL10n.swift` with complete EN & Simplified Chinese dictionaries (do not edit `Localization.swift`).
   - Update `ShortcutsCatalog.swift` to include the `G + …` Go-To Chords entry in the Navigation group.
2. **Controller & HUD (`PlumeApp`)**:
   - Create `GoToChordController.swift` (`@MainActor @Observable`) managing armed state, 1.8s auto-timeout task with clean cancellation, modifier-key safety, and `Esc` dismissal.
   - Create `GoToChordHudView.swift` using `PlumeFloatingBar` and `PlumeKeycapBadge` with clickable chord chips, `reduceMotion` compliance, and dark/light `PlumePalette` contrast.
3. **MainSplitView Integration (`MainSplitView.swift`)**:
   - Wire `GoToChordController` into the existing `keyDownMonitor` (only when focus is outside text inputs and no modal overlay is active).
   - Execute navigation (`store.selection = .smart(folder)` or `openSettings()`) and display `GoToChordHudView` in the bottom overlay when `isArmed`.
   - Keep `MainSplitView.swift` well under the 800-line redline.
4. **Tests & Verification**:
   - Add `apple/Tests/PlumeModelsTests/GoToChordTests.swift` verifying unique chord keys, case-insensitive resolution, full state machine transitions, `ShortcutsCatalog` inclusion, and EN/ZH L10n key parity.
   - Run `swift test --package-path apple --filter GoToChordTests`, `bash scripts/check-file-lines.sh`, and Zero-Hijack UI QA on `--view unified_inbox`.
