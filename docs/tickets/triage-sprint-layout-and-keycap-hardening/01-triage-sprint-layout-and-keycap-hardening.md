# Ticket: triage-sprint-layout-and-keycap-hardening-01

## Objective
Fix the P0 layout defects in `TriageSprintSheetView` (crushed 8-button footer bar with truncated labels and vertically wrapped `Space` keycap, hard-clipped body scroll edge, tight header) and globally harden `PlumeKeycapBadge` against vertical wrapping across Plume Mail, while splitting `TriageSprintSheetView.swift` safely below the 800-line redline.

## Owned Paths
- `apple/Sources/PlumeAppCore/Views/PlumeAtelierPrimitives.swift`
- `apple/Sources/PlumeModels/Models.swift`
- `apple/Sources/PlumeAppCore/State/AppStore.swift`
- `apple/Sources/PlumeApp/Views/MainSplitView.swift`
- `apple/Sources/PlumeTriageKit/TriageSprintL10n.swift`
- `apple/Sources/PlumeTriageKit/TriageSprintActionBarModel.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintActionBarView.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintDeckCardView.swift`
- `apple/Tests/PlumeTriageKitTests/TriageSprintLayoutTests.swift`

## Implementation Checklist
1. **Harden `PlumeKeycapBadge`** (`PlumeAtelierPrimitives.swift`):
   - Add `.lineLimit(1)`, `.allowsTightening(false)`, `.frame(minWidth: 20)`, and `.fixedSize(horizontal: true, vertical: true)` to prevent multi-character keycaps (`Space`, `ESC`, `Tab`, `Return`, `⌃⌘L`, `⌥⌘R`) from breaking across multiple lines in any caller.
2. **Add Pure Action Bar Model** (`PlumeTriageKit/TriageSprintActionBarModel.swift`):
   - Define `TriageSprintActionKind`, `TriageSprintActionTier`, `TriageSprintActionDescriptor`, and `TriageSprintActionBarModel.descriptors(isStarred:canUndo:localeCode:)` separating the 6 primary triage actions (`E/U/H/S/R/D`) from the 2 deck control actions (`Space/Z`).
3. **Update Localization** (`PlumeTriageKit/TriageSprintL10n.swift`):
   - Add symmetric EN/ZH key `"sprint.hint.esc_exit"` (`"Exit sprint"` / `"退出冲刺"`), keeping existing keys intact.
4. **Extract & Polish Sprint Views** (`PlumeTriageUI/Views/`):
   - Create `TriageSprintActionBarView.swift`: two-tier footer bar (Row 1: 6 primary triage buttons with `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`, snooze popover attached to `H`; Row 2: `Space` Skip + `Z` Undo + right-aligned `Esc` exit hint with `PlumeKeycapBadge(text: "Esc")`).
   - Create `TriageSprintDeckCardView.swift`: active email card using `PlumeFlowLayout` for badges (all pills `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`), bottom content padding on the body `ScrollView`, and a subtle bottom fade gradient overlay (`allowsHitTesting(false)`) to eliminate harsh line slicing.
   - Refactor `TriageSprintSheetView.swift`: widen sheet cleanly to `760 × 580`, protect `headerBar` segments and pills with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`, delegate to the two extracted views, and bring file length well under 550 lines.
5. **Add `--open-triage-sprint` Launch Flag**:
   - Wire `openTriageSprint` in `PlumeLaunchOptions` (`Models.swift`), `AppStore.swift`, and `MainSplitView.swift` so Zero-Hijack QA can open the Sprint Deck directly in `--demo` mode.
6. **Unit Tests** (`apple/Tests/PlumeTriageKitTests/TriageSprintLayoutTests.swift`):
   - Test primary/secondary action grouping, single-line keycap invariants, star/undo dynamic state, EN/ZH key parity in `TriageSprintL10n`, and `--open-triage-sprint` / `PLUME_OPEN_TRIAGE_SPRINT` option parsing.

## Verification
- `bash scripts/check-file-lines.sh`
- `bash scripts/test-all.sh --swift-only --filter PlumeTriageKitTests`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack UI QA screenshots + `decision-gate` (`ui-qa`) for:
  - `--demo --lang zh-Hans --open-triage-sprint`
  - `--demo --lang en --open-triage-sprint`
  - `--demo --lang zh-Hans --appearance dark --open-triage-sprint`
  - `--demo --lang zh-Hans --open-shortcuts`
