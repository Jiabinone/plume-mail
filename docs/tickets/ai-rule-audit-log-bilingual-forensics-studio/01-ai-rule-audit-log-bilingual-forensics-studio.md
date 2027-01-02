# Ticket 01: AI Rule Audit Log Bilingual Forensics & Safe-Tightening Studio

## Goal
在 `PlumeTriageKit` 与 `PlumeTriageUI` 中完整实现 `docs/specs/ai-rule-audit-log-bilingual-forensics-studio.md`，为 `RuleExecutionLogView` 赋能 AI 命中法证、误伤预警、外语命中主题翻译、Fact Guard 校验与一键安全规则收敛。

## Owned Paths (Strict)
- `apple/Sources/PlumeTriageKit/RuleAuditAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/RuleAuditAiEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/RuleAuditAiL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleAuditAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleAuditAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleExecutionLogView+AiForensics.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/RuleExecutionLogView.swift` (edit minimal hooks)
- `docs/specs/ai-rule-audit-log-bilingual-forensics-studio.md` (already written by orchestrator)
- `docs/tickets/ai-rule-audit-log-bilingual-forensics-studio/01-ai-rule-audit-log-bilingual-forensics-studio.md` (already written by orchestrator)

## Implementation Plan
1. **Domain Models (`RuleAuditAiModels.swift`)**
   - Define `RuleAuditAiSeverity` (`criticalMisroute`, `noisyOvermatch`, `multilingualGap`, `deadRule`, `healthy`), `RuleAuditAiFinding` (`id`, `ruleId`, `ruleName`, `severity`, `sampleSubject`, `translatedSubject`, `fromAddr`, `actionsSummary`, `hitCount`, `explanation`, `recommendedAction`), `RuleAuditAiPatchProposal` (`id`, `ruleId`, `ruleName`, `title`, `rationale`, `beforeSummary`, `afterSummary`, `addSubjectKeywords`, `disableDeleteToArchive`, `requireMatchAll`, `applied`), `RuleAuditAiFactCheck`, and `RuleAuditAiReport`.
   - All models conform to `Codable, Sendable, Equatable` (and `Identifiable` where needed).

2. **Forensic Analyzer, Prompt/Parser, Patch Applier & Cache (`RuleAuditAiEngine.swift`)**
   - Implement FNV-1a 64-bit cache key (`rule_audit_ai_forensics_v1_<hex>`) over `entries` (top 40), `hitStats`, `rules` signature, `AppLanguage`, and `TranslationGlossaryEntry.fingerprint(for:)`, plus 6-hour TTL SQLite KV envelope encode/decode.
   - Implement `analyzeLocally(entries:hitStats:rules:vipAddresses:localeCode:isDemo:)` detecting:
     - destructive/archive actions hitting VIP senders or invoice/contract/OTP/security keywords across EN/ZH/JA/DE;
     - over-broad rules accounting for a dominant spike of hits with broad conditions;
     - single-language keyword rules operating on multilingual subjects;
     - enabled rules with zero logged hits when logs exist.
   - Implement `buildForensicsPrompt(...)` and resilient `parseForensicsResponse(...)` + `verifyFacts(report:entries:hitStats:rules:)` verifying cited `ruleId`s and hit counts against real data.
   - Implement pure `applyProposal(_ proposal: RuleAuditAiPatchProposal, to rule: MailRule) -> MailRule` safely updating real `MailRule` properties (inspect existing `MailRule` definition in `PlumeModels` before writing to guarantee exact field names and enum cases!).
   - Implement `buildMarkdownReport(report:targetLanguage:localeCode:)` and rich EN/ZH-Hans `demoReport(entries:rules:localeCode:)`.

3. **Localization (`RuleAuditAiL10n.swift`)**
   - Provide `public enum RuleAuditAiL10n: Sendable` with 100% key parity across `en` and `zhHans`.

4. **RuleExecutionLogView Hooks & Orchestration (`RuleExecutionLogView.swift` & `RuleExecutionLogView+AiForensics.swift`)**
   - In `RuleExecutionLogView.swift`, add minimal `@State` hooks (`showAiDrawer`, `showAiStudio`, `aiReport`, `isRunningAiForensics`, `aiError`, `applyingPatchIds`, `appliedPatchIds`), add a compact AI Forensics toggle pill in `headerAccessory`, render `RuleAuditAiDrawerView` above/beside the log list when expanded, and present `RuleAuditAiStudioSheetView`. Keep `RuleExecutionLogView.swift` ≤ 650 lines.
   - In `RuleExecutionLogView+AiForensics.swift`, wire 6h SQLite KV cache + `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` with `TranslationGlossaryStore.shared.rpcGlossaryParams`, fallback cleanly to deterministic/demo report when offline/`--demo`, wire `focusRuleInAuditLog(ruleId:)` to set `selectedRuleId`, and wire `applyPatchProposal(_:)` calling `await store.saveMailRule(updatedRule)` with real feedback banner!

5. **Drawer & Studio Views (`RuleAuditAiDrawerView.swift`, `RuleAuditAiStudioSheetView.swift`)**
   - `RuleAuditAiDrawerView`: Compact Atelier drawer showing severity KPI pills, Fact Guard badge, top 2–3 findings with bilingual translated subject + 1-click "Filter Rule" button, and "Open Forensics Studio" CTA.
   - `RuleAuditAiStudioSheetView` (780×580): Severity filter bar, Anomaly Trace list with bilingual subject/action decoding, Safe Rule Tightener tab with Before/After diff cards + 1-click Apply Refinement button (updating real `MailRule` via `store.saveMailRule`), and 7-language Markdown Governance Report generator with Copy action.
   - Respect `palette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion.adaptive`, and Swift 6 concurrency.

## Fast Dev Mode & Quality Constraints
- **极速零编译模式**：严禁编写单元测试文件，严禁执行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- 务必先读取 `PlumeModels` 中 `MailRule` 的精确结构体与动作/条件枚举定义，确保 `applyProposal` 100% 类型安全可编译。
- 所有新建/修改文件严格 ≤ 800 行，严禁写入真实 API Key，保证 EN/ZH 键完全对称及 `--demo` 开箱可用。
