# 发件箱失败投递 AI 双语排障医生、安全重发护盾与跨语种致歉工作室（AI Outbox Failed-Delivery Bilingual Doctor, Safe-Retry Guard & Apology Studio）

## 1. Problem & Opportunity
`OutboxRecoveryBannerView.swift` 中的 `OutboxFailedSummaryBar` 与 `OutboxRecoveryDetailCard` 负责向用户提示本地发件箱（Outbox）投递失败项并提供重试/恢复草稿/丢弃操作（不同于针对收件箱退信 NDR 邮件的 `BounceRecoverySheetView`）。在真实跨国办公场景下，本地发信失败存在三大痛点：
1. 原始 SMTP / Gmail API / Microsoft Graph / JMAP 错误日志（如 `552 5.3.4 Message size exceeds fixed maximum`、`550 5.7.1 DMARC policy reject`、`421 4.7.0 Too many messages`、`401 invalid_grant`、`TLS handshake timeout`）对普通用户极其晦涩；
2. 盲目点击 `Retry All` 或重复点击 `Retry` 往往适得其反（例如认证过期、超限附件或限流期间高频重发会触发更严厉的封禁），用户缺少“哪些可安全立刻重发、哪些必须先修再发”的智能分流保护；
3. 当跨语言关键商务邮件（合同、报价、发票）投递受阻时，用户既需要给海外收件人发送得体的双语延误致歉/改道说明（并经回译核验语气），又可能需要向公司 IT/邮件管理员提交已脱敏凭据的技术排障工单。

本特性在 `OutboxRecoveryBannerView` 中无缝集成 **AI 发件箱排障医生抽屉（Drawer）+ 独立深度恢复与跨语种致歉工作室（Modal Studio）**，打通“脱敏根因诊断 → 智能安全重发分流 → 恢复草稿修复 → 7 语种含回译核验的致歉信与 IT 工单导出”完整闭环。

## 2. User Experience & Capabilities

### 2.1 智能安全重发分流与内嵌 AI 排障抽屉（`OutboxRecoveryAiDrawerView`）
- **双入口无缝衔接**：
  - 在 `OutboxFailedSummaryBar` 中，当存在多个失败项且包含“瞬时可安全重发”与“需先修复”混合失败时，显示紧凑的 `AI Safe-Retry` 提示徽章，点击仅重试 AI 判定为 `safeImmediateRetry` 的失败项（跳过认证失败、附件超限、地址拒收等必败项）；
  - 在 `OutboxRecoveryDetailCard` 内挂载紧凑 `AI Doctor` / `AI 排障医生` 切换按钮与可折叠 `OutboxRecoveryAiDrawerView`（注意头部与操作行分层排布，绝不截断卡片标题或操作按钮）。
- **凭据脱敏 + 本地确定性预分类 + Responses API 深度诊断**：
  - 送往 AI 前由 `OutboxRecoveryAiEngine.sanitizeDiagnosticText(_:)` 自动脱敏 `Bearer ...`、OAuth token、Base64 AUTH 凭据与长随机密钥，严禁泄露敏感凭据；
  - 结合 `OutboxFailureCategory.classify(item.lastError)`、`item.attempts`、`item.subject`、`item.to` 进行确定性本地分析，再调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（接入 `TranslationGlossaryStore.shared.rpcGlossaryParams`）经 Responses API 输出结构化 JSON 诊断结果。
- **四级恢复判定（`OutboxAiRecoveryVerdict`）**：
  - `safeImmediateRetry`（可安全立即重发）：421 临时限流缓解后、网络超时、上游临时 4xx；
  - `fixCredentialsFirst`（需先修复账号凭据）：401/403/535/OAuth 过期，建议前往 `Settings -> Accounts` 重新授权；
  - `shrinkOrRewriteFirst`（需先瘦身或改写再发）：552 附件超限或 550 反垃圾/内容策略拦截，建议一键恢复到草稿压缩附件或调整措辞；
  - `verifyRecipientOrDns`（需核验收件地址或域名策略）：550 5.1.1 查无此人、SPF/DKIM/DMARC 策略拒收。
