# Spec: Natural-Language Smart Send Later & Off-Hours Guard in Compose (`compose-smart-send-later`)

## 1. Problem & Product Goal
Currently, scheduling an email in `ComposeWindowView+Toolbar.swift` offers only two static menu items (`In 1 hour`, `Tomorrow 9 AM`) and a cramped inline `DatePicker` that squeezes the compose footer toolbar. Heavy email users frequently schedule messages using natural expressions (*"tomorrow 8:30am"*, *"next Monday 9am"*, *"2小时后"*, *"下周一上午9点"*) and want a subtle safeguard against accidentally scheduling work emails at 2:00 AM or on Sunday morning. Plume already ships a zero-dependency bilingual `SmartSnoozeParser` in `PlumeModels`; by reusing it inside a dedicated Compose **Smart Send Later** popover with an off-hours guard, we dramatically elevate the compose workflow with minimal code.

## 2. Core User Experience
1. **Unified Schedule Trigger (`ComposeWindowView+Toolbar.swift`)**:
   - Removes the cramped inline `DatePicker` + confirm button from the footer bar.
   - Replaces `scheduleMenu` with a clean Atelier `Schedule` button (`calendar.badge.clock`) that opens `SmartSendLaterPopoverView` via `.popover(isPresented: $showSchedulePicker, arrowEdge: .top)`.
2. **Smart Send Later Popover (`SmartSendLaterPopoverView.swift`)**:
   - **Natural-Language Input Field**: Auto-focused text field accepting EN & ZH-Hans expressions (e.g., `tomorrow 9am`, `in 2 hours`, `next Monday 8:30am`, `明天上午9点`, `2小时后`, `下周一上午9点`).
   - **Live Parsed Preview Card**: As the user types, displays the resolved local date/time + timezone abbreviation (e.g., `Mon, Jan 4 · 09:00 CST`) + relative countdown (`in 18h 30m` / `18 小时 30 分钟后`). Shows a clear inline validation hint if the expression cannot be parsed or resolves to less than 2 minutes in the future.
   - **Off-Hours / Weekend Guard Pill**: If the resolved or custom-picked time falls during late-night hours (`22:00–06:59` local time) or a weekend (Saturday/Sunday), displays a non-blocking amber nudge ("Outside typical work hours") with a 1-click **"Shift to Next Workday 9:00"** button.
   - **Smart Quick Presets**: 4 dynamic, context-aware presets computed relative to `now`:
     1. *Later Today* (+2 hours, or 14:00 / 18:00 depending on current hour)
     2. *Tomorrow Morning* (next day 09:00)
     3. *Tomorrow Afternoon* (next day 14:00)
     4. *Next Workday Morning* (next Monday 09:00 if Fri–Sun, else next weekday 09:00)
     Clicking a preset immediately schedules the email via `onSchedule(date)`.
   - **Custom Date & Time Disclosure**: Collapsible graphical/compact `DatePicker` (`in: minScheduleDate...`) for exact manual selection when needed.
   - **Primary CTA**: `"Schedule Send"` button (also triggered by pressing `Return` when NL input resolves validly) invokes the existing `performSend(sendAt: targetDate)` outbox pipeline and closes the popover.

## 3. Domain Logic (`PlumeModels/SmartSendLaterModels.swift`)
- `SmartSendLaterPreset`: `{ id, titleKey, subtitleDate: Date, systemImage: String }`
- `SmartSendLaterResolution`: `{ targetDate: Date, isOffHours: Bool, isWeekend: Bool, suggestedWorkdayDate: Date? }`
- `SmartSendLaterPlanner`:
  - `minimumLeadTimeSeconds: TimeInterval = 120` (2 minutes minimum future buffer)
  - `parse(_ rawInput: String, now: Date, calendar: Calendar) -> SmartSendLaterResolution?`: delegates to `SmartSnoozeParser.parse(_:now:calendar:)`, enforces `targetDate >= now + 120s`, and attaches off-hours/weekend analysis.
  - `evaluate(_ date: Date, now: Date, calendar: Calendar) -> SmartSendLaterResolution?`: validates future lead time and computes `isOffHours` (`hour >= 22 || hour < 7`), `isWeekend` (`weekday == 1 || weekday == 7`), and `suggestedWorkdayDate` (next Mon–Fri at 09:00 strictly after `now`).
  - `presets(now: Date, calendar: Calendar) -> [SmartSendLaterPreset]`: deterministic 4-preset generator.
  - `formatRelativeCountdown(from now: Date, to target: Date, localeCode: String) -> String`: clean EN/ZH relative duration (`in 2h 15m` / `2 小时 15 分钟后`, `in 3d 4h` / `3 天 4 小时后`).

## 4. Localization & Redlines
- Self-contained `SmartSendLaterL10n` enum in `PlumeModels` with 100% EN / ZH-Hans key parity.
- Zero third-party Swift dependencies; reuses `SmartSnoozeParser` read-only without modifying any snooze files.
- `ComposeWindowView+Toolbar.swift` actually gets **shorter** (~495 lines, well below 800).

## 5. Verification
- Swift unit tests in `SmartSendLaterTests.swift`:
  - EN & ZH natural-language parsing via `SmartSendLaterPlanner.parse`
  - Rejecting past / < 2-minute timestamps
  - Off-hours detection (`23:30`, `05:15` = true; `09:00`, `17:30` = false)
  - Weekend detection & next-workday 09:00 shifting (Friday night -> Monday 09:00, Saturday -> Monday 09:00, Tuesday 23:00 -> Wednesday 09:00)
  - Deterministic 4-preset generation
  - Relative countdown formatting in EN & ZH
  - EN/ZH localization parity check
- Compile verification + Zero-Hijack visual verification in `--demo` mode.
