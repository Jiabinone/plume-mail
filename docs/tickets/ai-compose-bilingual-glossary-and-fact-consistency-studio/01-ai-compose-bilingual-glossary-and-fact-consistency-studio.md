# Ticket: Compose AI Glossary Compliance, Source-Thread Fact Reconciliation & Bilingual Consistency Studio

- **ID**: `ai-compose-bilingual-glossary-and-fact-consistency-studio-01`
- **Spec**: `docs/specs/ai-compose-bilingual-glossary-and-fact-consistency-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## 极速零编译模式约束（必须严格遵守）
- 本轮为**非验收轮极速零编译模式**：**严禁编写任何单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
- 请务必静态核对 Swift 6 并发安全（`Sendable` / `@MainActor`）、显式 `import`（严禁添加 `@_exported import`）、类型签名完全匹配现有 `AppStore` / `PlumeClient` / `TranslationGlossaryStore`、单文件严格 ≤ 800 行、EN/ZH 双语键 100% 对称且具备完整 `--demo` 体验。

## Owned Paths（严禁修改此列表之外的任何文件）
- `apple/Sources/PlumeComposeKit/ComposeConsistencyAuditModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeConsistencyAuditL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeConsistencyAuditEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeConsistencyAuditButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeConsistencyAuditCardsView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeConsistencyAuditStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit: ~4 lines in `secondaryActionButtons(tier:)`)

## Implementation Plan
1. **`ComposeConsistencyAuditModels.swift` (`PlumeComposeKit`)**:
   - Define `Sendable` / `Identifiable` / `Equatable` models:
     - `ConsistencyFindingCategory: String, CaseIterable, Identifiable, Sendable` (`glossaryDrift`, `factMismatch`, `conventionDrift`, `acronymClarity`)
     - `ConsistencyFindingSeverity: String, CaseIterable, Sendable` (`high`, `medium`, `low`)
     - `ConsistencyTargetField: String, Sendable` (`subject`, `body`)
     - `ConsistencyAuditFinding: Identifiable, Equatable, Sendable` (`id`, `category`, `severity`, `field`, `title`, `foundText`, `suggestedText`, `sourceReference: String?`, `bilingualRationale`, `isApplied: Bool = false`, `isDismissed: Bool = false`)
     - `ConsistencyGlossaryCandidate: Identifiable, Equatable, Sendable` (`id`, `sourceTerm`, `targetTerm`, `preserveOriginal: Bool`, `note`, `isLocked: Bool = false`)
     - `ConsistencyAuditSourceMode: String, Sendable` (`liveAi`, `localAndDemo`)
     - `ComposeConsistencyAuditReport: Equatable, Sendable` (`consistencyScore: Int`, `detectedDraftLanguage: String`, `summaryBilingual: String`, `glossaryCheckedCount: Int`, `factChecksCount: Int`, `findings: [ConsistencyAuditFinding]`, `glossaryCandidates: [ConsistencyGlossaryCandidate]`, `sourceMode: ConsistencyAuditSourceMode`, `auditedAt: Date`)
2. **`ComposeConsistencyAuditL10n.swift` (`PlumeComposeKit`)**:
   - Complete EN & ZH-Hans string dictionaries covering toolbar button/tooltip, sheet header, consistency score badge, category filters, severity badges, diff labels, source reference labels, Apply / Applied / Apply All / Dismiss / Lock to Glossary buttons, empty/error states, and toast messages.
