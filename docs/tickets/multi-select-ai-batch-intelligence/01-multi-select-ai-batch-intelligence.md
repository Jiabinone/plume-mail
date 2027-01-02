# Ticket: multi-select-ai-batch-intelligence-01

## 目标
为多选邮件工作台（`MultiSelectBatchWorkbenchView`）打造全栈 AI 批量综合智能分析与跨语言对比分拣能力：新增 Rust 守护进程 `ai.batch_analyze` RPC（自动复用 `Responses API /responses` 与本地缓存），并在原生 SwiftUI 中提供 4 种分析视角、跨语言事实对比表与 P0/P1/P2 一键执行动作。

## 允许修改/新建的 `owned_paths`（严禁越界）
- `crates/plume-ai/src/batch_analyze.rs`（新建）
- `crates/plume-ai/src/lib.rs`（导出 `batch_analyze` 模块与公开类型）
- `crates/plume-protocol/src/batch_ai.rs`（新建）
- `crates/plume-protocol/src/lib.rs`（`mod batch_ai; pub use batch_ai::*;`）
- `crates/plume-daemon/src/rpc/ai_batch.rs`（新建）
- `crates/plume-daemon/src/rpc/mod.rs`（注册 `mod ai_batch;` 与 `"ai.batch_analyze"` 路由）
- `apple/Sources/PlumeClient/PlumeClient+AiBatch.swift`（新建）
- `apple/Sources/PlumeTriageKit/MultiSelectAiBatchModels.swift`（新建）
- `apple/Sources/PlumeTriageKit/MultiSelectAiBatchEngine.swift`（新建）
- `apple/Sources/PlumeTriageKit/MultiSelectAiBatchL10n.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MultiSelectBatchWorkbenchView.swift`（挂载卡片，总行数 ≤ 740）

## 实施清单
1. **Rust 协议与 AI 引擎**
   - `crates/plume-protocol/src/batch_ai.rs`：定义 `AiBatchAnalyzeParams`、`AiBatchFactRow`、`AiBatchTriageItem`、`AiBatchAnalyzeResult`（全部 `Serialize, Deserialize, Debug, Clone, PartialEq, Eq`）。
   - `crates/plume-ai/src/batch_analyze.rs`：
     - 定义 `BatchEmailInput` 及 `AiClient::analyze_message_batch(&self, inputs: &[BatchEmailInput], mode: &str, output_language: Option<&str>) -> Result<AiBatchAnalyzeResult>`。
     - 构造强类型 JSON 输出提示词，针对 `executive_brief`、`commitments_deadlines`、`compare_quotes`、`priority_triage` 4 种视角定制指令，并用 `<untrusted_emails>` 隔离邮件正文防 Prompt 注入。
     - 解析 JSON 后严格过滤非法 `message_id`、规范化 `priority`（`p0`/`p1`/`p2`）与 `recommended_action`（`reply`/`star`/`snooze`/`archive`/`keep`）。
   - `crates/plume-daemon/src/rpc/ai_batch.rs`：
     - 实现 `handle_ai_batch_analyze(state, id, params)`：读取最多 20 封邮件详情，计算 FNV-1a 缓存键，命中 `ai_cache` 直接返回（设置 `cached = true`）；
     - 若 `settings.ai.is_configured()` 则调用真实 `AiClient::analyze_message_batch` 并写缓存；
     - 若未配置 AI 且处于 `state.config.demo_mode`，生成高质量确定性中/英演示分析结果（自动识别金额/日期/未读/待回复/语种，输出完整对比行与 P0/P1/P2 分拣建议）；非 Demo 且未配置 AI 返回 `AI_NOT_CONFIGURED` 错误提示。

2. **Swift 客户端与领域模型**
   - `apple/Sources/PlumeClient/PlumeClient+AiBatch.swift`：定义 `AiBatchAnalyzeResult`、`AiBatchFactRow`、`AiBatchTriageItem` 及 `PlumeAPIClient.aiBatchAnalyze(...)` RPC 封装。
   - `apple/Sources/PlumeTriageKit/`：实现视角枚举 `MultiSelectAiLens`、优先级枚举 `MultiSelectAiPriority`、报告展示转换器、P0/P1/P2 筛选助手、Markdown 综合报告导出器与对称 EN/ZH 词典 `MultiSelectAiBatchL10n`。

3. **SwiftUI 视图与工作台挂载**
   - `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView.swift`：
     - 视角切换条 + 输出语言菜单 + 「分析 / 重新生成」按钮 + 缓存/跨语种融合徽章；
     - 核心结论与跨邮件要点卡片；
     - 结构化对比矩阵行（支持点击直接 `await store.openMessageById(row.messageId)` 跳转原邮件）；
     - P0/P1/P2 智能分拣建议区 + 真实可执行批量按钮（标星全部 P0、归档全部 P2、仅保留高优先选中、复制 Markdown 报告），并在执行后展示 toast 反馈；
     - 选中集合变化时自动清空过期报告或提示一键重新分析，避免展示错位结果。
   - `apple/Sources/PlumeApp/Views/MultiSelectBatchWorkbenchView.swift`：引入 `PlumeTriageUI` 并在 `headerAndKpiCard` 下方挂载 `MultiSelectAiBatchCardView(store: store, targets: targets)`。

## 高速开发验收步骤（严禁写测试或运行 `cargo test` / `swift test`）
1. 运行行数红线检查：`bash scripts/check-file-lines.sh`（全部文件 ≤ 800 行，退出码 0）。
2. 运行 Rust 编译检查：`cargo check --workspace`（零错误）。
3. 运行 Swift 编译检查：`swift build --package-path apple --disable-index-store -debug-info-format none`（零错误）。
4. 核对 `#![forbid(unsafe_code)]`、EN/ZH 词典键对称、无硬编码 API Key。
