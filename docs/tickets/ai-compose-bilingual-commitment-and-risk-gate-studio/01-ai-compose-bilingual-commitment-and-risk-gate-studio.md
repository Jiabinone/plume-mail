# Ticket: Compose AI Bilingual Commitment, Over-Promise & Pre-Send Risk Gate Studio

- **ID**: `ai-compose-bilingual-commitment-and-risk-gate-studio-01`
- **Spec**: `docs/specs/ai-compose-bilingual-commitment-and-risk-gate-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeComposeKit/ComposeCommitmentGateModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeCommitmentGateL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeCommitmentGateEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeCommitmentGateButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeCommitmentGateCardsView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeCommitmentGateStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (modify)

## Fast-Dev Mode Rules (Mandatory)
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收由每 3 轮的验收轮统一集中执行）。
- 严禁写入任何真实 API Key；每个新增/修改的 `.swift` 文件严格保持 **≤ 800 行**（建议单文件 300–650 行），严禁引入第三方依赖，严禁修改 `PlumeModels` 或 `PlumeAppCore`，严格使用 Swift 6 `package` 访问修饰符与 `Sendable`，保证 EN 与 `zh-Hans` 本地化字典键 100% 对称。

## Implementation Plan

### 1. `PlumeComposeKit` — Models, L10n & Engine
1. **`ComposeCommitmentGateModels.swift`**:
   - `package enum CommitmentRiskCategory: String, CaseIterable, Identifiable, Codable, Sendable` (`all`, `liabilityWarranty`, `pricingScope`, `deadlineTimezone`, `authorityApproval`, `factMismatch`).
   - `package enum CommitmentRiskSeverity: String, Codable, Sendable` (`high`, `medium`, `low`).
   - `package enum CommitmentGateVerdict: String, Codable, Sendable` (`safe`, `caution`, `highRisk`).
   - `package struct CommitmentRiskFinding: Identifiable, Equatable, Codable, Sendable`:
     - `id: String`, `category: CommitmentRiskCategory`, `severity: CommitmentRiskSeverity`, `originalQuote: String`, `riskTitle: String`, `bilingualRiskExplanation: String`, `saferReplacement: String`, `backTranslation: String`, `isAppliedByDefault: Bool`, `isFromAi: Bool`.
   - `package struct CommitmentCaveatFooter: Equatable, Codable, Sendable`:
     - `targetLanguageText: String`, `nativeBackTranslation: String`.
   - `package struct ComposeCommitmentGateReport: Equatable, Codable, Sendable`:
     - `riskScore: Int` (`0...100`), `verdict: CommitmentGateVerdict`, `draftLanguageCode: String`, `executiveSummary: String`, `findings: [CommitmentRiskFinding]`, `fullSafeDraftBody: String`, `fullSafeDraftBackTranslation: String`, `caveatFooter: CommitmentCaveatFooter?`, `isAiEnriched: Bool`, `generatedAt: Date`.
2. **`ComposeCommitmentGateL10n.swift`**:
   - `package enum ComposeCommitmentGateL10n` with 100% symmetric `en` and `zh-Hans` dictionaries (`string(_:localeCode:)` and `format(_:localeCode:_:)`), covering toolbar label/badge/tooltip, risk verdict pills, category tabs, KPI cards, finding toggle labels, original vs safer diff headers, back-translation label, caveat footer toggle, apply/copy/demo buttons, and AI loading/error copy.
3. **`ComposeCommitmentGateEngine.swift`**:
   - `stripQuotedAndSignature(_ body: String) -> String`: strips quoted lines starting with `>` / `On ... wrote:` / `-----Original Message-----` and standard `-- ` signature footers so only fresh authored content is audited.
   - `localScan(subject: String, body: String, suggestedLanguage: TranslationTargetLanguage?, localeCode: String) -> ComposeCommitmentGateReport`:
     - Detects hard liability/warranty terms (`guarantee`, `warrant`, `indemnify`, `binding`, `unconditionally`, `100% uptime`, `承诺`, `保证`, `无条件`, `保証`), unconditional pricing (`free of charge`, `no extra cost`, `all-inclusive`, `fixed forever`, `免费`, `全包`), timezone-less deadlines (`by Friday`, `by Monday`, `by EOD`, `within 24 hours`, `tomorrow afternoon`, `本周五前`, `明天前` lacking UTC/GMT/CST/EST/PST/CET/JST/SGT), authority over-commitments (`approved as final`, `waive all claims`, `exclusive rights`, `最终确认`, `放弃追索`), and subject-vs-body currency/amount mismatches.
     - Computes deterministic `riskScore` (`high = +28`, `medium = +16`, `low = +8`, clamped `0...100`) and `verdict` (`>= 50: .highRisk`, `>= 20: .caution`, else `.safe`).
     - Suggests deterministic conditioned replacements and localized caveat footer as immediate baseline.
   - `applySelectedFindings(to body: String, findings: [CommitmentRiskFinding], selectedIds: Set<String>, appendCaveat: CommitmentCaveatFooter?) -> String`: safely replaces matched quotes in `body` (case-insensitive range match fallback) and appends optional caveat footer without duplicating it.
   - `buildAiPrompt(subject: String, body: String, localReport: ComposeCommitmentGateReport, draftLanguageCode: String, outputLocaleCode: String, glossaryEntries: [TranslationGlossaryEntry]) -> (system: String, user: String)`:
     - Instructs strict JSON output matching `ComposeCommitmentGateReport` fields while honoring locked glossary terms.
   - `parseAiResponse(_ rawText: String, fallback: ComposeCommitmentGateReport, localeCode: String) -> ComposeCommitmentGateReport?`:
     - Strips markdown fences, parses outermost `{...}`, merges gracefully with fallback, sets `isAiEnriched = true`.
   - `buildDemoReport(subject: String, body: String, localeCode: String) -> ComposeCommitmentGateReport`:
     - Returns a high-impact cross-border proposal demo audit (4 realistic findings across `liabilityWarranty`, `pricingScope`, `deadlineTimezone`, `factMismatch`, plus full conditioned draft, native back-translation, and bilingual caveat footer).

### 2. `PlumeComposeUI` — Trigger Button, Cards & Studio Sheet
1. **`ComposeCommitmentGateButtonView.swift`**:
   - Follows exact `ComposeDiplomaticLadderButtonView` pill styling and compact density support (`compact: Bool`, `onDraftMutated: () -> Void`).
   - Uses SF Symbol `"shield.lefthalf.filled.badge.checkmark"` (or `"exclamationmark.shield"` when high risk), shows live deterministic risk badge count when `localReport.findings.count > 0` (`palette.accentDanger` for `highRisk`, `palette.accentWarning` for `caution`), and opens `ComposeCommitmentGateStudioSheetView` via `.sheet(isPresented: $showStudioSheet)`.
2. **`ComposeCommitmentGateCardsView.swift`**:
   - `CommitmentRiskFindingCardView`: Atelier `PlumeGlassCard` with severity accent bar, toggle switch (`Include Fix`), category pill, `Original Phrase` (struck/tinted) → `Safer Conditioned Wording` (highlighted), bilingual risk rationale, and collapsible/inline **Native Back-Translation** box.
   - `CommitmentSafeDraftPreviewCardView`: side-by-side or stacked preview of **Conditioned Draft** + **Native Back-Translation** + optional **Append Non-Binding Caveat Footer** toggle, with `Apply Selected Fixes`, `Apply Full AI Safe Draft`, and `Copy Safe Draft` actions.
3. **`ComposeCommitmentGateStudioSheetView.swift`**:
   - Modal sheet (`frame(width: 820, height: 620)`) with:
     - Header: title, verdict badge (`Safe` / `Caution` / `High Risk`), risk score gauge pill (`0–100`), **`Run Deep AI Gate` / `Re-Audit`** button (`ProgressView` + task cancel on dismiss), close button.
     - Category filter capsule bar (`All`, `Liability & Warranty`, `Pricing & Scope`, `Deadlines & Timezones`, `Authority`, `Fact Mismatch`).
     - Scrollable list of `CommitmentRiskFindingCardView` + `CommitmentSafeDraftPreviewCardView`.
     - Real AI path: calls `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)` and `store.client.aiCompleteText(system: prompt.system, prompt: prompt.user, scenario: "analysis", outputLanguage: aiLangCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)`. In `--demo` or when AI is disabled or draft is empty, provides `buildDemoReport` with a one-click **"Load Sample Risky Draft"** / **"Preview Demo Audit"** path so reviewers can immediately verify every interaction.
     - Applying fixes updates `store.composeState.body`, calls `onDraftMutated()`, shows toast via `store.showActionToast(...)`, and dismisses cleanly.

### 3. `PlumeApp` — Minimal Hook in `ComposeWindowView+Toolbar.swift`
- In `secondaryActionButtons(tier: ComposeFooterDensityTier)` right after `ComposeDiplomaticLadderButtonView(...)`, mount:
  ```swift
  ComposeCommitmentGateButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: {
      draftSaved = false
      scheduleDraftAutosave()
  })
  ```
- Verify `ComposeWindowView+Toolbar.swift` remains well below 800 lines (~552 lines).

## Acceptance Criteria (Code-Review Ready; Defer Compile/Test to QA Round)
- All 6 new Swift files in `PlumeComposeKit` / `PlumeComposeUI` use explicit imports, Swift 6 `package` visibility, `Sendable` types, and stay ≤ 800 lines.
- `ComposeWindowView+Toolbar.swift` mounts `ComposeCommitmentGateButtonView` cleanly without touching `ComposeWindowView+EditorAndActions.swift` or any occupied path.
- EN and `zh-Hans` keys in `ComposeCommitmentGateL10n` are 100% symmetric with zero raw user-facing strings.
- Real AI invocation uses `store.client.aiCompleteText` with glossary injection and defensive JSON parsing; `--demo` mode renders complete risk cards, toggles, caveat footer, and draft application with zero stub actions.