3. **`ComposeConsistencyAuditEngine.swift` (`PlumeComposeKit`)**:
   - `runLocalPreAudit(subject:body:sourceDetail:glossaryEntries:localeCode:) -> [ConsistencyAuditFinding]`:
     - Checks enabled `TranslationGlossaryEntry` items against `subject` and `body` (e.g., if `preserveOriginal` is true and translated/altered case appears, or if `sourceTerm` appears untranslated when a `targetTerm` is locked in target language).
     - Extracts currency/amount tokens (e.g. `$12,500`, `€4,200`, `¥500,000`, `15%`) and ISO/explicit dates from `sourceDetail` vs draft to catch obvious digit mismatches.
     - Detects intra-draft convention drift: mixed US/UK pairs (`color`/`colour`, `organize`/`organise`, `analyze`/`analyse`, `center`/`centre`), mixed Chinese `您` and `你` in the same formal draft, or mixed Japanese polite (`です`/`ます`) vs plain (`である`/`だった`) endings.
   - `buildAiPrompt(subject:body:sourceDetail:glossaryEntries:localFindings:outputLanguage:)`: Crafts compact, strict-JSON prompt for `ai.complete_text` (`scenario: "compose"`, `responseFormat: "json"`).
   - `parseAiReport(rawJson:localFindings:glossaryCheckedCount:localeCode:)`: Fence-stripping tolerant JSON parser that merges/deduplicates AI findings with local deterministic findings and clamps `consistencyScore` to `0...100`.
   - `applyFinding(_:subject:body:) -> (subject: String, body: String, changed: Bool)` and `applyAllOpenFindings(_:subject:body:) -> (subject: String, body: String, appliedIds: Set<String>)`: Safe exact/case-tolerant span replacement without corrupting unrelated text.
   - `makeDemoReport(subject:body:sourceDetail:glossaryEntries:localeCode:)`: Runs `runLocalPreAudit` first; if the draft has findings, wraps them cleanly; otherwise enriches with a realistic cross-language demo audit (1 glossary drift, 1 currency/deadline fact mismatch vs replied email, 1 US/UK or 您/你 convention drift, plus 2 glossary lock candidates).
4. **`ComposeConsistencyAuditCardsView.swift`, `ComposeConsistencyAuditStudioSheetView.swift`, `ComposeConsistencyAuditButtonView.swift` (`PlumeComposeUI`)**:
   - Follow Atelier styling (`PlumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumeGlassCard`, `PlumeSubtlePillButton`, `PlumeMotion`).
   - Button matches sibling buttons in `ComposeWindowView+Toolbar.swift` (`secondaryActionButtons`), honoring `compact: Bool` and `onDraftMutated: () -> Void`.
   - Studio sheet displays:
     - Header with Consistency Score ring/badge (color-coded green/amber/red), Live AI vs Local+Demo badge, Glossary Checked count, Re-Run Audit button, and Close button.
     - Category filter pills (`All`, `Glossary`, `Facts`, `Style`, `Acronyms`) with live counts.
     - Scrollable finding cards with inline `foundText` (strikethrough danger tint) → `suggestedText` (success tint) diff pill, optional `Source Email / Glossary` reference box, bilingual rationale, and per-card `Apply` / `Dismiss` buttons.
     - Optional `Lock New Terms to Glossary` strip allowing 1-click persistence into `TranslationGlossaryStore.shared` (with visual `Locked` confirmation).
     - Sticky footer with `Apply All Fixes` (updates `store.composeState.subject` & `store.composeState.body` and invokes `onDraftMutated()`), `Copy Summary`, and status feedback.
   - Live AI call uses `store.client.aiCompleteText(system:prompt:scenario:"compose",outputLanguage:...,responseFormat:"json",glossary:...)` when `store.settings.ai.enabled` is true; otherwise falls back cleanly to `makeDemoReport`.
5. **`ComposeWindowView+Toolbar.swift` (`PlumeApp`)**:
   - Mount `ComposeConsistencyAuditButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `secondaryActionButtons(tier:)`. Keep file comfortably under 800 lines (currently 556 lines).

## Self-Review Checklist (No Compilation / No Test Commands)
- [ ] Only the 7 listed `owned_paths` were created or modified.
- [ ] Every Swift file is ≤ 800 lines; zero third-party packages; explicit module imports.
- [ ] `TranslationGlossaryStore.shared` APIs and `store.composeState` / `store.selectedDetail` properties match existing definitions accurately.
- [ ] Complete EN & ZH-Hans L10n symmetry and polished `--demo` fallback.
