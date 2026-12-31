# Ticket `smart-snooze-natural-language-01`: Bilingual Natural-Language Smart Snooze Palette (`H`)

## Goal
Build a keyboard-first, 0ms floating **Bilingual (EN + ZH) Natural-Language Smart Snooze Palette** triggered by `H` or the detail Snooze action, with live parsed timestamp previews, customizable snooze preset hours, batch-selection support, and full EN/ZH localization.

## Spec Reference
- `docs/specs/smart-snooze-natural-language.md`

## Strictly Owned Paths
- `apple/Sources/PlumeModels/SmartSnoozeParser.swift`
- `apple/Sources/PlumeModels/SmartSnoozeConfig.swift`
- `apple/Sources/PlumeModels/SmartSnoozeL10n.swift`
- `apple/Sources/PlumeApp/State/SmartSnoozeController.swift`
- `apple/Sources/PlumeApp/Views/SmartSnoozePaletteView.swift`
- `apple/Sources/PlumeApp/Views/MainSplitView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift`
- `apple/Tests/PlumeModelsTests/SmartSnoozeTests.swift`

## Implementation Checklist
1. **Models & Parser (`PlumeModels`)**:
   - Implement `SmartSnoozeParser.swift` with deterministic EN + ZH natural-language parsing (relative durations, named periods, weekday + time, explicit time/date, past-time rollover).
   - Implement `SmartSnoozeConfig.swift` (`SmartSnoozeSchedulePrefs`, `SmartSnoozePreset`, `UserDefaults` persistence with `--demo` in-memory isolation).
   - Implement `SmartSnoozeL10n.swift` with 100% EN / ZH-Hans parity.
2. **Controller & Floating Palette (`PlumeApp`)**:
   - Implement `SmartSnoozeController.swift` supporting single & batch snooze via existing `store.snoozeMessage`.
   - Implement `SmartSnoozePaletteView.swift` with Plume Atelier styling, live natural-language parsed badge, keyboard navigation (`↑`/`↓`/`↩`/`Esc`), quick presets, and inline collapsible Preset Hours editor.
   - Wire overlay & `H` shortcut in `MainSplitView.swift` (keep ≤ 800 lines).
   - Wire Snooze action in `MessageDetailView+Header.swift` (keep ≤ 800 lines) and add `.fixedSize(horizontal: true, vertical: false)` to the VIP pill to prevent narrow-window wrapping.
3. **Unit Tests (`PlumeModelsTests`)**:
   - Add deterministic tests in `SmartSnoozeTests.swift` covering EN & ZH relative durations, named periods, weekday + time, custom preset hours, past-time rollover, invalid inputs, and EN/ZH L10n parity.

## Acceptance Criteria & Verification
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (all production files ≤ 800 lines, test files ≤ 1000 lines).
- Zero-Hijack UI QA (`--demo` in EN/ZH × Light/Dark, capturing Inbox + Smart Snooze Palette overlay via `peekaboo` + `decision-gate ui-qa`) passes cleanly.
