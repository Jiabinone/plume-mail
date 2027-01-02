# Sync Activity Log AI Bilingual Timeline Forensics & Provider Escalation Studio

## 1. 背景与目标

Plume Mail 的 `SyncActivityLogSheetView`（位于设置 → 连接与同步 → 同步活动日志）展示了常驻 Rust 引擎环形缓冲区记录的实时多账号、多协议（IMAP / Gmail / Microsoft Graph / JMAP / SMTP）同步生命周期事件流（`SyncActivityReport` 与 `SyncActivityEntry`：`started`, `succeeded`, `idle_entered`, `backoff`, `error`，含 `durationMs`, `backoffSecs`, `consecutiveErrors`, `message`）。

当邮箱同步出现间歇性卡顿、OAuth 过期、429 限流、IDLE 断连震荡或 TLS/DNS 抖动时，用户和跨国团队 IT 管理员面临三大痛点：
1. **原始时间线难读**：几十条穿插多个账号的 `backoff` / `error` / `idle_entered` 日志难以快速分辨是单一账号故障、服务商限流还是本机网络波动。
2. **故障语种与技术术语晦涩**：IMAP/Graph/Gmail 原生报错信息全为英文缩写与状态码，非运维用户难以判断“该立即重试、该重登 OAuth，还是该静待退避窗口结束”。
3. **跨语言 IT / 服务商提单成本高且易泄密**：向 Google Workspace、Microsoft 365、Fastmail 或跨国公司 IT 提交排查工单时，既要翻译整理清晰时间线，又要防止日志片段里的 OAuth Token、Bearer 凭据或隐私密码意外外泄。

本规格为 `SyncActivityLogSheetView` 打造 **AI 双语时间线法证官、故障聚类与跨语言工单工作室**，零第三方依赖，复用 `store.client.aiTranslateText` + `translation.cache_get`/`set` 与 Responses API 通道。

---

## 2. 架构与模块划分

### 2.1 Domain Kit (`PlumeTriageKit`)
1. **`SyncActivityAiModels.swift`**
   - `SyncActivityAiLanguage`: `.zhHans`, `.en`, `.ja`, `.ko`, `.fr`, `.de`, `.es`
   - `SyncActivityForensicVerdict`: `.healthy`, `.transientFlapping`, `.rateLimited`, `.authActionRequired`, `.networkOrServerDegraded`
   - `SyncActivityPatternKind`: `.authExpiryCascade`, `.providerRateLimit`, `.idleFlapping`, `.latencySpike`, `.tlsOrDnsFailure`, `.healthySteadyState`
   - `SyncActivityCluster`: 聚类后的单一账号/协议异常集群（`accountId`, `displayName`, `protocolName`, `pattern`, `eventCount`, `maxConsecutiveErrors`, `maxBackoffSecs`, `avgDurationMs`, `extractedCodes`, `redactedSampleError`, `bilingualSummaryPrimary`, `bilingualSummarySecondary`, `safeToRetryNow`）
   - `SyncActivityRemediationStep`: 分级修复步骤（编号、双语标题、双语操作指引、是否推荐立即执行 `isImmediateSafeAction`）
   - `SyncActivityTicketAudience`: `.providerSupport`（邮件服务商英文/多语工单）、`.corporateIt`（公司 IT 双语故障升级单）、`.selfOpsNote`（个人排障归档笔记）
   - `SyncActivityFactGuardReport`: 校验账号协议、HTTP/IMAP 状态码、错误次数与最大退避秒数在双语报告与工单中 100% 精确保留。
   - `SyncActivityAiReport`: `Codable`, `Sendable` 完整法证分析结果（总体裁决、安全脱敏统计 `redactedSecretCount`、双语时间线叙事、异常集群列表、分级修复清单、Fact-Guard 报告、是否启发式回退、目标语与时间元数据）。
   - `SyncActivityAiTicketDraft`: `Codable`, `Sendable` 跨语言工单草稿（受众、目标语、主题、脱敏正文、母语回译核验、Fact-Guard 核验、是否启发式回退）。

2. **`SyncActivityAiL10n.swift`**
   - 完整自包含 `EN` / `zh-Hans` 双语字典，100% 键对称。