- **Fact Guard 协议事实守卫**：核验 AI 输出中的 SMTP/HTTP 错误码、重试次数（`item.attempts`）、收件人数（`item.to.count`）与真实 `OutboxItem` 完全吻合，绝不臆造错误码或重试次数。
- **有序操作检查清单（Fix Checklist）**：给出 2–4 条明确可执行的排障步骤，并联动原生 `Retry Now` / `Restore to Draft` 按钮。

### 2.2 独立深度排障与 7 语种致歉/IT 工单工作室（`OutboxRecoveryAiStudioSheetView`，780×580）
- 由抽屉中的 `Open Recovery Studio` / `打开排障工作室` 按钮唤起。
- **三大功能 Tab**：
  1. **根因诊断与修复步骤（Root-Cause & Fix Plan）**：展示双语协议译文、脱敏后的错误摘录、Fact Guard 校验徽章、AI 恢复判定与一步直达操作（`Safe Retry` / `Restore to Draft`）。
  2. **跨语种延误致歉与改道说明（Bilingual Courtesy Note）**：面向国际收件人生成 7 种语言（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`）与 3 种语气（`Executive Concise` / `Warm Apology` / `Formal Partner`）的投递延误致歉或改道重发说明，**自带目标语→母语回译核验（Back-Translation Fidelity Check）**，支持一键复制正文或复制主题+正文。
  3. **脱敏 IT/管理员排障工单（Sanitized IT Escalation Ticket）**：生成 7 语种结构化 Markdown 技术升级单（含脱敏错误日志、时间、重试次数、收件域名、DNS/SPF/DMARC/配额排查建议），支持一键复制到剪贴板。

### 2.3 缓存、术语与 `--demo` 离线体验
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖 `item.id`、`item.attempts`、`lastError` 哈希、UI 语言与术语表指纹，demo 模式跳过持久化写入。
- **无痛 `--demo` 离线演示**：当 `store.isDemoMode` 或无远端 AI 配置时，按 `OutboxFailureCategory` 自动生成逼真的 EN / ZH-Hans 完整排障诊断、含回译核验的日语/英文/中文致歉信与脱敏 IT 工单，确保 `--view scheduled` 实景验收开箱即用。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumeTriageKit`，仅依赖 `PlumeModels`）**：
  - `OutboxRecoveryAiModels.swift`：`OutboxAiRecoveryVerdict`、`OutboxAiChecklistStep`、`OutboxAiFactCheck`、`OutboxAiTone`、`OutboxAiExportLanguage`、`OutboxAiCourtesyDraft`、`OutboxRecoveryAiDiagnosis` 等 `Sendable & Codable` 模型。
  - `OutboxRecoveryAiEngine.swift`：凭据脱敏器 `sanitizeDiagnosticText`、FNV-1a 64-bit 6h 缓存键与编解码、确定性本地诊断引擎、Safe-Retry 批量过滤辅助函数 `safeRetryableItemIds(from:)`、Responses API 提示词构造与容错 JSON 解析器、Fact Guard 校验器、7 语种致歉信/IT 工单生成器与 `--demo` 样例工厂。
  - `OutboxRecoveryAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumeTriageUI`）**：
  - `OutboxRecoveryBannerView.swift`（当前 542 行）：仅做极简挂载（添加 `import PlumeTriageKit`、在 `OutboxFailedSummaryBar` 挂载智能 Safe-Retry 辅助按钮，在 `OutboxRecoveryDetailCard` 挂载 AI 排障状态、触发按钮、抽屉插槽与 Studio sheet 绑定），总行数严格 ≤ 640 行。
  - `OutboxRecoveryBannerView+AiDoctor.swift`：承载 AI 实时诊断调用（`store.client.aiTranslateText` + `TranslationGlossaryStore.shared.rpcGlossaryParams`）、6h SQLite KV 缓存读写、Safe-Retry 批量执行与 `--demo` 降级。
  - `OutboxRecoveryAiDrawerView.swift`：Plume Atelier 可折叠排障抽屉。
  - `OutboxRecoveryAiStudioSheetView.swift`：780×580 独立深度诊断、7 语种含回译核验致歉信与脱敏 IT 工单导出弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `RuleExecutionLogView*`、`RuleAuditAi*`、`BounceRecoverySheetView*`、`PlumeModels`、`PlumeAppCore` 或任何 Rust crate。
- 严禁引入任何第三方 Swift 依赖包；严禁写入真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量可编译生产代码实现，不编写单元测试、不运行编译或测试/行数检查脚本。
