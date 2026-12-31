# Smart Mail Rules Conflict Auditor & Live Dry-Run Simulator

## Background & Problem
Plume Mail includes a powerful Smart Mail Rules engine with AI rule generation, 6 curated rule templates, and JSON import/export (`SettingsView+Rules.swift`). As users accumulate multiple rules, two high-frequency automation pain points emerge:
1. **Silent Conflicts & Shadowing**: Importing templates or authoring overlapping rules easily introduces duplicate rules, earlier `stopProcessing` rules that silently shadow later rules, or contradictory actions (`archive` vs `delete`, `markRead` vs `markUnread`, conflicting `moveToFolder` / `setCategory` targets).
2. **Blind Debugging**: Users cannot dry-run a sample email (or their currently selected inbox email) through their ordered rule pipeline to verify which rules fire, where `stopProcessing` halts execution, and what final state (folder, category, labels, read/star/archive/delete) will be applied.

## Goals
1. **Static Rule-Set Conflict & Shadowing Auditor**: Continuously analyze `store.mailRules` in 0ms on the client to surface duplicates, `stopProcessing` shadowing, contradictory actions, and invalid/no-op enabled rules—with one-click jump to edit the offending rule.
2. **Interactive Dry-Run Pipeline Simulator**: Provide an inline, collapsible simulator card in **Settings → Rules** (`--open-settings rules`) where users can enter a sender/subject/attachment test case, click **"Use Selected Email"** to populate from the currently selected message, or pick a built-in demo preset, and immediately inspect the ordered rule trace and final resulting state.
3. **Zero Backend Overhead & Full Determinism**: Mirror `crates/plume-core/src/rules.rs` condition/action evaluation semantics cleanly in pure Swift (`PlumeModels`), requiring zero daemon RPC changes or network calls.

## Architecture & Module Breakdown

### 1. Pure-Swift Auditor & Simulator Engine (`apple/Sources/PlumeModels/MailRuleAuditor.swift`)
- `MailRuleAuditSeverity`: `.error`, `.warning`, `.info`.
- `MailRuleAuditKind`:
  - `.duplicateRule(primaryRuleId: String, duplicateRuleId: String)`
  - `.shadowedByStopProcessing(blockerRuleId: String, shadowedRuleId: String)`
  - `.conflictingActions(firstRuleId: String, secondRuleId: String, conflictDetailKey: String)`
  - `.emptyOrNoopRule(ruleId: String)`
- `MailRuleAuditFinding: Identifiable, Equatable, Sendable` & `MailRuleAuditReport: Equatable, Sendable`.
- `MailRuleSimulationSample: Equatable, Sendable`: `fromAddress`, `fromName`, `subject`, `snippet`, `hasAttachment`, `accountId`, `isVip`.
- `MailRuleSimulationStep: Identifiable, Equatable, Sendable`: `ruleId`, `ruleName`, `outcome` (`.matched`, `.notMatched`, `.skippedAfterStop`, `.disabled`), `appliedActionSummaries: [String]`, `stoppedProcessing: Bool`.
- `MailRuleSimulationOutcome: Equatable, Sendable`: `steps: [MailRuleSimulationStep]`, `matchedCount: Int`, `finalFolder: String?`, `finalCategory: String?`, `addedLabels: [String]`, `markRead: Bool?`, `star: Bool?`, `archive: Bool`, `delete: Bool`, `stoppedByRuleName: String?`.
- `MailRuleAuditor`:
  - `static func audit(rules: [MailRule]) -> MailRuleAuditReport`
  - `static func simulate(rules: [MailRule], sample: MailRuleSimulationSample) -> MailRuleSimulationOutcome`
  - `static func demoPresets(localeCode: String) -> [(title: String, sample: MailRuleSimulationSample)]`

### 2. EN/ZH Localization (`apple/Sources/PlumeModels/MailRuleAuditorL10n.swift`)
- Complete EN and ZH-Hans copy for audit health badges, finding explanations, simulator inputs, preset buttons, step outcomes, and final-state pills, verified by unit tests.

### 3. Atelier Settings Card (`apple/Sources/PlumeApp/Views/RulesAuditorAndSimulatorView.swift`)
- Embedded cleanly inside `RulesSettingsTab` (`SettingsView+Rules.swift`):
  - **Health Audit Strip**: Shows green *"No rule conflicts"* or amber *"N issues found"* badge; expands to list each finding with severity icon, explanation, and **"Edit Rule"** button calling `store.openEditRuleEditor(rule)`.
  - **Dry-Run Simulator Disclosure/Panel**: Compact Sender + Subject + Has Attachment controls, **"Use Selected Email"** button (when `store.selectedDetail != nil`), and 2 quick demo sample chips; renders live 0ms rule-by-rule trace and a **"Predicted Outcome"** pill bar.
- Minimal ~12-line embed in `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift` (stays ~406 lines, well below 800).

## Verification Plan
- Unit tests in `apple/Tests/PlumeModelsTests/MailRuleAuditorTests.swift` covering duplicate detection, `stopProcessing` shadowing, contradictory actions, no-op enabled rules, `all` vs `any` matching, `stopProcessing` short-circuiting, final outcome aggregation, and EN/ZH L10n parity.
- Compile check via `swift build --package-path apple` and targeted test via `swift test --package-path apple --filter MailRuleAuditorTests --disable-xctest`.
- Visual QA on `--demo --open-settings rules` (Light/Dark × EN/ZH).