3. **`SyncActivityAiEngine.swift`**
   - `sanitizeLogMessage(_ raw: String?) -> (sanitized: String, redactedCount: Int)`: 确定性正则脱敏引擎，强制剥离 `Bearer` / `Authorization` / `XOAUTH2` / JWT / `ya29.*` / `sk-*` / `refresh_token` / `password` 等敏感片段，确保绝不离开设备进入 AI Prompt 或导出工单。
   - `extractErrorCodes(from texts: [String]) -> [String]`: 精确抽取 `401`/`403`/`429`/`500`/`502`/`503`/`535`/`550`/`421` 及 `UIDVALIDITY`/`NO`/`BAD`/`EOF`/`TIMEOUT` 等关键故障标识。
   - `analyzeLocally(report: SyncActivityReport, targetLanguage: SyncActivityAiLanguage, userLocaleCode: String) -> SyncActivityAiReport`:
     - 按 `accountId` + `protocolName` 聚类时间线事件，识别：
       - `authExpiryCascade`（含 401/535/AUTH/token/expired/BadCredentials）
       - `providerRateLimit`（含 429/rate limit/throttl/quota/backoffSecs >= 60）
       - `idleFlapping`（短时间内高频 `idle_entered` + `error`/`started` 震荡）
       - `latencySpike`（成功事件平均耗时 `avgDurationMs >= 3000`）
       - `tlsOrDnsFailure`（TLS/SSL/DNS/handshake/connection reset/refused）
     - 自动给出 `safeToRetryNow` 判定（如 429 限流或 OAuth 过期时不建议盲目重试，避免雪崩；瞬时网络抖动或健康状态可安全同步）。
   - `buildHeuristicTicket(report: SyncActivityAiReport, audience: SyncActivityTicketAudience, targetLanguage: SyncActivityAiLanguage, userLocaleCode: String) -> SyncActivityAiTicketDraft`: 生成已脱敏、包含精确故障码与时间线摘要的多语种工单 + 母语回译核验。
   - `buildTranslationGlossary(from report: SyncActivityAiReport) -> [TranslationGlossaryParam]`: 锁定协议名、错误码与脱敏占位符 `[REDACTED]` 不被翻译破坏。
   - `makeDemoReport() -> SyncActivityReport`: 在 `--demo` 模式下当日志为空或用于快速演示时，提供涵盖 Gmail 429 限流、IMAP IDLE 抖动与 OAuth 过期的真实感多账号时间线数据集。

### 2.2 Domain UI (`PlumeTriageUI`)
1. **`SyncActivityLogSheetView.swift`**（现有 584 行，仅增加轻量状态与嵌入点，严控 ≤ 630 行）
   - 在 `filterToolbar` 或顶部操作区下方新增紧凑、不挤占标题行的 `AI 时间线法证` 切换胶囊按钮与「打开法证与工单工作室」按钮。
   - 在 `timelineContainer` 上方支持折叠展开 `SyncActivityAiDrawerView`。
   - 挂载 `.sheet(isPresented: $showAiForensicsStudio)` 展示 `SyncActivityAiStudioSheetView`，并注入 `@Environment(\.openWindow) var openWindow` 支持工单直达 Compose。

2. **`SyncActivityLogSheetView+AiForensics.swift`**
   - 编排分析流程：基于当前过滤后的 `SyncActivityReport`（或在 `--demo` 且条目为空时提供一键载入演示时间线）执行本地脱敏聚类 → 查 `store.client.getTranslationCache` → 在 `store.settings.ai.enabled` 时调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 生成自然流畅的双语时间线叙事与跨语言 IT/服务商工单并写入缓存 → 离线/异常时无缝回退至确定性双语报告。
   - 提供安全操作联动：一键复制脱敏双语 Markdown、一键用工单正文打开 Compose、或对 `safeToRetryNow` 集群执行安全重同步提示。

3. **`SyncActivityAiDrawerView.swift`**
   - 紧凑行内法证抽屉：
     - 头部状态条：裁决徽章 + 已脱敏凭据计数徽章 + 目标语切换器 + 双语副译开关 + 刷新与「完整工单工作室」按钮（独立合理折行，杜绝窄窗截断）。
     - 双语时间线根因叙事卡（主语 + 次语对照）。
     - 账号异常集群胶囊条（展示协议、模式标签、错误数、关键错误码与「可立即重试 / 需重登 / 建议等待退避」标识）。
     - Fact-Guard 事实锁徽章。

4. **`SyncActivityAiStudioSheetView.swift`**
   - 完整双语法证与工单工作室（Sheet 尺寸 780×620）：
     - 顶部栏：健康裁决、脱敏安全盾徽章、目标语种选择器、Fact-Guard 校验摘要。
     - 左侧/上区：账号故障聚类详情卡 + 分级修复 Runbook 清单（明确区分「立即安全动作」与「需凭据/等待动作」）。
     - 右侧/下区：**跨语言 IT / 服务商工单生成器**：
       - 受众切换（服务商支持工单 / 公司 IT 升级单 / 个人排障归档）+ 7 语种目标语切换 + AI 刷新按钮。
       - 目标语脱敏工单与母语回译核验双栏展示。
       - 底部操作栏：`复制脱敏 Markdown`、`复制工单正文`、`一键转入 Compose 发送`。

---

## 3. 边界与质量约束
- **隐私红线**：所有进入 `aiTranslateText` 与导出工单的日志片段必须先经过 `SyncActivityAiEngine.sanitizeLogMessage` 脱敏。
- **Swift 6 & 文件红线**：零第三方依赖，每文件严格 ≤ 800 行，EN/ZH 100% 键对称，`--demo` 模式下即开即验。
