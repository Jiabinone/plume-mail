# Ticket: Compose AI Cross-Language Persuasion, Reader-Persona Simulator & Objection-Preemption Lab

- **ID**: `ai-compose-bilingual-persuasion-and-objection-lab-studio-01`
- **Spec**: `docs/specs/ai-compose-bilingual-persuasion-and-objection-lab-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeComposeKit/ComposePersuasionLabModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposePersuasionLabL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposePersuasionLabEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePersuasionLabButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePersuasionLabCardsView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposePersuasionLabStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+EditorAndActions.swift` (modify)

## Fast-Dev Mode Rules (Mandatory)
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收由验收轮统一集中执行）。
- 严格自检：每个新增与修改的 `.swift` 文件务必保持 **≤ 800 行**（建议单文件控制在 350–650 行），严禁引入第三方依赖，严禁修改 `ComposeWindowView+Toolbar.swift` 或 `ComposeWindowView.swift`，严格使用 Swift 6 `package` 访问控制与 `Sendable` 类型，保证 EN / `zh-Hans` 双语键 100% 对称。

## Implementation Plan

### 1. `PlumeComposeKit` — Models, Localization & Engine
1. **`ComposePersuasionLabModels.swift`**:
   - Define `package enum ComposeReaderPersona: String, CaseIterable, Identifiable, Codable, Sendable`:
     - `busyExecutive`, `procurementLegal`, `eastAsianEnterprise`, `dachDirectBuyer`, `engineeringLead`
     - Include `sfSymbol`, `localizedTitle(localeCode:)`, `localizedSubtitle(localeCode:)`.
   - Define `package enum PersuasionObjectionSeverity: String, Codable, Sendable` (`high`, `medium`, `low`).
   - Define `package struct ComposePersuasionLocalMetrics: Equatable, Sendable`: `wordCount`, `estimatedSkimSeconds`, `askPositionLabel`, `askBuriedWarning`, `hedgeCount`, `evidenceSignalCount`, `detectedLanguageCode`.
   - Define `package struct PredictedRecipientObjection: Identifiable, Equatable, Codable, Sendable`: `id`, `title`, `severity`, `recipientThought`, `culturalRootCause`, `preemptionClauseTarget`, `preemptionClauseBackTranslation`.
   - Define `package struct ComposePersuasionLabReport: Equatable, Codable, Sendable`: `persona`, `targetLanguageCode`, `readinessScore` (0...100), `replyLikelihood` (`high`/`medium`/`low`), `firstImpressionMonologue`, `askClarityDiagnosis`, `objections: [PredictedRecipientObjection]`, `upgradedSubject`, `upgradedBodyTarget`, `upgradedBodyBackTranslation`, `isAiEnriched`.
2. **`ComposePersuasionLabL10n.swift`**:
   - Complete `en` and `zh-Hans` localization tables covering trigger button, persona selector, target language picker, local pre-scan pills, verdict card, objection cards, selective clause toggles, strengthened draft + back-translation comparison, apply/undo toasts, and demo notice. Ensure 100% key parity.
3. **`ComposePersuasionLabEngine.swift`**:
   - `analyzeLocally(subject: String, editableBody: String, localeCode: String) -> ComposePersuasionLocalMetrics`:
     - Evaluates word/character length, skim seconds, whether a concrete question/ask appears in the first 35% of the draft, counts hedging phrases in EN/ZH, and counts concrete evidence markers (dates, numbers, percentages, URLs).
   - `buildAiPrompt(subject: String, editableBody: String, recipientsSummary: String, persona: ComposeReaderPersona, targetLanguageCode: String, localMetrics: ComposePersuasionLocalMetrics, uiLocaleCode: String) -> (system: String, prompt: String)`:
     - Prompts the model to act as the selected recipient persona in the target business culture and output strict JSON with `readinessScore`, `replyLikelihood`, `firstImpressionMonologue`, `askClarityDiagnosis`, `objections` (3 concrete objections with target-language preemption clauses + native back-translations), `upgradedSubject`, `upgradedBodyTarget`, and `upgradedBodyBackTranslation`.
   - `parseAiResponse(_ rawText: String, persona: ComposeReaderPersona, targetLanguageCode: String) -> ComposePersuasionLabReport?`:
     - Strips markdown fences, parses outermost JSON object defensively, clamps `readinessScore` to `0...100`, marks `isAiEnriched = true`.
   - `mergeSelectedClauses(into editableBody: String, clauses: [String]) -> String`:
     - Cleanly appends or inserts selected preemption clauses before any closing sign-off line.
   - `buildDemoReport(subject: String, editableBody: String, persona: ComposeReaderPersona, targetLanguageCode: String, localeCode: String) -> ComposePersuasionLabReport`:
     - Provides distinct, hyper-realistic persona-tailored simulation outputs (with 3 actionable bilingual objections and an upgraded draft + back-translation) for `--demo` mode and unconfigured AI states.

