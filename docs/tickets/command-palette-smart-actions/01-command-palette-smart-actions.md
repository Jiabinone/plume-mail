# Ticket: Command Palette Natural-Language Smart Actions (`command-palette-smart-actions-01`)

## Objective
Upgrade Plume Mail's `⌘K` Command Palette with a zero-latency, bilingual natural-language parameterized action engine (`snooze`, `followup`/`remind`, `label`, `move`, `compose`) that previews resolved targets and executes immediately on Return.

## Owned Paths
- `apple/Sources/PlumeModels/CommandPaletteSmartActionEngine.swift` (new)
- `apple/Sources/PlumeModels/CommandPaletteSmartActionL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/CommandPaletteView+SmartActions.swift` (new)
- `apple/Sources/PlumeApp/Views/CommandPaletteView.swift` (edit — add `.smartAction` group & section header)
- `apple/Sources/PlumeApp/Views/CommandPaletteView+Items.swift` (edit — prepend smart action items for `.all` / `.commands`)
- `apple/Tests/PlumeModelsTests/CommandPaletteSmartActionEngineTests.swift` (new)
- `docs/specs/command-palette-smart-actions.md`
- `docs/tickets/command-palette-smart-actions/01-command-palette-smart-actions.md`

## Implementation Checklist
1. **Engine (`CommandPaletteSmartActionEngine.swift`)**
   - Parse bilingual verb prefixes:
     - Snooze: `snooze `, `later `, `稍后 `, `延后 `
     - Follow-up: `followup `, `follow-up `, `remind `, `跟进 `, `提醒 `
     - Label: `label `, `tag `, `标签 `
     - Move: `move `, `mv `, `移动 `
     - Compose: `compose `, `mail `, `to `, `写信 `
   - Reuse `SmartSnoozeParser.parse(...)` for `snooze` and `followUp` arguments; format resolved target timestamp cleanly for EN / ZH-Hans.
   - Fuzzy-match labels, account folders, and contacts (plus direct RFC-like `user@domain.tld` fallback for `compose`), capped at top 4 results.
   - Guard selection-dependent actions (`snooze`, `followUp`, `label`, `move`) when `hasSelection == false`.
2. **Localization (`CommandPaletteSmartActionL10n.swift`)**
   - Add complete EN and ZH-Hans strings with 100% key parity.
3. **Palette Integration (`CommandPaletteView+SmartActions.swift`, `CommandPaletteView.swift`, `CommandPaletteView+Items.swift`)**
   - Add `case smartAction` to `CommandPaletteView.PaletteGroup` and register its section header at the top of `groupedSections`.
   - Implement `buildSmartActionItems(query:localeCode:)` in `CommandPaletteView+SmartActions.swift`, wiring each action to existing `AppStore` methods (opening Compose window with prefilled recipient for `.composeTo`, snoozing/setting follow-up/moving/toggling label for selection actions).
   - Keep `CommandPaletteView+Items.swift` well under 720 lines (strictly ≤ 800).
4. **Unit Tests (`CommandPaletteSmartActionEngineTests.swift`)**
   - Test EN & ZH-Hans parsing for all 5 intents, relative & natural dates via fixed `now`, direct email vs contact match for `compose`, label & folder fuzzy ranking, empty-selection gating, invalid/non-matching queries returning empty, and EN/ZH L10n key parity.

## Acceptance Criteria
- All files comply with `AGENTS.md` line limits (production ≤ 800, tests ≤ 1,000).
- Zero third-party Swift dependencies.
- `swift test --package-path apple --disable-xctest --filter CommandPaletteSmartActionEngineTests` passes.
- `bash scripts/check-file-lines.sh` passes.
