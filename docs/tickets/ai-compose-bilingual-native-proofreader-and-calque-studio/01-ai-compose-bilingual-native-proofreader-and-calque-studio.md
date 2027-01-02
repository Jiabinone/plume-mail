# Ticket: ai-compose-bilingual-native-proofreader-and-calque-studio-01

## Objective
Implement the **Compose AI Native-Fluency Proofreader, L1-Interference & Honorifics Studio** end-to-end across `PlumeComposeKit`, `PlumeComposeUI`, and `ComposeWindowView+Toolbar.swift`.

## Strict Fast-Mode & Hygiene Constraints
- **极速零编译模式**：严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。专注一次写出高质量、可编译、符合 Swift 6 严格并发的生产代码。
- **文件行数红线**：每个新建 `.swift` 文件严格控制在 220–600 行（严禁超过 800 行）；`ComposeWindowView+Toolbar.swift` 仅新增 ≤ 6 行入口代码。
- **零第三方依赖**：仅使用 Apple 原生框架及现有 `PlumeModels` / `PlumeClient` / `PlumeAppCore` / `PlumeComposeKit` / `PlumeComposeUI`。
- **严禁写入真实 API Key**：所有 AI 请求统一走 `store.client.aiCompleteText(...)`。

## Owned Paths (Do Not Edit Outside These Files)
1. `apple/Sources/PlumeComposeKit/ComposeNativeProofreaderModels.swift` (new)
2. `apple/Sources/PlumeComposeKit/ComposeNativeProofreaderL10n.swift` (new)
3. `apple/Sources/PlumeComposeKit/ComposeNativeProofreaderEngine.swift` (new)
4. `apple/Sources/PlumeComposeUI/Views/ComposeNativeProofreaderButtonView.swift` (new)
5. `apple/Sources/PlumeComposeUI/Views/ComposeNativeProofreaderCardsView.swift` (new)
6. `apple/Sources/PlumeComposeUI/Views/ComposeNativeProofreaderStudioSheetView.swift` (new)
7. `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit: add button in `secondaryActionButtons(tier:)`)

## Implementation Plan

### 1. `PlumeComposeKit` Models, Localization & Engine (`public`, `Sendable`)
- **`ComposeNativeProofreaderModels.swift`**:
  - `public enum ProofreadIssueCategory: String, CaseIterable, Codable, Sendable, Identifiable` — `all`, `l1Calque`, `grammar`, `honorificRegister`, `falseFriend`, `punctuationFlow` (with SF Symbol icon names).
  - `public enum ProofreadSeverity: String, Codable, Sendable, Comparable` — `critical`, `moderate`, `polish`.
  - `public enum WriterNativeBackground: String, CaseIterable, Codable, Sendable, Identifiable` — `auto`, `chinese`, `japanese`, `english`, `german`, `french`, `korean`.
  - `public enum TargetRegisterProfile: String, CaseIterable, Codable, Sendable, Identifiable` — `intlBusiness`, `usExecutive`, `ukFormal`, `japaneseKeigo`, `germanSie`, `frenchVous`, `chineseBusiness`.
  - `public struct FluencyAxisScores: Codable, Sendable, Equatable` — `overall`, `grammar`, `idiomaticity`, `honorificConsistency`, `naturalFlow` (each `0...100`).
  - `public struct ProofreadSpanFinding: Codable, Sendable, Identifiable, Equatable` — `id`, `category`, `severity`, `originalText`, `suggestedText`, `whyNativeNotices`, `nativeRuleTag`, `isAppliedByDefault`.
  - `public struct ProofreadFactGuardResult: Sendable, Equatable` — `isSafe`, `missingTokens`, `addedTokens`.
  - `public struct ComposeNativeProofreadReport: Codable, Sendable, Equatable` — `scores`, `detectedLanguage`, `summaryVerdict`, `findings`, `fullNativeRewrite`, `isAiAudited`, `isDemoData`.
- **`ComposeNativeProofreaderL10n.swift`**:
  - Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) strings covering toolbar label/badge/tooltip, L1 & register selectors, 4 fluency axis labels, category chips, severity badges, Before/After labels, fact-guard warnings, privacy local-only gate, apply/undo buttons, and toasts.
- **`ComposeNativeProofreaderEngine.swift`**:
  - `stripQuotedAndSignature(_ body: String) -> (editable: String, suffix: String)`: Splits off `-- \n` signatures and `>` / `On ... wrote:` quoted blocks so surgical edits never touch quoted thread history.
  - `localScan(...) -> ComposeNativeProofreadReport`: Zero-latency detector for common L1 interference phrases (`"please kindly"`, `"do the needful"`, `"looking forward to receive"`, `"according to your requirement"`, `"revert back"`, `"sorry to trouble you"`, `"discuss about"`, `"reply you"`, duplicate adjacent words, German `Sie`/`du` mixing, French `vous`/`tu` mixing, Japanese upward `ご苦労様`).
  - `buildProofreadPrompts(...) -> (system: String, prompt: String)`: Instructs Responses API to return strict JSON with 4-axis fluency scores, exact verbatim `original_text` spans from the draft, idiomatic `suggested_text`, bilingual `why_native_notices`, `native_rule_tag`, and a cohesive `full_native_rewrite`, strictly forbidding alterations to numbers, currencies, dates, names, or URLs.
  - `parseAiResponse(...) -> ComposeNativeProofreadReport?`: Strips markdown fences, parses tolerant JSON, validates that finding spans are non-empty, clamps scores `0...100`.
  - `verifyFactPreservation(original:candidate:) -> ProofreadFactGuardResult`: Extracts numbers, currencies, percentages, dates, URLs, and email addresses to verify zero factual drift.
  - `applySelectedFixes(to fullBody: String, findings: [ProofreadSpanFinding], selectedIds: Set<String>) -> String` and `applyFullRewrite(to fullBody: String, rewrite: String) -> String`: Safely replaces editable body while preserving `suffix`.
  - `demoReport(...)`: Realistic bilingual demo proofreading showcase covering L1 calque, grammar preposition slip, false friend, and honorific register polish.

### 2. `PlumeComposeUI` Views (`package`, Plume Atelier design)
- **`ComposeNativeProofreaderButtonView.swift`**:
  - Follows the exact compact pill pattern of `ComposeCommitmentGateButtonView.swift` (`systemImage: "text.badge.checkmark"`), running `ComposeNativeProofreaderEngine.localScan(...)` to display a subtle count pill when local findings exist, and opening `ComposeNativeProofreaderStudioSheetView`.
- **`ComposeNativeProofreaderCardsView.swift`**:
  - 4-Axis Fluency Scorecard (`overall` ring/badge + 4 compact horizontal progress meters for Grammar / Idiomaticity / Honorifics / Flow).
  - Span Finding Card with checkbox toggle, category + severity pills, inline red-tinted `originalText` → green-tinted `suggestedText` comparison, bilingual `whyNativeNotices` explanation, and `nativeRuleTag` badge.
  - Live Draft Preview & Fact-Guard Card showing the merged output and green `Fact-Safe` or amber `Check Numbers/Dates` badge.
- **`ComposeNativeProofreaderStudioSheetView.swift`**:
  - `840×640` modal sheet with L1 background & Target Register menus, "Run AI Deep Proofread" button (`store.client.aiCompleteText(system:prompt:scenario:"polish", outputLanguage:localeCode, responseFormat:"json")`), privacy local-only block banner (matching `ComposeCommitmentGateStudioSheetView`), category filter chips, Select All / Critical Only / Clear buttons, scrollable finding cards + live preview, and footer bar with `Restore Original` (after apply), `Copy Corrected Text`, `Apply Full Native Rewrite`, and primary `Apply Selected Fixes (N)` (updates `store.composeState.body`, calls `onDraftMutated()`, and shows toast).

### 3. `PlumeApp` Integration
- **`apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift`**:
  - In `secondaryActionButtons(tier:)`, add `ComposeNativeProofreaderButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` right after `ComposeCommitmentGateButtonView`.

## Acceptance Criteria (Verified in Next QA Round)
- Compose footer toolbar displays the Native Proofreader button (adapting gracefully across `ViewThatFits` regular/compact/overflow tiers).
- Opening the studio sheet in `--demo` mode immediately displays the 4-axis fluency scorecard, categorized L1-interference/grammar/honorific finding cards, and live preview in both `--lang zh-Hans` and `--lang en`.
- Toggling finding checkboxes updates the live preview and fact-guard badge in real time; clicking `Apply Selected Fixes` updates the Compose draft cleanly without corrupting signatures/quoted blocks; `Restore Original` reverts the edit.
- With live AI enabled (and not blocked by local-only privacy toggle), clicking Run AI Deep Proofread calls `ai.complete_text` (Responses API) and renders structured findings from the real model.
