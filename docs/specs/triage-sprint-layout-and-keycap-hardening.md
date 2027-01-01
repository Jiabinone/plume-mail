# Triage Sprint Layout & Global Keycap Hardening

## Background & Problem Statement
Real-device testing of the Inbox Zero Speed-Triage Deck (`TriageSprintSheetView`, `⇧⌘I`) revealed severe layout regressions:
1. **Shared `PlumeKeycapBadge` vertical wrapping**: `PlumeKeycapBadge` in `apple/Sources/PlumeAppCore/Views/PlumeAtelierPrimitives.swift` renders `Text(text)` without `.lineLimit(1)` or `.fixedSize()`. Inside tight `HStack`s, multi-character keycaps (`Space`, `ESC`, `Tab`, `Return`, `⌃⌘L`, `⌥⌘R`) wrap vertically (e.g., `Sp / ac / e`).
2. **8-button single-row action bar crushing**: `TriageSprintSheetView.actionBar` places 8 keycap+icon+label buttons (`E`, `U`, `H`, `S`, `R`, `D`, `Space`, `Z`) plus a `Spacer` in a single `HStack(spacing: 6)` inside a `700 × 560` sheet. Button titles truncate to `...`, `标...`, `稍...` in both Chinese and English, and the `Space` pill splits across 3 lines.
3. **Hard body scroll clipping & tight header/badge rows**: Inside the active email card, `ScrollView(.vertical)` clips long message text abruptly at the bottom edge of `PlumeGlassCard` with no bottom inset or soft fade cue. `cardBadgesRow` places up to 6 badges in a non-wrapping `HStack`, and `headerBar` packs title, 3-segment scope switcher, progress/pace pills, finish button, and close button in a single 700pt row without `fixedSize(horizontal: true, vertical: false)` protection on pills/segments.
4. **File-size redline risk**: `TriageSprintSheetView.swift` is currently 784 lines (limit: 800 lines) and must be decomposed cleanly into sibling views.
5. **QA reachability**: There is currently no `--open-triage-sprint` launch flag for deterministic Zero-Hijack UI verification in demo mode.

## Goals
- Guarantee `PlumeKeycapBadge` never wraps vertically or truncates multi-character keycaps (`Space`, `ESC`, `Tab`, `Return`, `⌃⌘L`, `⌥⌘R`) anywhere in Plume Mail.
- Redesign `TriageSprintSheetView`'s bottom action bar into a clear, non-truncating two-tier semantic layout (Primary Triage Row + Secondary Deck Controls Row) that renders cleanly in both `zh-Hans` and `en`, light and dark appearances, with zero label truncation and zero keycap wrapping.
- Improve active card scroll readability with bottom breathing padding, subtle bottom fade mask when scrollable, wrapping badge chips (`PlumeFlowLayout`), and balanced header pill sizing on a comfortable `760 × 580` sheet frame.
- Split `TriageSprintSheetView.swift` well below 550 lines by extracting `TriageSprintActionBarView.swift`, `TriageSprintDeckCardView.swift`, and pure layout/spec logic in `PlumeTriageKit/TriageSprintActionBarModel.swift`.
- Add `--open-triage-sprint` (`PLUME_OPEN_TRIAGE_SPRINT`) launch flag for isolated `--demo` UI QA.

## Non-Goals
- Do not change sprint queue sorting, keyboard shortcut bindings (`E/U/H/S/R/D/Space/→/Z/Esc`), or daemon RPC semantics.
- Do not introduce third-party Swift packages.

## Detailed Design

### 1. Global `PlumeKeycapBadge` Hardening (`PlumeAppCore`)
In `apple/Sources/PlumeAppCore/Views/PlumeAtelierPrimitives.swift`:
- Add `.lineLimit(1)`, `.allowsTightening(false)`, `.frame(minWidth: 20)`, and `.fixedSize(horizontal: true, vertical: true)` to `Text(text)` inside `PlumeKeycapBadge` (and `.fixedSize()` on the badge container) so multi-character keycaps like `Space`, `ESC`, `Tab`, `Return`, `⌃⌘L`, `⌥⌘R` always stay on a single crisp horizontal line with consistent tactile proportions.

### 2. Pure Action Bar Model (`PlumeTriageKit/TriageSprintActionBarModel.swift`)
Create a pure, Sendable model in `PlumeTriageKit`:
- `TriageSprintActionKind`: `.archive`, `.markRead`, `.snooze`, `.toggleStar`, `.reply`, `.delete`, `.skip`, `.undo`
- `TriageSprintActionTier`: `.primaryTriage` (`E`, `U`, `H`, `S`, `R`, `D`) and `.deckControls` (`Space`, `Z`)
- `TriageSprintActionDescriptor`: `kind`, `tier`, `keycap`, `icon`, `label`, `isProminent`, `isDestructive`, `isEnabled`
- `TriageSprintActionBarModel.descriptors(isStarred: Bool, canUndo: Bool, localeCode: String) -> (primary: [TriageSprintActionDescriptor], secondary: [TriageSprintActionDescriptor])`
- `TriageSprintActionBarModel.isSingleLineKeycap(_ keycap: String) -> Bool` (ensuring trimmed, non-empty, newline-free keycap labels).

