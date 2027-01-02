# Ticket: ai-focus-mode-bilingual-policy-architect-studio-01

## Objective
Implement **Focus Mode AI Bilingual Policy Architect, Cross-Language Breakthrough Simulator & Status Composer Studio** per `docs/specs/ai-focus-mode-bilingual-policy-architect-studio.md`.

## Fast-Dev Mode Constraints (MANDATORY)
- **Non-QA round — DO NOT write unit tests and DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.**
- Write clean, strictly compilable Swift 6 production code (`Sendable`, `@MainActor`, explicit imports, no `@_exported import`, `public` in `PlumeTriageKit`, `package`/internal in `PlumeTriageUI`).
- Keep every created and modified file **≤ 800 lines** (`FocusModePopoverView.swift` is currently 537 lines—add ≤ 20 lines and put AI helper UI in `FocusModePopoverView+AiPolicy.swift`).
- Stay strictly within `PlumeTriageKit` and `PlumeTriageUI` owned paths—do NOT touch `FocusHeldTriageSectionView*` or any other module.
- Maintain 100% EN (`en`) & ZH (`zh-Hans`) localization parity and rich `--demo` offline fixtures. Never hardcode any API key.

## Owned Paths
- `apple/Sources/PlumeTriageKit/FocusPolicyAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/FocusPolicyAiL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/FocusPolicyAiEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/FocusModePopoverView.swift` (edit — minimal)
- `apple/Sources/PlumeTriageUI/Views/FocusModePopoverView+AiPolicy.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/FocusPolicyAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/FocusPolicyAiStudioSheetView.swift` (new)
- `docs/specs/ai-focus-mode-bilingual-policy-architect-studio.md`
- `docs/tickets/ai-focus-mode-bilingual-policy-architect-studio/01-ai-focus-mode-bilingual-policy-architect-studio.md`

## Implementation Checklist
1. **`PlumeTriageKit` domain layer**:
   - Create `FocusPolicyAiModels.swift` with `FocusAiPersonaPreset`, `FocusAiSemanticRule`, `FocusAiPolicyBlueprint`, `FocusBreakthroughDecision`, `FocusBreakthroughSimItem`, `FocusBreakthroughSimulationReport`, `FocusBilingualStatusNotice`, `FocusConfigSnapshot`.
   - Create `FocusPolicyAiL10n.swift` with 100% symmetric EN/ZH lookup tables and formatting helpers.
   - Create `FocusPolicyAiEngine.swift`:
     - Natural-language Focus policy prompt builder & strict JSON parser (`buildPolicyPrompt`, `parsePolicyResponse`, clamping minutes to `0...1439`);
     - Cross-language inbox breakthrough simulator (`localHeuristicSimulation`, `buildSimulationPrompt`, `parseSimulationResponse`) highlighting non-VIP urgent foreign emails that static toggles would suppress;
     - Bilingual status & return-window composer (`buildStatusComposerPrompt`, `parseStatusResponse`) with deterministic time-token preservation guard (`HH:MM`, timezone tags);
     - Rich `--demo` fixtures (`demoPolicyBlueprint`, `demoSimulationReport`, `demoStatusNotice`).
2. **`PlumeTriageUI` Popover integration & Studio**:
   - In `FocusModePopoverView.swift`, add `@State var showAiPolicyStudio = false`, `@State var showAiQuickDrawer = false`, render `aiPolicyArchitectEntryStrip` cleanly between `presetsSection` and `heldDigestSection`, and attach `.sheet(isPresented: $showAiPolicyStudio)` for `FocusPolicyAiStudioSheetView`.
   - Create `FocusModePopoverView+AiPolicy.swift`: sleek AI Policy Architect strip fitting the 368px popover cleanly without clipping, showing quick breakthrough preview toggle + "Open AI Studio" button.
   - Create `FocusPolicyAiDrawerView.swift`: collapsible inline quick drawer inside the popover with 4 persona chips, 1-click compile & apply to `controller.config` + Undo revert snapshot.
   - Create `FocusPolicyAiStudioSheetView.swift`: full 3-tab Studio Sheet:
     - **Policy Architect**: NL input, persona presets, visual diff vs current `FocusModeConfig`, semantic topic badges, Apply & Undo;
     - **Breakthrough Simulator**: real `store.client.aiCompleteText(..., scenario: "triage", responseFormat: "json")` audit across recent/unread `store.messages`, decision filters, bilingual subject/reason cards, one-click Promote Sender to VIP (via existing `AppStore` sender preference/VIP mutation API—verify exact method signature on `AppStore` before calling!) and Open Message;
     - **Bilingual Status Composer**: target language & return-window picker, live `store.client.aiCompleteText(..., scenario: "compose", responseFormat: "json")`, side-by-side Target vs Back-Translation email/chat notices, Time-Fact Guard badge, and Copy to Clipboard.

## Verification & Done Definition (Manual Static Audit Only in Fast-Dev Mode)
- Verify exact `FocusModeController`, `FocusModeConfig`, and `AppStore` method signatures before finalizing code so there are zero Swift compile errors.
- Confirm every created/edited file is ≤ 800 lines and EN/ZH localization keys match 100%.
- Confirm `--demo` works smoothly offline and live mode routes through `store.client.aiCompleteText`.
