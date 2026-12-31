# Ticket 01: Natural-Language Smart Send Later & Off-Hours Guard (`compose-smart-send-later-01`)

## Objective
Replace the cramped inline `DatePicker` and minimal `scheduleMenu` in `ComposeWindowView+Toolbar.swift` with a refined, bilingual (EN + ZH-Hans) Natural-Language **Smart Send Later** popover powered by `SmartSnoozeParser`, featuring dynamic quick presets, live countdown preview, and an off-hours/weekend guard with 1-click shift to next workday 9:00 AM.

## Owned Paths (Strict Scope)
- `apple/Sources/PlumeModels/SmartSendLaterModels.swift` (new)
- `apple/Sources/PlumeModels/SmartSendLaterL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/SmartSendLaterPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (edit — ensure `showSchedulePicker` / `scheduleDate` state works cleanly with popover)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit — remove inline `DatePicker` block, wire `scheduleButton` to `.popover(isPresented: $showSchedulePicker)` presenting `SmartSendLaterPopoverView`)
- `apple/Tests/PlumeModelsTests/SmartSendLaterTests.swift` (new)

## Implementation Checklist
1. **Domain Logic (`SmartSendLaterModels.swift`)**:
   - Define `SmartSendLaterPreset`, `SmartSendLaterResolution`, and `SmartSendLaterPlanner`.
   - Reuse `SmartSnoozeParser.parse(_:now:calendar:)` (read-only) for bilingual natural-language parsing.
   - Enforce minimum 2-minute future lead time.
   - Detect off-hours (`hour >= 22 || hour < 7`) and weekends (`Sat`/`Sun`), and compute `nextWorkdayMorning(after:calendar:)` (Mon–Fri 09:00).
   - Implement `presets(now:calendar:)` and EN/ZH `formatRelativeCountdown(from:to:localeCode:)`.
2. **Bilingual Localization (`SmartSendLaterL10n.swift`)**:
   - Self-contained `enTable` and `zhHansTable` with `l(_:localeCode:)` and `lf(_:localeCode:_:)` helpers.
   - Cover title, input placeholder, examples, preset titles, off-hours/weekend nudge, shift button, custom date disclosure, validation error, and confirm CTA.
3. **Popover UI (`SmartSendLaterPopoverView.swift`)**:
   - Atelier-styled popover (`width: 340`) using `PlumeMetrics`, `plumePalette`, and `PlumeMotion` (respecting `accessibilityReduceMotion`).
   - Natural-language text field with live resolved date + timezone + relative countdown badge.
   - Non-blocking amber off-hours/weekend warning banner with 1-click "Shift to Next Workday 9:00".
   - 4 clickable dynamic preset rows.
   - Expandable custom `DatePicker` fallback + confirm "Schedule Send" button.
4. **Compose Toolbar Integration (`ComposeWindowView+Toolbar.swift` & `ComposeWindowView.swift`)**:
   - Remove the inline `if showSchedulePicker { DatePicker ... }` block from `footerToolbar`.
   - Replace `scheduleMenu` with a crisp `scheduleButton` opening `SmartSendLaterPopoverView` via `.popover`.
   - On schedule confirm, dismiss popover and call `await performSend(sendAt: targetDate)`.
5. **Unit Tests (`SmartSendLaterTests.swift`)**:
   - Test EN/ZH NL parsing, past/<2min rejection, off-hours & weekend detection, next-workday shifting across Fri/Sat/Sun/weekday nights, preset generation, relative countdown formatting, and `Set(SmartSendLaterL10n.enTable.keys) == Set(SmartSendLaterL10n.zhHansTable.keys)`.

## Acceptance Criteria
- `swift test --package-path apple --disable-xctest` passes with new `SmartSendLaterTests`.
- `bash scripts/check-file-lines.sh` passes (all files ≤ 800 lines).
- In `--demo` mode, opening Compose (`⌘N`) and clicking Schedule displays the Smart Send Later popover; typing `"tomorrow 9am"` or `"下周一上午9点"` previews the exact local time and schedules into Outbox cleanly.
- Zero third-party Swift dependencies added.
