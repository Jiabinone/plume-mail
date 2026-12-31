# Inbox Zero Speed-Triage Deck (`inbox-triage-sprint-deck`)

## Problem Statement

Heavy email users frequently accumulate 15–40 unread or needs-reply messages across multiple accounts. Processing them in a traditional three-pane inbox list + detail layout causes visual clutter, decision fatigue, and frequent mouse/keyboard context switching. While Plume Mail already provides Split Inbox 2.0, 25-step Triage Undo, and Smart Snooze, it lacks a dedicated single-card **Speed-Triage Sprint** mode that lets users fly through their inbox one decision at a time with instant keyboard ergonomics and pace feedback.

## Solution

Introduce a distraction-free, keyboard-first **Inbox Zero Speed-Triage Deck** (`TriageSprintSheetView`) backed by a pure-Swift deterministic state machine (`TriageSprintEngine`) and 100%-parity bilingual strings (`TriageSprintL10n`).

### Key Capabilities
1. **Scoped Sprint Queue**: Launches with a clean scope selector (**Unread** / **Needs Reply** / **Recent Inbox**), automatically prioritizing unread and VIP/needs-reply messages first while gracefully falling back to recent inbox messages in `--demo` mode or when Unread is already zero.
2. **Single-Card Focus Deck**: Displays one message at a time with sender avatar/name, account badge, relative timestamp, category/VIP/OTP/attachment badges, subject, and clean preview body (fetching full plain-text/sanitized snippet lazily when available) alongside a live progress bar (`3 / 12`) and elapsed session timer (`4.2s / email`).
3. **Single-Key Tactile Triage Actions**:
   - `E` — **Archive** & advance
   - `D` — **Delete** & advance
   - `S` — **Toggle Star** (with visual confirmation)
   - `U` — **Mark Read** & advance
   - `H` — **Quick Snooze** (1h / Tomorrow 9:00 AM / Next Monday 9:00 AM inline picker) & advance
   - `R` — **Open Reply** (exits sprint directly into compose reply for the current message)
   - `Space` / `→` — **Skip** to next card
   - `Z` — **Undo** last sprint step (restores card to the front of the deck and triggers `store.undoLastTriage()` when applicable)
   - `Esc` — Exit sprint cleanly
4. **Inbox Zero Sprint Summary**: Upon clearing the deck (or clicking Finish), renders a crisp session scorecard showing total processed, archived, marked read, snoozed, deleted, starred, total duration, and average seconds per email, with a one-click Restart / Done action.
5. **Discoverable Entry Points**:
   - Compact **Sprint** quick-launch button in the Sidebar Focus header (`SidebarView.swift`).
   - Command Palette (`⌘K`) action **Start Inbox Zero Sprint** (`CommandPaletteView+Items.swift`).
   - Global shortcut `⇧⌘T` wired in `MainSplitView.swift` (via `Notification.Name.plumeOpenTriageSprint`).

## Implementation Decisions

- **Pure-Swift Engine (`PlumeModels`)**:
  - `TriageSprintEngine.swift`: `TriageSprintScope` (`unread`, `needsReply`, `recent`), `TriageSprintAction` (`archive`, `delete`, `markRead`, `snooze`, `skip`), `TriageSprintSession` value-type state machine with `buildQueue(from:scope:vipAddresses:)`, `apply(_:at:)`, `undo()`, `summary(at:)`, and deterministic pace formatting (`formatPace(seconds:)`).
  - `TriageSprintL10n.swift`: Self-contained EN / ZH-Hans localization dictionary keyed by `localeCode` with 100% key and format-placeholder parity verified by unit tests.
- **SwiftUI Presentation (`PlumeApp`)**:
  - `TriageSprintSheetView.swift`: Native macOS Atelier sheet (`700×560` ideal size), respects `accessibilityReduceMotion`, supports Light & Dark mode, handles keyboard shortcuts via SwiftUI `.onKeyPress` / hidden shortcut buttons without stealing focus from text fields, and calls existing `AppStore` actions (`archiveMessage`, `deleteMessage`, `toggleRead`, `toggleStar`, `snoozeMessage`, `openReply`, `undoLastTriage`).
  - Minimal wiring in `MainSplitView.swift`, `SidebarView.swift`, and `CommandPaletteView+Items.swift` keeping every file well below the 800-line redline.

## Testing Decisions

- **Swift Unit Tests (`TriageSprintEngineTests.swift`)**:
  - Scope filtering & VIP/unread ordering determinism.
  - Action transitions (`archive`, `delete`, `markRead`, `snooze`, `skip`), progress counters, and completion detection.
  - Multi-step `undo()` restores exact prior card, decrements counters, and handles empty undo stack safely.
  - Pace calculation edge cases (`0` processed, sub-second, multi-minute sessions).
  - 100% EN / ZH-Hans key and format-placeholder parity in `TriageSprintL10n`.
- **Visual QA**: Verify in `--demo --view unified_inbox` (Light/Dark, EN/ZH-Hans) using Zero-Hijack Peekaboo capture + `decision-gate`.

## Out of Scope

- New daemon RPC endpoints or SQLite schema migrations (reuses existing `AppStore` triage mutations and undo stack).
- Gamified cloud leaderboards or external analytics.
