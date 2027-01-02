# 离线变更队列 AI 双语冲突诊断、安全回放编排与断网致歉草稿工作室（AI Offline Queue Bilingual Conflict Strategist & Safe Replay Studio）

## 1. Problem & Opportunity
`OfflineQueueSectionView`（位于 `Settings -> Connection` 的同步与存储健康面板内）展示了断网期间累积或重放失败的本地离线变更队列（`OfflineQueueSnapshot` / `OfflineMutationItem`，涵盖 `setFlags`、`moveMessage`、`deleteMessage`、`setLabels`）。在真实跨国差旅、飞行断网或多协议账户（IMAP/Gmail/JMAP/Graph）恢复联机时，用户面临三大痛点：
1. **不可逆风险盲区**：点击 "Retry All" 会无差别回放队列，可能把断网期间误触发的 `deleteMessage` 或过期的跨文件夹 `moveMessage` 立即同步到远端，造成难以挽回的数据丢失或会话状态冲突；
2. **报错与外语主题难懂**：`lastError` 常包含晦涩的底层协议错误（如 `UIDVALIDITY changed`、`429 Too Many Requests`、`401 OAuth token expired`、`Folder not found`），且多语种邮件主题（英/日/德/法/中）无法快速识别哪封重要邮件的离线操作卡住了；
3. **缺少安全分批回放与跨语言说明**：用户需要一份“先安全回放可逆操作（已读/标星/标签），暂挂高危删除与永久失效项”的编排方案，以及在长时间断网滞后回复后可直接发给同事/客户的多语种解释或 IT 排障工单。

本特性在 `OfflineQueueSectionView` 中原生集成 **AI 离线队列双语冲突诊断官（Drawer + Dedicated Modal Studio）**，实现逐条风险分级、报错双语解码、术语锁译文、一键「仅回放安全项（Safe-Only Replay）」闭环与 7 语种诊断/致歉文稿导出。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 诊断抽屉（`OfflineQueueAiDrawerView`）
- **入口**：在 `OfflineQueueSectionView` 卡片头部操作区新增紧凑型 AI 策略按钮（`AI Queue Audit` / `AI 队列诊断`），保持主卡片紧凑美观，不撑爆窄窗。
- **抽屉摘要**：展示风险总览胶囊（可安全回放数 / 需人工复核数 / 冲突或不可逆高危数 / 疑似永久失败数）、AI 推荐的**分阶段安全回放顺序**、Fact Guard 校验状态，以及前 3 条最高风险项的双语解码卡片（原文主题 + 术语锁译文、底层错误通俗双语解释、推荐操作 `Retry` / `Review` / `Discard`）。
- **快捷动作**：
  - **仅回放安全项（Replay Safe Only）**：仅对 AI 判定为 `safeToReplay` 的队列条目顺序调用 `store.retryOfflineMutations(id:)`，自动跳过高危 `deleteMessage` 与重试耗尽项；
  - **打开完整工作室（Open Studio）**：弹出 780×580 独立模态工作室；
  - **刷新分析**：绕过缓存重新调用实时 AI 分析。

### 2.2 独立模态工作室（`OfflineQueueAiStudioSheetView`，780×580）
- **Tab 1 — 风险诊断与安全回放台（Triage & Safe Replay）**：
  - 左侧按风险等级筛选（全部 / 可安全回放 / 需复核 / 冲突高危 / 永久失败），展示每条 `OfflineMutationItem` 的操作类型、账户、尝试次数（`attempts/maxAttempts`）、原文与译文主题；
  - 右侧深度面板呈现错误根因双语拆解、是否可逆标记（高亮 `deleteMessage` 不可逆警告）、冲突可能性说明、以及逐条 **立即重试（Retry）** / **丢弃变更（Discard）** 按钮与底部一键 **仅回放已选安全项** 确认流。
