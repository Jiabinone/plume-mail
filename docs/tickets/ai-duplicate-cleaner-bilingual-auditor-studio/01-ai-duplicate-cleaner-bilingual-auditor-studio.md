# Ticket 01: AI Duplicate Cleaner Bilingual Safety Auditor Studio

## Goal
在 `PlumePrivacyKit` 与 `PlumePrivacyUI` 中端到端实现 `docs/specs/ai-duplicate-cleaner-bilingual-auditor-studio.md` 规格，为 `DuplicateCleanerCardView` 补齐 AI 语义与双语安全审计、外语主题术语锁翻译、Fact Guard 校验、Safe-Only 安全批量清理与 7 语种审计报告导出工作室。

## Owned Paths (Strict)
- `apple/Sources/PlumePrivacyKit/DuplicateCleanerAiModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/DuplicateCleanerAiEngine.swift` (new)
- `apple/Sources/PlumePrivacyKit/DuplicateCleanerAiL10n.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/DuplicateCleanerAiDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/DuplicateCleanerAiStudioSheetView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/DuplicateCleanerCardView+AiAuditor.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/DuplicateCleanerCardView.swift` (edit minimal hooks)
- `docs/specs/ai-duplicate-cleaner-bilingual-auditor-studio.md` (already written by orchestrator)
- `docs/tickets/ai-duplicate-cleaner-bilingual-auditor-studio/01-ai-duplicate-cleaner-bilingual-auditor-studio.md` (already written by orchestrator)

## Implementation Plan
1. **Domain Models (`DuplicateCleanerAiModels.swift`)**
   - Define `DuplicateAiSafetyVerdict` (`safeToPurge`, `reviewDivergence`, `bilingualOrContextKeep`, `legalOrStarredHold`), `DuplicateAiGroupFinding` (carrying `dedupKey`, `verdict`, `translatedSubject`, `detectedLanguage`, `rationale`, `canonicalKeepNote`, `divergenceFlags`, `redundantCount`, `reclaimableBytes`), `DuplicateAiFactCheck` (`passed`, `verifiedGroupCount`, `verifiedReclaimableBytes`, `warnings`), and `DuplicateAiAuditReport` (`headline`, `executiveSummary`, `findings`, `safeRedundantMessageIds`, `safeReclaimableBytes`, `heldGroupCount`, `factCheck`, `isFromCache`, `isDemoFallback`, `generatedAtTs`).
   - All types conform to `Codable, Sendable, Equatable` (and `Identifiable` where used in SwiftUI lists).

2. **Deterministic Analyzer, Prompt/Parser, Cache & Demo Engine (`DuplicateCleanerAiEngine.swift`)**
   - Implement FNV-1a 64-bit cache key (`dup_cleaner_ai_audit_v1_<hex>`) incorporating all `DuplicateMessageGroup` dedup keys, copy sizes, starred flags, `AppLanguage`, and `TranslationGlossaryEntry.fingerprint(for:)`, plus 6-hour TTL JSON envelope encode/decode (`encodeCache` / `decodeCache`).
   - Implement `analyzeLocally(report:localeCode:isDemo:)` inspecting size delta (>5% or >2KB), starred redundant copies, cross-account/folder divergence, legal/invoice/contract keywords (EN/ZH/JA/DE), and non-UI language subjects to produce deterministic baseline verdicts.
   - Implement `buildAuditPrompt(report:localeCode:glossary:)` and resilient `parseAuditResponse(_:fallbackReport:report:localeCode:)` that strips markdown fences, parses JSON, runs `verifyFacts(report:source:)` (ensuring every finding maps to a real `dedupKey` and recomputing exact `safeRedundantMessageIds` and `safeReclaimableBytes` from source `DuplicateScanReport`), and falls back gracefully if JSON is malformed.
   - Implement `buildMarkdownReport(audit:source:targetLanguage:localeCode:)` and `demoAuditReport(for:localeCode:)` (supporting both real demo `DuplicateScanReport` and synthetic multilingual fallback groups if empty).

3. **Localization (`DuplicateCleanerAiL10n.swift`)**
   - Provide `public enum DuplicateCleanerAiL10n: Sendable` with complete, 100% key-identical `en` and `zhHans` dictionaries covering drawer, verdicts, fact guard, studio tabs, confirmation dialogs, copy/export feedback, and accessibility labels.

4. **Card Hooks & Live AI Orchestration (`DuplicateCleanerCardView.swift` & `DuplicateCleanerCardView+AiAuditor.swift`)**
   - Add minimal `@State` hooks in `DuplicateCleanerCardView.swift` (`showAiDrawer`, `showAiStudio`, `aiAuditReport`, `isRunningAiAudit`, `aiAuditError`, `showSafeCleanConfirm`), add a compact Atelier AI Audit trigger button in `headerAccessory` (avoiding title truncation by keeping labels concise), render `DuplicateCleanerAiDrawerView` cleanly inside the card body when toggled, and attach `.sheet(isPresented: $showAiStudio)`.
   - In `DuplicateCleanerCardView+AiAuditor.swift`, implement `runAiDuplicateAudit(forceRefresh:)`: check 6h SQLite KV cache via `store.client.getTranslationCache`, invoke `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` with `TranslationGlossaryStore.shared.rpcGlossaryParams` (and fall back cleanly to deterministic/demo report when offline or in `--demo`), persist non-demo results via `store.client.setTranslationCache`, and expose `cleanSafeVerifiedGroups()` calling existing `performCleanup(messageIds:)`.

5. **Drawer & Modal Studio Views (`DuplicateCleanerAiDrawerView.swift`, `DuplicateCleanerAiStudioSheetView.swift`)**
   - `DuplicateCleanerAiDrawerView`: Plume Atelier card with verdict summary pills (`Safe`, `Review`, `Hold`), Fact Guard verification badge, top flagged group previews with bilingual translated subjects, `Clean Safe Only` CTA, and `Open Audit Studio` button.
   - `DuplicateCleanerAiStudioSheetView` (780×580): Header with refresh/demo/cache pills, KPI strip, filter segmented pills, scrollable group-by-group Keep vs Redundant side-by-side cards with toggleable safe-selection checkboxes, single-group safe clean action, and a Bilingual Audit Report panel supporting 7 `TranslationTargetLanguage` choices (on-demand translation via `aiTranslateText` + Glossary) and 1-click Copy Markdown.
   - Respect `palette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion.adaptive(..., reduceMotion:)`, and Swift 6 strict concurrency (`Sendable` / `@MainActor`).

## Fast Dev Mode & Quality Constraints
- **极速零编译模式**：严禁编写单元测试文件，严禁执行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- 严格自检所有新建/修改 Swift 文件均 ≤ 800 行（`DuplicateCleanerCardView.swift` 保持 ≤ 550 行），import 精确且无 `@_exported import`，Swift 6 并发与类型签名 100% 匹配现有 `PlumeModels`/`PlumeAppCore`/`PlumePrivacyKit` 接口。
- 严禁留任何假按钮、占位 stub 或真实 API Key；确保 EN/ZH-Hans 键完全对称且 `--demo` 下展示完整可用。
