# Multi-Select AI Batch Synthesis, Cross-Language Comparison & Smart Priority Triage

## 1. 背景与目标
当用户在邮件列表中框选或多选 2–20 封邮件（例如多封跨国供应商报价、同一项目的散落讨论、或早晨积压的未读邮件簇）时，右侧呈现 `MultiSelectBatchWorkbenchView`。当前该工作台仅支持基础手动批量操作（已读/归档/删除/延后/导出 Markdown），缺少任何跨邮件 AI 综合理解与智能分拣能力。

本规格自底向上打通 Rust 守护进程新 RPC `ai.batch_analyze` 与 SwiftUI 多选工作台，为用户提供**跨语言多邮件一键综合简报、结构化关键事实对比矩阵（金额/截止日/承诺）、防幻觉溯源引用以及 P0/P1/P2 智能优先级一键分拣**。

## 2. 全栈协议与 Rust 引擎设计
1. **协议类型（`crates/plume-protocol/src/batch_ai.rs` + `crates/plume-protocol/src/lib.rs` re-export）**：
   - `AiBatchAnalyzeParams`：
     - `message_ids: Vec<MessageId>`（校验非空，上限截断至 20 封）；
     - `mode: String`（`"executive_brief"` | `"commitments_deadlines"` | `"compare_quotes"` | `"priority_triage"`，默认 `"executive_brief"`）；
     - `output_language: Option<String>`（如 `"zh-Hans"`、`"en"`、`"ja"` 等，空则遵循 AI 设置）；
     - `force_refresh: bool`（可选绕过缓存）。
   - `AiBatchFactRow`：`message_id: MessageId`、`sender: String`、`topic: String`、`key_value: String`（如金额/截止日/状态）、`detected_language: String`、`translated_summary: String`。
   - `AiBatchTriageItem`：`message_id: MessageId`、`priority: String`（`"p0"` | `"p1"` | `"p2"`）、`recommended_action: String`（`"reply"` | `"star"` | `"snooze"` | `"archive"` | `"keep"`）、`reason: String`。
   - `AiBatchAnalyzeResult`：`mode: String`、`output_language: String`、`headline: String`、`key_findings: Vec<String>`、`comparison_rows: Vec<AiBatchFactRow>`、`triage_items: Vec<AiBatchTriageItem>`、`analyzed_count: usize`、`languages_detected: Vec<String>`、`cached: bool`。
2. **AI 引擎（`crates/plume-ai/src/batch_analyze.rs` + `crates/plume-ai/src/lib.rs`）**：
   - 提供 `AiClient::analyze_message_batch(inputs: &[BatchEmailInput], mode: &str, output_language: Option<&str>) -> Result<AiBatchAnalyzeOutput>`。
   - 直接复用 `self.complete(&system, &user)`，天然兼容用户配置的 `Responses API (/responses)`、`Chat Completions` 与本地 CLI 引擎，零触碰 `providers.rs`/`streaming.rs`。
   - 严格 Prompt 注入防护：所有邮件主题与正文节选包裹在 `<untrusted_emails>...</untrusted_emails>` 内并做分隔符转义。
   - 严格防幻觉清洗：丢弃任何不在本次 `inputs` 集合内的 `message_id`，规范化 `priority`（`p0`/`p1`/`p2`）与 `recommended_action`，并自动补全缺失的发件人名称与语言标签。
3. **守护进程 RPC（`crates/plume-daemon/src/rpc/ai_batch.rs` + `crates/plume-daemon/src/rpc/mod.rs`）**：
   - 注册 `"ai.batch_analyze"` 路由。
   - 从 `state.store` 批量读取选中邮件的 `MessageDetail`（安全截断每封正文至 600 字符，控制总上下文 Token 预算）。
   - 计算稳定 FNV-1a 缓存键（包含排序后的 `message_ids`、模式、输出语言与当前 AI 后端/模型指纹），读写 `state.store.get_ai_cache` / `set_ai_cache`。
   - **真实 AI 模式**：调用 `AiClient::analyze_message_batch` 并缓存结果。
   - **`--demo` 离线模式（未启用 AI）**：基于真实选中邮件的主题、正文、金额/日期特征、未读/标星/待回复标记与语种检测，确定性生成逼真的中英文综合简报、事实对比表与 P0/P1/P2 分拣建议，确保开箱即用。

## 3. Swift 客户端与 UI 架构
1. **`apple/Sources/PlumeClient/PlumeClient+AiBatch.swift`**：
   - 定义 `AiBatchAnalyzeResult`、`AiBatchFactRow`、`AiBatchTriageItem`（`Codable, Sendable, Equatable`），提供 `aiBatchAnalyze(messageIds:mode:outputLanguage:forceRefresh:)` 方法（零修改 `PlumeModels` 与 `PlumeClient+AI.swift`）。
2. **`apple/Sources/PlumeTriageKit/`**：
   - `MultiSelectAiBatchModels.swift`：定义 `MultiSelectAiLens`（4 种分析视角）、`MultiSelectAiPriority`（`p0`/`p1`/`p2`）、`MultiSelectAiRecommendedAction`、`MultiSelectAiBatchReport`（与 UI 解耦的展示模型）。
   - `MultiSelectAiBatchEngine.swift`：聚合 P0/P1/P2 计数与对应 `MessageSummary` 切片、生成带引用与分拣计划的结构化 Markdown 报告（支持一键复制）、判断选中集合变化指纹。
   - `MultiSelectAiBatchL10n.swift`：完整对称 EN / ZH-Hans 双语文案。
3. **`apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView.swift`**：
   - 展示于 `MultiSelectBatchWorkbenchView` 头部 KPI 卡下方、手动批量操作上方：
     - **控制栏**：4 个一键分析视角芯片（综合简报 / 承诺与截止日 / 报价对比 / 智能分拣）+ 输出语言选择器 +「开始 AI 综合分析 / 重新生成」按钮 + 跨语种融合徽章（例如 `融合 EN/ZH/JA → 中文输出`）。
     - **综合结论区**：醒目 1 句核心结论 + 3–5 条跨邮件要点（共识、冲突、总金额或时间线）。
     - **结构化对比矩阵**：按邮件列出主题/发件人、关键数值/截止日、语种徽章与译文摘要，点击任意行可直接跳转阅读该封邮件（`store.openMessageById`）。
     - **智能分拣执行条**：展示 P0/P1/P2 分布与每封邮件推荐动作理由，并提供真实可点击的一键批量执行按钮：
       - `标星全部 P0 (N)`（调用 `store.toggleStar` 仅标星未标星 P0 邮件）
       - `归档低优先 P2 (N)`（调用 `store.archiveMessages`）
       - `仅保留 P0/P1 选中`（收窄当前多选集）
       - `复制 AI 综合 Markdown`
4. **`apple/Sources/PlumeApp/Views/MultiSelectBatchWorkbenchView.swift`**：
   - 仅引入 `PlumeTriageUI` 并挂载 `MultiSelectAiBatchCardView(store: store, targets: targets)`（增量 ≤ 20 行，文件总行数控制在 ≤ 730 行）。

## 4. 红线与约束
- Rust 严守 `#![forbid(unsafe_code)]`，禁止 `unwrap()` 导致 panic；Swift 零第三方依赖。
- 所有新增与修改文件均 ≤ 800 行；不编写、不运行单元测试（高速模式）。
