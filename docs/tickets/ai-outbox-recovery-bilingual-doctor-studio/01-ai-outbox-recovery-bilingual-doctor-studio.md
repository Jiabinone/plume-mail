# Ticket: ai-outbox-recovery-bilingual-doctor-studio-01

## Goal
在 `OutboxRecoveryBannerView.swift`（`OutboxFailedSummaryBar` 与 `OutboxRecoveryDetailCard`）中实现「发件箱失败投递 AI 双语排障医生、安全重发护盾与跨语种致歉工作室」，将晦涩的 SMTP/API 发信失败转化为脱敏双语根因诊断、智能安全重发分流以及含回译核验的 7 语种客户致歉/IT 升级闭环。

## Spec Reference
- `docs/specs/ai-outbox-recovery-bilingual-doctor-studio.md`

## Owned Paths (Strict)
仅允许创建或修改以下文件，严禁触碰任何其他路径（尤其是 `RuleExecutionLogView*`、`RuleAuditAi*`、`BounceRecoverySheetView*`、`PlumeModels`、`PlumeAppCore`）：
- `apple/Sources/PlumeTriageKit/OutboxRecoveryAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/OutboxRecoveryAiEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/OutboxRecoveryAiL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/OutboxRecoveryBannerView.swift` (modify)
- `apple/Sources/PlumeTriageUI/Views/OutboxRecoveryBannerView+AiDoctor.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/OutboxRecoveryAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/OutboxRecoveryAiStudioSheetView.swift` (new)

## Implementation Checklist
1. **领域模型 (`OutboxRecoveryAiModels.swift`)**
   - 仅 `import Foundation` 与 `import PlumeModels`，所有类型声明 `public` 且满足 `Sendable & Codable & Equatable`。
   - 定义 `OutboxAiRecoveryVerdict`（`safeImmediateRetry`、`fixCredentialsFirst`、`shrinkOrRewriteFirst`、`verifyRecipientOrDns`）、`OutboxAiChecklistStep`、`OutboxAiFactCheck`（核验提取到的 SMTP/HTTP 状态码、`attempts`、收件人数及脱敏标记）、`OutboxAiTone`（`executiveConcise`/`warmApology`/`formalPartner`）、`OutboxAiExportLanguage`（`zhHans`/`en`/`ja`/`ko`/`de`/`fr`/`es`）、`OutboxAiCourtesyDraft`（含 `targetLanguage`、`subject`、`body`、`backTranslation`、`fidelitySummary`）、`OutboxRecoveryAiDiagnosis`。
2. **领域引擎 (`OutboxRecoveryAiEngine.swift`)**
   - 实现 `sanitizeDiagnosticText(_:)`：用正则/字符串规则脱敏 `Bearer ` token、Authorization header、疑似 OAuth/API key 与长 Base64 片段，返回 `(sanitized: String, redactedCount: Int)`。
   - 实现 `safeRetryableItemIds(from items: [OutboxItem]) -> [String]`：基于 `OutboxFailureCategory.classify` 筛选 `.networkTimeout` / `.serverTemporary` / `.rateLimited`（且 `attempts < 5`）等瞬时可安全重发项。
   - 实现 FNV-1a 64-bit 6h 缓存键与 JSON 编解码（纳入 `item.id`、`item.attempts`、脱敏错误指纹、`localeCode`、`glossaryFingerprint`）。
   - 实现确定性本地诊断 `analyzeLocally(item:localeCode:isDemo:)`、Responses API 提示词构造（分别支持诊断与指定语种/语气致歉信生成）与容错 JSON 解析器、`applyFactGuard` 事实守卫、7 语种致歉信与脱敏 IT 工单 Markdown 生成器及 `--demo` EN/ZH 完整样例。
3. **双语本地化 (`OutboxRecoveryAiL10n.swift`)**
   - 提供 100% EN / ZH-Hans 键对称的 `string(_:localeCode:)` 与 `format(_:localeCode:_:)`。
4. **Banner / Card 挂载与异步编排 (`OutboxRecoveryBannerView.swift` + `OutboxRecoveryBannerView+AiDoctor.swift`)**
   - 在 `OutboxRecoveryBannerView.swift` 添加 `import PlumeTriageKit`，注意保持文件 ≤ 640 行：
     - 在 `OutboxFailedSummaryBar` 中当存在混合失败项（`safeRetryableIds.count > 0 && safeRetryableIds.count < failedCount`）时显示紧凑 `AI Safe-Retry (N)` 胶囊按钮，点击逐条调用 `store.retryFailedOutbox(id:)` 仅重发安全项；
     - 在 `OutboxRecoveryDetailCard` 中增加可折叠 `AI Doctor` 按钮、抽屉插槽与 `OutboxRecoveryAiStudioSheetView` sheet 绑定（操作按钮行保持整洁不溢出/不截断标题），在 `.onChange(of: item.id)` 时同步重置当前项的抽屉/诊断引用。
   - 在 `OutboxRecoveryBannerView+AiDoctor.swift` 实现 6h SQLite KV 缓存读写、调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（附 `TranslationGlossaryStore.shared.rpcGlossaryParams`）、实时生成指定语种/语气含回译核验的致歉草稿，以及 `--demo` 离线降级。
5. **UI 组件 (`OutboxRecoveryAiDrawerView.swift` + `OutboxRecoveryAiStudioSheetView.swift`)**
   - 严格沿用 Plume Atelier 设计语言（`PlumeMetrics`、`PlumeTypography`、`PlumeMotion`、`@Environment(\.plumePalette)`）。
   - `OutboxRecoveryAiDrawerView`：展示恢复判定徽章、双语根因摘要、脱敏与 Fact Guard 标记、精简步骤清单及 `Open Recovery Studio` 按钮。
   - `OutboxRecoveryAiStudioSheetView`（780×580）：提供 3 个清晰 Tab（根因诊断与修复、7 语种含回译核验的收件人致歉说明、7 语种脱敏 IT 排障工单），支持语种/语气切换、AI 实时重生成、一键复制与直接触发 `Retry Now` / `Restore to Draft`。

## Strict Mode Guardrails (极速零编译模式)
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、行数红线与实景 AI/UI 验收将在每 3 轮的验收轮集中执行）。
- 严格自查 Swift 6 并发与访问修饰符、显式 `import`、单文件 ≤ 800 行、EN/ZH 字典键 100% 对称、绝不出现真实 API Key 或假按钮 stub。