- **Tab 2 — 7 语种诊断报告与断网补救说明（Bilingual Reports & Catch-Up Note）**：
  - 目标语言选择器（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`）；
  - 模式 A：**队列排障审计报告（IT/个人留档 Markdown）**，汇总账户、错误聚类、安全回放清单与被暂挂高危项，一键复制；
  - 模式 B：**断网延迟处理双语致歉/同步说明（Catch-Up Note）**，面向跨语种收件人生成得体的“差旅/断网期间邮件处理延迟”说明草稿，并附带用户母语**回译核验（Back-Translation）**，支持一键复制或直接调起 Compose（`store.prepareNewCompose()` + 预填主题与正文）。

### 2.3 实时 AI 调用、缓存与 `--demo` 体验
- **实时 AI 驱动**：复用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`，携带 `TranslationGlossaryStore.shared.rpcGlossaryParams` 术语表锁，通过结构化 JSON 指令输出风险分级、双语主题译文、错误解码与 7 语种草稿；当 AI 不可用或解析降级时无缝回退至确定性本地规则引擎（覆盖 IMAP/JMAP/Graph/SMTP 常见错误码与可逆性判定）。
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖队列快照条目签名（`id` + `status` + `attempts` + `lastError`）、UI 语言与 `TranslationGlossaryStore.shared.glossaryFingerprint`；`--demo` 模式下跳过持久化写入。
- **Fact Guard 事实守卫**：校验 AI 返回的所有 `itemId` 必须属于当前队列、各风险桶数量之和与总数一致、`deleteMessage` 绝不被误判为 `safeToReplay`。
- **开箱即用 `--demo` 演示数据**：当 `store.isDemoMode || store.launchDemoMode` 且真实离线队列为空时，自动提供包含 4 条跨语种真实感离线变更（英文合同 `deleteMessage` 高危失败、日文发票 `moveMessage` 文件夹冲突、德文通知 `setFlags` 安全待回放、中文 VIP 标签 `setLabels` 安全待回放）的 EN / ZH-Hans 完整演示，确保 `--open-settings connection` 视觉验收立即可见。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumePrivacyKit`，仅依赖 `PlumeModels`，所有对外类型/方法为 `public`）**：
  - `OfflineQueueAiModels.swift`：`OfflineQueueAiRiskLevel`、`OfflineQueueAiRecommendedAction`、`OfflineQueueAiItemFinding`、`OfflineQueueAiReplayPhase`、`OfflineQueueAiFactCheck`、`OfflineQueueAiAuditReport`、`OfflineQueueAiCatchUpDraft`、`OfflineQueueAiLanguage` 等 `Sendable & Codable` 模型。
  - `OfflineQueueAiEngine.swift`：FNV-1a 64-bit 6h 缓存键与编解码器、确定性离线错误分类与安全分级引擎、AI 提示词构造与容错 JSON 解析器、Fact Guard 校验器（强制拦截 `deleteMessage` 误标安全）、7 语种 Markdown 报告与双语致歉草稿生成器、以及 EN / ZH-Hans `--demo` 样本队列与审计结果生成器。
  - `OfflineQueueAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumePrivacyUI`，不改 `PlumeModels` / `PlumeAppCore` / `PlumeApp` / Rust）**：
  - `OfflineQueueSectionView.swift`（当前 266 行）：极简接入（≤ 45 行改动），添加 AI 状态、卡片头部 AI 触发按钮、内嵌抽屉插槽与 Studio Sheet 绑定，总行数严格 ≤ 340 行。
  - `OfflineQueueSectionView+AiStrategist.swift`：承载实时 AI 调用、6h SQLite KV 缓存读写、Safe-Only 顺序回放、逐条 Retry/Discard 桥接、7 语种报告/致歉草稿生成与 Compose 预填逻辑。
  - `OfflineQueueAiDrawerView.swift`：Plume Atelier 紧凑折叠式诊断抽屉。
  - `OfflineQueueAiStudioSheetView.swift`：780×580 独立分栏深度诊断、安全回放编排与 7 语种草稿弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `StorageAndSyncHealthView.swift`、`PlumeModels`、`PlumeAppCore`、`PlumeApp` 或任何 Rust crate。
- 严禁引入第三方 Swift 包；严禁写入任何真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量可编译生产代码，不编写单元测试，不执行编译、测试或行数检查脚本。