### 3. Decomposed Triage Sprint Views (`PlumeTriageUI`)
- **`TriageSprintSheetView.swift`** (target ≤ 500 lines):
  - Resize sheet container cleanly to `.frame(width: 760, height: 580)` (matching sibling hub sheets).
  - Protect `scopeSegmentedControl` segment labels, `progressAndPacePills`, and the `Finish` button with `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)` so title/subtitle compress gracefully while controls never wrap or truncate awkwardly.
  - Delegate active card rendering to `TriageSprintDeckCardView` and bottom bar rendering to `TriageSprintActionBarView`.
- **`TriageSprintActionBarView.swift`** (new sibling file):
  - Renders two clean, semantically grouped rows inside `palette.surfaceCard`:
    1. **Primary Triage Row**: Centered/balanced `HStack(spacing: 8)` of the 6 core triage actions (`E 归档 / Archive`, `U 标为已读 / Read`, `H 稍后处理 / Snooze` with `.popover`, `S 标星 / Star`, `R 回复 / Reply`, `D 删除 / Delete`). Every button uses `.lineLimit(1)` and `.fixedSize(horizontal: true, vertical: false)` so labels never clip to `...` at 760pt in EN or ZH.
    2. **Secondary Deck Controls Row**: Left-aligned `Space 跳过 / Skip` and `Z 撤销 / Undo` buttons (each `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`) paired with a right-aligned compact `Esc` exit hint pill (`PlumeKeycapBadge(text: "Esc")` + localized exit label), eliminating the redundant truncated 1-line shortcut wall (`sprint.hint.bar`).
  - Uses `PlumeFlowLayout` fallback if container width ever constrains below expected width.
- **`TriageSprintDeckCardView.swift`** (new sibling file):
  - Uses `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6)` for `cardBadgesRow` with `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)` on every `badgePill`.
  - Wraps the body `ScrollView(.vertical)` with `.padding(.bottom, PlumeMetrics.space5)` on the inner text, `.scrollIndicators(.automatic)`, and a subtle non-interactive bottom linear gradient fade (`height: 22`, from `palette.surfaceCard.opacity(0)` to `palette.surfaceCard`, `.allowsHitTesting(false)`) so long email bodies fade smoothly instead of hard-slicing characters at the card border.

### 4. Localization (`TriageSprintL10n.swift`)
- Keep all existing keys intact (preserve backward compatibility) and add symmetric EN/ZH key:
  - `"sprint.hint.esc_exit"`: EN `"Exit sprint"`, ZH `"退出冲刺"`
  - `"sprint.action.deck_group_label"` (accessibility label if needed) symmetrically in both EN & ZH tables.

### 5. Zero-Hijack QA Launch Flag
- Add `openTriageSprint: Bool = false` to `PlumeLaunchOptions` in `apple/Sources/PlumeModels/Models.swift` parsed from `--open-triage-sprint` / `PLUME_OPEN_TRIAGE_SPRINT`.
- Wire `launchOpenTriageSprint` in `AppStore.swift` and trigger `showTriageSprintSheet = true` in `MainSplitView.swift` once bootstrap completes (mirroring `launchOpenShortcuts` / `launchOpenBriefing`).

## Verification & Acceptance Criteria
1. `bash scripts/check-file-lines.sh` passes with `TriageSprintSheetView.swift` comfortably under 600 lines and all new files well under 800 lines.
2. `bash scripts/test-all.sh --swift-only --filter PlumeTriageKitTests` passes, covering:
   - Primary (6) vs Secondary (2) descriptor partitioning and keycap invariants (`Space`, `E`, `U`, `H`, `S`, `R`, `D`, `Z`);
   - Star/Unstar label switching and Undo enabled/disabled state;
   - EN/ZH localization parity across all `TriageSprintL10n` keys;
   - `PlumeLaunchOptions.parse` for `--open-triage-sprint` and `PLUME_OPEN_TRIAGE_SPRINT`.
3. Zero-Hijack visual verification (`--demo --lang zh-Hans --open-triage-sprint`, `--demo --lang en --open-triage-sprint`, dark mode, and `--open-shortcuts`) passes `decision-gate` `ui-qa` with zero truncated labels, zero vertical keycap wrapping (`Space` rendered on one clean horizontal line), and smooth card body scroll fade.
