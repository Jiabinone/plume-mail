# Command Palette (⌘K) Natural-Language Smart Actions

## Problem
Power users open the Command Palette (`⌘K`) dozens of times per day expecting Superhuman/Raycast-style instant execution. Today `CommandPaletteView` only matches static commands (e.g., fixed "Snooze 4h" or "Snooze tomorrow 9am"). Typing `snooze friday 2pm`, `remind 3d`, `label urgent`, `move archive`, or `compose sarah` yields no parameterized action, forcing users back to popovers and mouse clicks.

## Goals
1. Introduce a deterministic, bilingual (EN + ZH-Hans) parameterized command parser (`CommandPaletteSmartActionEngine`) in `PlumeModels` that turns natural-language palette queries into ready-to-execute instant actions with live resolved previews.
2. Support 5 high-frequency parameterized intents:
   - **Snooze**: `snooze <time>`, `later <time>`, `稍后 <时间>` → uses `SmartSnoozeParser.parse(...)` to show exact resolved wake time and snooze the selected message(s).
   - **Follow-up / Remind**: `followup <time>`, `follow-up <time>`, `remind <time>`, `跟进 <时间>`, `提醒 <时间>` → uses `SmartSnoozeParser.parse(...)` to set a follow-up reminder on the selected message.
   - **Label**: `label <query>`, `tag <query>`, `标签 <名称>` → fuzzy-matches configured `MailLabel` items and applies/toggles the label on selected message(s).
   - **Move**: `move <query>`, `mv <query>`, `移动 <文件夹>` → fuzzy-matches folders in the selected message's account and moves the selected message(s).
   - **Compose**: `compose <email-or-contact>`, `mail <email-or-contact>`, `to <email-or-contact>`, `写信 <联系人或邮箱>` → matches local contacts from `ContactAutocompleteStore` (or direct valid email address) and opens the Compose window pre-addressed to that recipient.
3. Surface resolved smart actions in a dedicated top-priority `.smartAction` section ("Instant Actions" / "即时执行") inside `CommandPaletteView` when query scope is `.all` or `.commands`.
4. Full EN / ZH-Hans localization parity and comprehensive unit tests.

## Non-Goals
- No LLM/network calls inside `⌘K` (must stay strictly 0ms synchronous local parsing).
- No changes to Rust daemon or protocol.

## Architecture & Data Model (`PlumeModels`)
### `CommandPaletteSmartActionEngine.swift`
- `CommandPaletteSmartActionTarget`: lightweight value struct describing available context (`hasSelection`, `selectionCount`, `canSnoozeOrFollowUp`, `labels: [MailLabel]`, `folders: [FolderInfo]`, `contacts: [ContactCandidate]`, `selectedAccountId: String?`).
- `CommandPaletteSmartActionKind: Equatable, Sendable`:
  - `.snooze(date: Date, expression: String)`
  - `.followUp(date: Date, expression: String)`
  - `.toggleLabel(labelId: String, labelName: String, color: String)`
  - `.moveToFolder(accountId: String, folderPath: String, folderName: String)`
  - `.composeTo(address: String, displayName: String?)`
- `CommandPaletteSmartActionSuggestion: Identifiable, Equatable, Sendable`:
  - `id: String`
  - `kind: CommandPaletteSmartActionKind`
  - `title: String`
  - `subtitle: String` (e.g., formatted target date/time, recipient email, or folder path)
  - `icon: String`
  - `iconTintColorName: String?`
  - `trailingMeta: String?`
- `CommandPaletteSmartActionEngine`:
  - `static func parse(query: String, context: CommandPaletteSmartActionTarget, now: Date = Date(), localeCode: String = "en") -> [CommandPaletteSmartActionSuggestion]`
  - Recognizes both English and Chinese command verbs (case-insensitive, supports full-width space/colon).
  - Reuses `SmartSnoozeParser.parse(...)` for `snooze` and `followUp` time expressions.
  - Limits per-intent matches to top 4 ranked candidates so the palette stays crisp and scannable.
  - Validates direct email addresses for `compose <user@domain.tld>` when no contact matches.

### `CommandPaletteSmartActionL10n.swift`
- Bilingual EN / ZH-Hans strings for section header ("Instant Actions" / "即时执行"), action titles, subtitles, and trailing badges.

## UI Integration (`PlumeApp`)
### `CommandPaletteView+SmartActions.swift` (new)
- Builds `[PaletteItem]` with `group: .smartAction` from `CommandPaletteSmartActionEngine.parse(...)`.
- Wires each `CommandPaletteSmartActionKind` to existing `AppStore` actions (`snoozeMessage`, `setFollowUp`, `toggleLabel` / label assignment, `moveMessages`, `openCompose(to:)`).
- Respects multi-selection for `move` / `label` and single-selection guards for `snooze` / `followUp`.

### `CommandPaletteView.swift` & `CommandPaletteView+Items.swift`
- Add `case smartAction` to `PaletteGroup` and place it first in `groupedSections` in `CommandPaletteView.swift`.
- In `CommandPaletteView+Items.swift`, prepend `buildSmartActionItems(query: term, localeCode: localeCode)` when `parsed.scope` is `.all` or `.commands` and `!term.isEmpty`.

## Verification
- `swift test --package-path apple --disable-xctest --filter CommandPaletteSmartActionEngineTests`
- Compile check via `swift build --package-path apple`
- Line count check via `bash scripts/check-file-lines.sh`
