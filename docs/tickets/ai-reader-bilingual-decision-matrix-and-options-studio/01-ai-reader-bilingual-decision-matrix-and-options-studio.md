# Ticket: Reader AI Bilingual Decision Matrix & Weighted Trade-Off Studio

- **ID**: `ai-reader-bilingual-decision-matrix-and-options-studio-01`
- **Spec**: `docs/specs/ai-reader-bilingual-decision-matrix-and-options-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## 极速零编译模式约束（必须严格遵守）
- 本轮为**非验收轮极速零编译模式**：**严禁编写任何单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
- 请务必静态核对 Swift 6 并发安全（`Sendable` / `@MainActor`）、显式 `import`（严禁修改 `PlumeModels`/`PlumeAppCore` 添加 `@_exported import`）、类型与属性名完全对齐现有代码、单文件严格 ≤ 800 行、EN/ZH 双语键 100% 对称且提供高质量 `--demo` 演示数据。

## Owned Paths（严禁修改此列表之外的任何文件）
- `apple/Sources/PlumeReaderKit/ReaderDecisionMatrixModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderDecisionMatrixL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/ReaderDecisionMatrixEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderDecisionMatrixButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderDecisionMatrixCardsView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ReaderDecisionMatrixStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift` (edit: ~6 lines in `detailActionSharing(_:)`)

## Implementation Plan
1. **`ReaderDecisionMatrixModels.swift` (`PlumeReaderKit`)**:
   - Define `Sendable` / `Identifiable` / `Equatable` models:
     - `DecisionCriterionKey: String, CaseIterable, Identifiable, Sendable` (`cost`, `timeline`, `scope`, `risk`)
     - `DecisionWeightPreset: String, CaseIterable, Identifiable, Sendable` (`balanced`, `costFirst`, `speedFirst`, `lowRisk`)
     - `DecisionWeightProfile: Equatable, Sendable` (weights 0...100 per criterion with preset factory + normalized ratio helper)
     - `DecisionCriterionCell: Identifiable, Equatable, Sendable` (`criterion`, `score` 0...100, `originalExcerpt`, `translatedDetail`)
     - `DecisionOptionItem: Identifiable, Equatable, Sendable` (`id`, `name`, `localizedName`, `headlineMetric`, `summaryBilingual`, `sourceQuote`, `pros: [String]`, `cons: [String]`, `hiddenRisk: String?`, `cells: [DecisionCriterionCell]`)
     - `DecisionMissingGap: Identifiable, Equatable, Sendable` (`id`, `optionName`, `missingItem`, `whyItMatters`, `suggestedQuestionOriginal`, `suggestedQuestionTranslated`)
     - `DecisionReplyMode: String, CaseIterable, Identifiable, Sendable` (`announceDecision`, `requestClarifications`)
     - `DecisionReplyFormat: String, CaseIterable, Identifiable, Sendable` (`recipientLanguage`, `bilingualParallel`)
     - `ReaderDecisionMatrixReport: Equatable, Sendable` (`detectedSourceLanguage`, `targetLanguage`, `decisionHeadline`, `executiveRecommendation`, `options: [DecisionOptionItem]`, `missingGaps: [DecisionMissingGap]`, `sourceMode`: liveAi / demoFallback, `generatedAt: Date`)
     - `DecisionRankedOption: Identifiable, Equatable, Sendable` (`option`, `weightedScore`, `rank`, `isRecommended`)
2. **`ReaderDecisionMatrixL10n.swift` (`PlumeReaderKit`)**:
   - Provide complete EN & ZH-Hans lookup dictionaries with symmetric keys for toolbar tooltip, sheet header, weight presets/sliders, scorecard badges, matrix headers, gap section, reply mode/format toggles, copy markdown toast, empty/error states, and live/demo badges.
3. **`ReaderDecisionMatrixEngine.swift` (`PlumeReaderKit`)**:
   - `buildPrompt(detail:threadMessages:targetLanguage:localeCode:)`: Compactly packs subject, sender, current body + up to 4 recent thread messages (bounded chars) and asks for strict JSON matching the report schema with bilingual fields and verbatim `sourceQuote` excerpts.
   - `parseReport(rawJson:targetLanguage:sourceMode:)`: Strips markdown fences, decodes tolerant JSON (handling flexible snake_case/camelCase keys, clamped 0...100 scores, safe fallbacks if optional arrays are missing).
   - `rankOptions(report:weights:) -> [DecisionRankedOption]`: Deterministic on-device weighted composite score calculation & ranking so dragging sliders updates the winner immediately at 60fps with zero network calls.
   - `buildReplyDraft(report:selectedOptionId:mode:format:detail:localeCode:) -> (subject: String, body: String)`: Generates clean decision announcement or missing-info clarification email in recipient language or side-by-side bilingual blocks.
   - `buildMarkdownTable(report:ranked:localeCode:) -> String`: Formats a shareable bilingual Markdown comparison table for clipboard copy.
   - `makeDemoReport(detail:targetLanguage:localeCode:) -> ReaderDecisionMatrixReport`: Builds a rich, realistic cross-language multi-option proposal matrix (e.g., 3 competing vendor/architecture tiers with real numbers, currencies, timelines, bilingual evidence, and 2 missing-info gaps) adapted to the active email context.
4. **`ReaderDecisionMatrixCardsView.swift` & `ReaderDecisionMatrixStudioSheetView.swift` & `ReaderDecisionMatrixButtonView.swift` (`PlumeReaderUI`)**:
   - Follow Atelier design system (`PlumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumeGlassCard`, `PlumeSubtlePillButton`, `PlumeIconButton`, `PlumeMotion`).
   - Sheet width/height cleanly sized (`frame(minWidth: 780, idealWidth: 880, minHeight: 580, idealHeight: 680)`), dark & light mode crisp contrast, responsive horizontal flow.
   - Top bar: title, Live AI / Demo pill, target language menu (`TranslationTargetLanguage.allCases`), Re-analyze button, Copy Markdown button, Close button.
   - Interactive Weight Control Strip: 4 quick preset chips (`Balanced`, `Cost-First`, `Speed-First`, `Low-Risk`) + 4 compact sliders showing live normalized % weights.
   - Main body:
     - **Ranked Options Scorecard & Matrix**: Cards ordered live by weighted score with `#1 Recommended` highlight, score bar, selectable radio state for reply target, criterion matrix cells (original excerpt + translated detail), pros/cons, and hidden risk alert chip.
     - **Missing-Info Gaps**: Actionable checklist of omitted terms with original + translated follow-up questions.
     - **Reply Handoff Bar**: Mode picker (`Announce Decision` / `Ask Missing Info`), Format picker (`Recipient Language` / `Bilingual Parallel`), and prominent `Draft in Compose` button calling `store.prepareReply(detail: detail, replyAll: false)`, setting `store.composeState.subject` & `store.composeState.body`, dismissing the sheet, and calling `onOpenCompose()`.
   - `ReaderDecisionMatrixButtonView`: Clean `PlumeIconButton(systemImage: "scale.3d", ...)` matching sibling buttons in `MessageDetailView+Toolbar.swift`.
   - Call `store.client.aiCompleteText(system:prompt:scenario:"analysis",outputLanguage:...,responseFormat:"json",glossary:...)` when `store.settings.ai.enabled` is true (forwarding matched terms from `TranslationGlossaryStore.shared`); fall back cleanly to `makeDemoReport` in demo/unconfigured mode or when user triggers Demo preview.
5. **`MessageDetailView+Toolbar.swift` (`PlumeApp`)**:
   - Add `ReaderDecisionMatrixButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })` in `detailActionSharing(_:)` right next to `ThreadFactDriftAuditorButtonView`. Keep total file lines well below 800 (currently 447 lines).

## Self-Review Checklist (No Compilation / No Test Commands)
- [ ] All 7 paths strictly match `owned_paths` and zero other files were touched.
- [ ] Every Swift file is ≤ 800 lines; zero third-party imports; explicit module imports (`PlumeModels`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`).
- [ ] Real `ai.complete_text` integration passes `scenario: "analysis"`, `responseFormat: "json"`, and `TranslationGlossaryStore` terms; `--demo` mode renders complete realistic bilingual decision matrix immediately without errors.
- [ ] All EN and ZH-Hans L10n keys are 100% paired and used consistently across UI.