### 2. `PlumeComposeUI` — Button, Cards & Studio Sheet
1. **`ComposePersuasionLabButtonView.swift`**:
   - Sleek compact Atelier capsule button (`systemImage: "person.wave.2"` or `"bubble.left.and.exclamationmark.bubble.right"`) displaying localized short CTA (`Persuasion Lab` / `说服力预演`), opening `ComposePersuasionLabStudioSheetView` via `.sheet(isPresented: $showStudio)` with `.plumeThemeScope()`.
2. **`ComposePersuasionLabCardsView.swift`**:
   - `PersuasionVerdictCardView`: score ring/pill (`readinessScore/100`), reply likelihood badge, recipient first-impression inner monologue quote card, and ask-clarity diagnosis.
   - `PersuasionObjectionCardView`: severity tint stripe, objection title, cultural root-cause explanation, toggle checkbox to select/deselect its preemption clause, target-language clause + native back-translation preview, and single-clause copy button.
   - `PersuasionUpgradedDraftCardView`: toggleable side-by-side / stacked preview of `Strengthened Target Draft` and `Native Back-Translation Verification`, with `Apply Strengthened Draft`, `Insert Selected Clauses`, and `Copy` actions.
3. **`ComposePersuasionLabStudioSheetView.swift`**:
   - Modal sheet (`minWidth: 740, minHeight: 560`) containing:
     - Top bar: persona segmented/chip picker (5 personas), target language picker (`Auto`, `EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`), and primary `Simulate Reader` button (with loading spinner & task cancellation).
     - Instant local pre-scan metric strip (Skim Time, Ask Position, Evidence Signals, Hedging Alerts).
     - Scrollable results: Verdict Card → Top 3 Predicted Objections (all selectable) → Strengthened Draft & Back-Translation Card.
     - Footer bar with `Undo Last Apply` (when undo snapshot matches current body), `Insert Selected Clauses (N)`, and `Apply Full Strengthened Draft`.
     - Calls `TranslationGlossaryStore.shared.configureForDemoIfNeeded(...)` and `store.client.aiCompleteText(system: ..., prompt: ..., scenario: "compose", outputLanguage: store.effectiveLocaleCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)` when AI is enabled (or `buildDemoReport(...)` in `--demo`/offline mode; also provides a one-click `Load Sample Pitch` button if the compose editor is empty!).

### 3. `PlumeApp` — Minimal Integration in `ComposeWindowView+EditorAndActions.swift`
- In `composeBodyStudio` (right alongside `ComposeBulletsArchitectTriggerBarView`), render `ComposePersuasionLabButtonView` cleanly in the top studio strip (e.g., an `HStack(spacing: 0)` or a compact trailing accessory beside `ComposeBulletsArchitectTriggerBarView` inside `VStack` without crowding narrow widths) and add a small helper `applyPersuasionLabDraft(subject: String?, editableBody: String)` that preserves trailing signature via `ComposeSignatureHelper.applyPolishedBody(...)` and calls `draftSaved = false; scheduleDraftAutosave()`.
- Keep `ComposeWindowView+EditorAndActions.swift` strictly ≤ 800 lines (currently 647 lines → ~675 lines).

## Acceptance Criteria (Code-Review Ready; Defer Compile/Test to QA Round)
- All 6 new Swift files exist in `PlumeComposeKit` / `PlumeComposeUI`, use explicit module imports and Swift 6 `package` access, and stay ≤ 800 lines.
- Only `ComposeWindowView+EditorAndActions.swift` is touched in `PlumeApp` (zero edits to `ComposeWindowView+Toolbar.swift` or `ComposeWindowView.swift`).
- EN and `zh-Hans` keys in `ComposePersuasionLabL10n` are 100% symmetric.
- Real AI simulation hits `store.client.aiCompleteText(...)` with glossary params; `--demo` mode and empty-draft sample loader work smoothly with apply + undo + signature preservation.
