# Recurring Emails Studio: Responsive Editor Cards, Stop Conditions & Action Footer

## Background & Problem Statement
Auditing `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsStudioSheetView.swift` (570 lines, fixed `780 × 560` two-pane studio, launched from the sidebar Recurring Sends / 周期定时发信 row with 3 seeded demo schedules + run history) reveals concrete horizontal crowding and truncation defects inside the narrow `535pt` editor column (`~475pt` inner card width) and `244pt` sidebar:
1. **Stop conditions row horizontal collision (`limitsAndPreviewCard`)**: Lines 305–315 place `Toggle("Stop after date" / "到达指定日期后停止")`, `DatePicker`, `Spacer`, `Toggle("Limit total sends" / "限制最大发送次数")`, and `Stepper(width: 82)` ALL on ONE `HStack(spacing: 16)` inside `~475pt`. When both conditions are enabled, the combined controls exceed `500pt`, crushing toggle labels and causing control overlap.
2. **Footer action bar congestion (`footerActionBar`)**: Lines 370–393 place `Delete`, `Pause`/`Resume`, `Send Now`, `Spacer`, `validationError`, and `Save Schedule` ALL on ONE `503pt` `HStack` with zero `.lineLimit(1)` or `.fixedSize(horizontal: true, vertical: false)` on any button. The 4 buttons alone consume ~390pt in English, starving validation errors (`"Please provide at least one valid recipient email."`) to unreadable stumps or squeezing button labels.
3. **Cadence & time row crowding (`cadenceCard`)**: Lines 285–300 put `Hour (68)` + `Minute (68)` + `Timezone (120)` + `Spacer` + `Toggle("Enable automatic scheduling" / "启用自动周期调度")` (~185pt) in ONE `HStack(spacing: 12)` (~477pt total), clipping or wrapping the toggle label on the right edge.
4. **Sidebar status pill & delivery history row fragility**:
   - In `scheduleRow` (`244pt` sidebar), the `Active`/`Paused`/`Completed` status capsule lacks `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)`, allowing long schedule titles to squeeze the pill.
   - In `historyCard`, the status capsule (`Enqueued`/`Manual`/`Skipped`) and `Outbox: xxxxxxxx` tag lack `.fixedSize(horizontal: true, vertical: false)` protection, and `headerBar` buttons (`New Schedule`, `Done`) lack `.fixedSize(horizontal: true, vertical: false)`.

## Goals
- Eliminate every horizontal collision and label truncation in `RecurringEmailsStudioSheetView` across `zh-Hans` and `en` (light and dark modes), including when both Stop Conditions (`End Date` + `Max Sends`) and a validation message are active simultaneously.
- Upgrade the editor cards (`composeCard`, `cadenceCard`, `limitsAndPreviewCard`, `historyCard`) to crisp, well-aligned two-row/stacked responsive layouts where pickers, toggles, date/stepper inputs, and badges always have comfortable breathing room.
- Separate `footerActionBar` validation feedback cleanly above or via responsive layout from the primary/secondary action buttons so `Delete`, `Pause/Resume`, `Send Now`, and `Save Schedule` never clip or collide with validation messages.
- Widen the studio cleanly from `780 × 560` to `820 × 590` (matching sibling studio sheets like `ActionItemsHubSheetView`), decompose into clean sibling views (`RecurringEmailsSidebarView.swift`, `RecurringEmailsEditorCardsView.swift`), and back presentation/status/validation logic with unit tests in `PlumeProductivityKitTests`.

## Non-Goals
- Do not change daemon RPC methods (`recurring.list`, `recurring.upsert`, `recurring.preview`, `recurring.run_now`, etc.), recurrence calculation logic, or demo seed fixtures.
- Do not touch `MeetingsAgenda*`, `UnifiedSchedule*`, or `PlumeModels/Models.swift`.

## Detailed Design

### 1. Pure Presentation Model (`PlumeProductivityKit/RecurringEmailsPresentationModel.swift`)
Create a pure, `Sendable` presentation helper `RecurringEmailsPresentationModel`:
- `RecurringScheduleStatusKind`: `.active`, `.paused`, `.completed` — resolves status kind, localized badge text (`RecurringEmailL10n`), and whether `Pause`/`Resume` is enabled.
- `RecurringSidebarSummary`: computes active/paused/completed counts across loaded schedules so the sidebar header can display a crisp status count badge (`N schedules` / `N active`).
- `RecurringFooterState`: resolves ordered secondary actions (`Delete`, `Pause`/`Resume`, `Send Now`) vs primary action (`Save Schedule` / `Saving…`), disabled flags, and optional non-truncated validation banner message.
- `RecurringTimeFormatter`: deterministic UTC offset formatter (`UTC`, `UTC+08:00`, `UTC-05:00`) and run-count progress summary (`Sent X / Y times` vs `Sent X times`).

