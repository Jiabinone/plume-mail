# Quick Action Macros Studio & One-Click Multi-Step Triage Runner

## Problem Statement

Heavy email users repeatedly run the exact same 2–4 step triage sequence on incoming mail — for example: *"Mark Read → Apply label Finance → Archive"*, *"Star → Snooze Tomorrow 9:00 AM"*, *"Mark Read → Star → Follow-up +3d"*, or *"Mute Thread → Mark Read → Archive"*. Today Plume Mail offers automated background rules (`smart-mail-rules-engine`) and single trackpad swipes (`customizable-swipe-triage-actions`), but no **on-demand reusable multi-step macro chains** that can execute on the selected email(s) in a single click or `⌘K` Command Palette action.

## Goals

1. **Pure-Swift Macro Models & Engine (`QuickActionMacroModels.swift`, `QuickActionMacroEngine.swift`)**:
   - `QuickActionStepKind`:
     - `.markRead`
     - `.markUnread`
     - `.archive`
     - `.moveToInbox`
     - `.star`
     - `.pin`
     - `.muteThread`
     - `.snoozeTomorrowMorning` (next day 09:00 local)
     - `.snoozeHours(hours: Int)` (clamped `1...168`)
     - `.followUpDays(days: Int)` (clamped `1...30`)
     - `.applyLabel(labelName: String)` (case-insensitive lookup against existing `store.labels` — gracefully skipped with clear summary note if label does not exist)
     - `.moveToTrash`
   - `QuickActionMacro`: `id`, `name`, `systemImage`, `accentToken` (`primary | success | warning | ai | star | danger`), `steps: [QuickActionStep]` (1–6 ordered steps), `isBuiltIn: Bool`, `createdAtTs: Int64`.
   - Deterministic **safety & ordering normalizer** (`QuickActionMacroEngine.executionOrder(for:)`): always executes non-removing metadata steps first (`applyLabel`, `markRead`/`markUnread`, `star`, `pin`, `muteThread`, `followUpDays`) and folder-moving/hiding steps last (`snooze*`, `archive`, `moveToInbox`, `moveToTrash`), preventing premature removal from hiding target state before label/read/star finish!
   - **Validation & guardrails**: reject empty names, cap steps at `6`, cap total saved macros at `24`, detect conflicting steps (e.g. `markRead` + `markUnread`, or `archive` + `moveToTrash`), and report `hasDestructiveStep` (`moveToTrash`).
   - **4 curated bilingual starter macros** (editable/deletable, resettable to defaults):
     1. *Bill Filed / 账单归档*: `applyLabel("Finance")` (optional if present) → `markRead` → `archive`
     2. *Handle Tomorrow / 明日处理*: `star` → `snoozeTomorrowMorning`
     3. *Delegate & Track / 跟进待办*: `markRead` → `star` → `followUpDays(3)`
     4. *Silence Noise / 静音清理*: `muteThread` → `markRead` → `archive`
   - `QuickActionMacroStore`: thread-safe JSON persistence in `UserDefaults` (`plume.triage.quick_macros.v1`), strictly in-memory isolated during `--demo`.
   - `QuickActionMacroL10n`: 100% EN / ZH-Hans key and placeholder parity.
2. **AppStore Macro Runner (`AppStore+QuickActionMacros.swift`)**:
   - Uses `NSMapTable<AppStore, QuickActionMacroRuntime>` (zero edits to `AppStore.swift`).
   - Executes ordered steps against currently selected messages (`selectedMessages`, or falls back cleanly to single `selectedDetail?.summary`) via existing `AppStore` actions (`setMessagesRead`, `toggleStar`, `togglePin`, `setThreadMuted`, `snoozeMessage`, `setFollowUp`, `toggleMessageLabel`, `archiveMessages`, `moveMessagesToInbox`, `deleteMessages`).
   - Tracks idempotent execution guard (`isRunningMacro`), avoids redundant toggles (e.g. `star` only stars messages where `!isStarred`; `applyLabel` only toggles messages lacking the label; `pin` only pins messages where `!isPinned`).
   - Shows a crisp completion toast summarizing executed step count, target message count, and any skipped optional labels.
   - Exposes full CRUD: `saveQuickMacro`, `deleteQuickMacro`, `moveQuickMacroStep`, `resetQuickMacrosToDefaults`.
3. **Atelier Popover, Studio Sheet & Command Palette Entry**:
   - `QuickActionMacrosPopoverView.swift`: compact Atelier popover triggered from a subtle bolt icon button (`bolt.horizontal`) in `MessageListView+Toolbar.swift` filter row right beside `inboxInsightsButton` (~8 lines edit). Shows target badge (*"2 selected"* / *"1 email"* / *"Select an email"*), clickable macro cards with step-icon chain previews, destructive-step inline confirmation pill for macros containing `moveToTrash`, and **"Manage Macros…"** footer CTA.
   - `QuickActionMacrosStudioSheetView.swift`: clean `680×520` Atelier sheet for creating, editing, duplicating, reordering steps (up/down buttons), deleting, and resetting macros, with a live conflict warning pill, execution-order preview chips, and live dry-run summary (*"Runs 3 steps on 2 selected emails"*).
   - `CommandPaletteView+Items.swift`: minimal hook (~18 lines) surfacing enabled macros directly in `⌘K` when at least one message is selected so keyboard-first users can fire any macro without lifting their hands!

## Non-Goals

- No edits to `SettingsView+Rules.swift` (occupied by `smart-rules-sieve-portability-01`), `MessageListView.swift`, `MessageDetailView.swift`, `AppStore.swift`, or any Rust crate.
- No automatic background rule execution (belongs to `smart-mail-rules-engine`).
- No arbitrary shell scripting or network hooks inside macros.

## Testing (`QuickActionMacrosTests.swift`)

- `QuickActionMacroEngine.executionOrder(for:)` guarantees metadata/label/read/star/pin/mute/follow-up run before `snooze`/`archive`/`moveToInbox`/`moveToTrash`.
- Conflict detection catches `markRead`+`markUnread`, `archive`+`moveToTrash`, and `archive`+`moveToInbox`.
- Validation caps steps (`1...6`), trims names, flags destructive steps, and computes `snoozeTomorrowMorning` accurately (next local day 09:00).
- `QuickActionMacroStore` persistence round-trip, CRUD, reset-to-defaults, and `--demo` in-memory isolation.
- 100% EN / ZH-Hans `QuickActionMacroL10n` key and placeholder parity.
