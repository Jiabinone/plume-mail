# Bilingual Natural-Language Smart Snooze Palette (`smart-snooze-natural-language`)

## Problem Statement
Snoozing emails to return at the right time is one of the highest-frequency actions for Inbox Zero power users. Currently, Plume offers only fixed menu options or a basic date picker — requiring mouse clicks and offering no natural-language time entry or customizable default snooze hours. Power users need a **Superhuman-grade, 0ms floating Smart Snooze Palette (`H`)** that understands natural-language expressions in both **English and Simplified Chinese** with live parsed timestamp previews, keyboard navigation, batch-selection support, and customizable preset hours.

## Architecture & Scope

### 1. Deterministic Bilingual Time Parser (`apple/Sources/PlumeModels/SmartSnoozeParser.swift`)
- Zero third-party dependencies; pure Swift `Foundation` (`Calendar`, `DateComponents`) accepting injected `now: Date` and `calendar: Calendar` for 100% deterministic unit testing.
- Supports **English** & **Chinese** expressions:
  - **Relative durations**: `in 30m`, `in 2h`, `in 3d`, `in 1w`, `30m`, `2h`, `3d`, `30分钟后`, `2小时后`, `半小时后`, `3天后`, `1周后`
  - **Named periods** (using user's customizable schedule prefs): `later today`, `tonight`, `tomorrow`, `tomorrow morning`, `tomorrow afternoon`, `tomorrow evening`, `this weekend`, `next week`, `next month`, `稍后`, `今天下午`, `今晚`, `明天`, `明早`, `明天上午`, `明天下午`, `明晚`, `后天`, `本周末`, `下周`, `下周一`, `下个月`
  - **Weekday + optional time**: `mon`, `fri 2pm`, `next tue 9:30`, `thu 14:00`, `周一`, `周五下午3点`, `下周三上午9点半`, `星期四 16:00`
  - **Explicit time or date**: `18:30`, `8pm`, `9:30am`, `晚上8点`, `2026-01-15`, `2026-01-15 09:00` (if time-only has already passed today, rolls cleanly to tomorrow).
- Returns `SmartSnoozeResolution(targetDate: Date, matchedExpression: String, kind: SmartSnoozeMatchKind)` or `nil` if unrecognized or in the past.

### 2. Customizable Schedule Preferences & L10n (`SmartSnoozeConfig.swift`, `SmartSnoozeL10n.swift`)
- `SmartSnoozeSchedulePrefs`: configurable `laterTodayOffsetHours` (default 3h), `morningHour`/`morningMinute` (default 08:30), `afternoonHour`/`afternoonMinute` (default 14:00), `eveningHour`/`eveningMinute` (default 19:00), `weekendHour` (Saturday default 10:00), `nextWeekHour` (Monday default 08:30).
- Persisted via `UserDefaults` with automatic in-memory isolation when `--demo` is active (never mutates user's real preferences in demo/QA runs).
- Generates 6 ranked `SmartSnoozePreset` items (`later_today`, `tonight`, `tomorrow_morning`, `this_weekend`, `next_week`, `next_month`) with live computed timestamps and `1`–`6` quick-select indices.
- `SmartSnoozeL10n.swift`: 100% EN / ZH-Hans parity.

### 3. Controller & Floating Palette UI (`apple/Sources/PlumeApp/`)
- `SmartSnoozeController.swift` (`@Observable` shared controller — zero edits to `AppStore.swift`):
  - Holds `isPresented`, `targetMessages: [MessageSummary]`, `schedulePrefs`, `open(for:)`, `dismiss()`, and `applySnooze(until:store:)` (supports single message & multi-selected batch snooze cleanly via existing `store.snoozeMessage`).
- `SmartSnoozePaletteView.swift`:
  - Plume Atelier 0ms floating modal palette matching `CommandPaletteView` visual polish.
  - Focused input bar with placeholder examples (`"tomorrow 9am" / "明天上午9点" / "in 2h"`) and live parsed timestamp preview pill (highlighted accent confirmation + formatted date/time).
  - Keyboard-first preset list (`↑`/`↓`, `↩` to apply parsed input or selected preset, `1`–`6` when input is empty, `Esc` to dismiss).
  - Inline collapsible **"Preset Hours"** configuration drawer inside the palette footer so users can customize Morning/Evening/Weekend times on the spot.
  - Respects `accessibilityReduceMotion`, light/dark palettes, and EN/ZH localization.
- Entry-point wiring:
  - `MainSplitView.swift`: render `SmartSnoozePaletteView` overlay when `SmartSnoozeController.shared.isPresented`, and route `H` keyboard shortcut to open the Smart Snooze Palette for the active/selected message(s).
  - `MessageDetailView+Header.swift`: route Snooze toolbar action to open `SmartSnoozeController.shared.open(for: [detail.summary])` (and apply `.fixedSize(horizontal: true, vertical: false)` to the VIP badge pill so it never wraps into two lines at 960px window width).

## Non-Goals & Redlines
- Zero third-party Swift dependencies; no Rust schema or RPC changes needed (reuses existing `snooze.set` RPC).
- Production files ≤ 800 lines; test files ≤ 1000 lines.