### 2. Extracted Sidebar (`PlumeProductivityUI/Views/RecurringEmailsSidebarView.swift`)
- Dedicated left pane (`width: 256`) with crisp header (`Schedules` + total/active count pill, `.fixedSize(horizontal: true, vertical: false)`).
- Every `scheduleRow` protects the status badge capsule with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)` while letting the schedule title cleanly truncate at the tail with `.help(sched.title)`.
- Comfortable bottom scroll padding (`PlumeMetrics.space3`).

### 3. Extracted Editor Cards (`PlumeProductivityUI/Views/RecurringEmailsEditorCardsView.swift`)
- **Compose Card**: Responsive `Title` + `Account` row (`Account` picker given clean min/ideal width and `.fixedSize()` label protection) + `To`, `Cc`/`Bcc`, `Subject`, and `Body` fields.
- **Cadence & Time Card**:
  - Row 1: `Repeat` cadence picker + conditional `Day of Week` picker or `Day of Month` stepper (`PlumeFlowLayout` / clean spacing, zero clipping).
  - Row 2: `Hour`, `Minute`, and `Timezone Offset` pickers grouped cleanly on their own row.
  - Row 3 (separated cleanly by `SettingsRowDivider()`): Full-width `Enable automatic scheduling` toggle row with subtle status description so the toggle label never collides with the timezone picker.
- **Stop Conditions & Preview Card**:
  - Splits `Stop after date` (+ `DatePicker`) and `Limit total sends` (+ `Stepper`) into **two dedicated aligned rows** (each `HStack` with label/toggle on the left and control pinned cleanly on the right) so enabling BOTH stop conditions never collides or truncates in EN or ZH!
  - Keeps run-count summary and next-5 preview rows crisply aligned with `.monospacedDigit()`.
- **Delivery History Card**: Protects status pill (`Enqueued` / `Manual` / `Skipped`) and `Outbox: xxxxxxxx` pill with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)` and adds `.help(...)` tooltip for full scheduled timestamp.

### 4. Sheet Shell, Footer & Localization (`RecurringEmailsStudioSheetView.swift` & `RecurringEmailL10n.swift`)
- Widen sheet frame from `780 × 560` to `820 × 590` and reduce `RecurringEmailsStudioSheetView.swift` from 570 lines to ≤ 320 lines.
- Protect `headerBar` `New Schedule` and `Done` buttons with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.
- Upgrade `footerActionBar`: render `validationError` in a dedicated full-width warning strip immediately above the button row whenever present (readable 2-line wrap, zero truncation!), and keep the button row clean with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)` on `Delete`, `Pause`/`Resume`, `Send Now`, and `Save Schedule`.
- Add symmetric EN/ZH key(s) in `PlumeModels/RecurringEmailL10n.swift` (e.g., `"rec.sidebar.count_badge"` EN `"%lld"` / `"rec.field.enabled_hint"` EN `"Runs automatically via local daemon Outbox"` / ZH `"由本地常驻进程按排程自动入队发送"`), preserving all existing keys.

## Verification & Acceptance Criteria
1. `bash scripts/check-file-lines.sh` passes with `RecurringEmailsStudioSheetView.swift` ≤ 340 lines and all new files well under 800 lines.
2. `bash scripts/test-all.sh --swift-only --filter PlumeProductivityKitTests` passes, testing `RecurringEmailsPresentationModel` status resolution (active/paused/completed), sidebar counts, footer action & validation states, UTC offset formatting, and full EN/ZH localization parity in `RecurringEmailL10n`.
3. Zero-Hijack UI verification (`--demo --lang zh-Hans --view unified_inbox`, `--demo --lang en --view unified_inbox`, and dark mode — opening Recurring Sends via background peekaboo AX click on the sidebar row) passes `decision-gate` `ui-qa` with zero label collisions across Cadence, Stop Conditions, Sidebar pills, and Footer buttons.
