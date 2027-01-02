# Ticket: ai-batch-analyze-live-streaming-and-reasoning-workbench-01

## 目标
将多选邮件批量 AI 研判从阻塞式 `ai.batch_analyze` 全面升级为基于 OpenAI Responses API (`/responses`) 的实时流式推理引擎 `ai.batch_analyze_stream`（Rust 后端 + Swift 客户端 + `MultiSelectAiBatchCardView` 流式 UI），实现毫秒级首字渲染、可折叠模型思考轨迹、SQLite 术语词库自动注入、中途 `ai.cancel_stream` 取消及 `--demo` 逼真流式演练。

## 极速零编译模式约束（务必遵守）
- **严禁编写单元测试文件或测试函数**；
- **严禁执行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收将在验收轮统一执行）；
- 自觉保证所有新建/修改生产文件 **≤ 800 行**（尤其是 `crates/plume-daemon/src/rpc/ai_batch.rs` 当前 778 行，仅允许将 4 个辅助函数可见性改为 `pub(super)`，**不得增加行数**；`MultiSelectAiBatchCardView.swift` 当前 750 行，请将流式逻辑抽到新扩展文件使其行数保持 ≤ 750）；
- 严禁引入第三方 Swift 依赖；Rust 保持 `#![forbid(unsafe_code)]`；严禁写入任何真实 API Key。

## 独占修改范围（owned_paths）
1. `crates/plume-ai/src/lib.rs`
2. `crates/plume-ai/src/batch_analyze_stream.rs`（新建）
3. `crates/plume-protocol/src/lib.rs`
4. `crates/plume-protocol/src/ai_batch_stream.rs`（新建）
5. `crates/plume-daemon/src/rpc/mod.rs`
6. `crates/plume-daemon/src/rpc/ai_batch.rs`
7. `crates/plume-daemon/src/rpc/ai_batch_stream.rs`（新建）
8. `apple/Sources/PlumeModels/AiBatchStreamModels.swift`（新建）
9. `apple/Sources/PlumeClient/PlumeClient+AiBatchStream.swift`（新建）
10. `apple/Sources/PlumeAppCore/State/BatchAnalyzeStreamHub.swift`（新建）
11. `apple/Sources/PlumeAppCore/State/AppStore+Events.swift`
12. `apple/Sources/PlumeTriageKit/MultiSelectBatchStreamL10n.swift`（新建）
13. `apple/Sources/PlumeTriageUI/Views/MultiSelectBatchStreamBannerView.swift`（新建）
14. `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView+Streaming.swift`（新建）
15. `apple/Sources/PlumeTriageUI/Views/MultiSelectAiBatchCardView.swift`

## 实现清单
1. **Rust Protocol (`crates/plume-protocol/src/ai_batch_stream.rs` & `lib.rs`)**:
   - 定义 `AiBatchAnalyzeStreamParams`（`message_ids`, `mode`, `output_language`, `ui_locale`, `force_refresh`, `inject_stored_glossary` 默认 `true`）与 `AiBatchAnalyzeStreamStartResult`（`stream_id`, `cached`, `glossary_injected_count`, `analyzed_count`, `result: Option<AiBatchAnalyzeResult>`），在 `lib.rs` 导出。
   - 复用现有 `DaemonEvent::{AiStreamDelta, AiStreamCompleted, AiStreamError}`，使用 `kind: "batch_analyze"` 与 `kind: "batch_analyze_reasoning"`。
2. **Rust AI Engine (`crates/plume-ai/src/batch_analyze_stream.rs` & `lib.rs`)**:
   - 实现 `AiClient::analyze_message_batch_stream`，调用 `self.complete_with_reasoning_stream(...)` 透传 Responses API 思考轨迹与正文增量流。
   - 设计流式输出协议：先以目标语言流式输出人类可读的双语核心摘要与要点，再输出 `<<<PLUME_META>>>` 分隔符及结构化 JSON（`headline`, `key_findings`, `comparison_rows`, `triage_items`）；用滑动窗口缓冲保护分隔符避免原始 JSON 泄露到流式正文；若模型未输出分隔符则优雅回退由流式文本提取摘要与要点。
   - 注入 `glossary: &[TranslationGlossaryItem]` 术语规则。
3. **Rust Daemon RPC (`crates/plume-daemon/src/rpc/ai_batch_stream.rs`, `ai_batch.rs`, `mod.rs`)**:
   - 仅将 `ai_batch.rs` 中的 `build_batch_input`、`build_batch_cache_key`、`map_ai_output`、`build_demo_batch_result` 提升为 `pub(super)`（0 新增行数）。
   - 在 `ai_batch_stream.rs` 实现 `handle_ai_batch_analyze_stream` 并在 `mod.rs` 注册 `"ai.batch_analyze_stream"`：
     - 校验去重并截断 `message_ids`（≤ 20）；加载启用中的 SQLite 术语词库（≤ 40 条）；
     - 非 `force_refresh` 命中 `ai_cache` 时直接返回 `cached: true, result: Some(...)`；
     - `--demo` 模式异步分片推送逼真 `batch_analyze_reasoning` 与 `batch_analyze` 增量并在末尾发送 `AiStreamCompleted`；
     - 真实 AI 模式注册 `state.ai_streams` 取消令牌（兼容 `ai.cancel_stream`）、执行流式推理、写入 `ai_cache` 与 SQLite 遥测并广播完成/错误事件。
4. **Swift Models / Client / AppCore**:
   - `AiBatchStreamModels.swift` 定义 Codable 参数与启动响应；
   - `PlumeClient+AiBatchStream.swift` 封装 `aiBatchAnalyzeStream(...)` RPC 调用；
   - `BatchAnalyzeStreamHub.swift` 实现 `@MainActor @Observable` 单例流控中心，维护流状态、TTFT、计时、术语注入计数、推理文本、正文增量、取消与完成结果；
   - `AppStore+Events.swift` 将 `batch_analyze` 与 `batch_analyze_reasoning` 事件路由至 `BatchAnalyzeStreamHub.shared`。
5. **SwiftUI Multi-Select Live Workbench (`PlumeTriageKit` / `PlumeTriageUI`)**:
   - `MultiSelectBatchStreamL10n.swift` 提供完整 EN/ZH 对称双语文案；
   - `MultiSelectBatchStreamBannerView.swift` 渲染 Plume Atelier 流式研判面板（模式徽标、实时 TTFT/耗时、术语词库锁定徽章、一键停止按钮、可折叠 Responses API 思考轨迹面板、实时流式双语摘要预览）；
   - `MultiSelectAiBatchCardView+Streaming.swift` 承载流式触发、状态同步、结构化结果映射与旧 daemon 回退逻辑；`MultiSelectAiBatchCardView.swift` 接入流式入口并保持紧凑（≤ 750 行）。

## 完成标准
- 全部 15 个文件完整实现、类型签名与 `import` 精准匹配现有模块边界、零 stub/占位代码；
- EN/ZH 文案键严格对称；
- `--demo` 与真实 Responses API 路径逻辑闭环完整；
- 所有生产文件 ≤ 800 行。
