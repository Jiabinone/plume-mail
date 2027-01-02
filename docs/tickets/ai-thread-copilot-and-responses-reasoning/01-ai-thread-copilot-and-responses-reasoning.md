# Ticket: ai-thread-copilot-and-responses-reasoning-01

## 目标
实现两部分高度协同的端到端 AI 升级：
1. 加固 Rust `plume-ai` 对 **OpenAI Responses API (`/responses`)** 与推理模型（如 `deepseek-v4.1-flash`、`deepseek-r1`、`o3`/`o4-mini`/`gpt-5`）的 SSE/JSON 兼容性与 Token 观测；
2. 在长会话时间轴（`ThreadTimelineView`）上线**多轮 Thread AI Copilot 工作室**，支持基于全线程上下文的连续追问、可点击 `[#N]` 原邮件溯源跳转、5 大快捷分析/收口指令、回复多语言互译与会话历史持久化。

## 严格文件边界（Owned Paths）
只允许创建或修改以下文件，严禁修改任何列表外文件：
- 修改：`crates/plume-ai/src/providers.rs`（当前 409 行，修改后严控 ≤ 540 行）
- 修改：`crates/plume-ai/src/streaming.rs`（当前 433 行，修改后严控 ≤ 560 行）
- 新建：`apple/Sources/PlumeReaderKit/ThreadCopilotModels.swift`
- 新建：`apple/Sources/PlumeReaderKit/ThreadCopilotEngine.swift`
- 新建：`apple/Sources/PlumeReaderKit/ThreadCopilotL10n.swift`
- 新建：`apple/Sources/PlumeReaderUI/Views/ThreadCopilotSheetView.swift`
- 修改：`apple/Sources/PlumeReaderUI/Views/ThreadTimelineView.swift`（当前 656 行，仅最小化接入 Copilot 按钮与 sheet，修改后严控 ≤ 700 行）

## 实施步骤
1. **Rust `crates/plume-ai/src/providers.rs` 加固**：
   - 扩展 `is_reasoning_model`：增加 `deepseek-r1`、`deepseek-reasoner`、`deepseek-v4`、`qwq` 判断；
   - 强化 `extract_responses_text`：兼容 `output_text`、`response.output_text`、`output[].content[].text`（字符串与 `{"value": "..."}` 对象）、跳过纯 `reasoning` output item，避免误抽取或返回空；
   - 强化 `complete_responses`：读取响应 `Content-Type` 或原始文本，若上游返回 `text/event-stream` SSE 响应体，通过内部辅助函数解析 `response.output_text.delta` / `response.output_text.done` / `response.completed` 提取最终正文；同时提取 `usage` 字段通过 `tracing::debug!` 输出模型、协议、token 用量与耗时日志。
2. **Rust `crates/plume-ai/src/streaming.rs` 加固**：
   - 在 `complete_responses_stream` 中补充处理 `response.output_text.done`、`response.content_part.done`（在未收到 delta 时补齐正文），以及 `response.reasoning_summary_text.delta` / `response.reasoning_text.delta`（安全消费推理事件不报错、不污染业务正文）；在 `response.completed` 提取 `usage` 并记录 `tracing::debug!`；
   - 在 `complete_chat_completions_stream` 容错跳过 `delta.reasoning_content` 帧，避免推理阶段误判空流。
3. **`PlumeReaderKit` 多轮 Thread Copilot 引擎与 L10n**：
   - 创建 `ThreadCopilotModels.swift`：定义 `ThreadCopilotMessageNode`、`ThreadCopilotQuickAction`（5 个内置指令）、`ThreadCopilotCitation`、`ThreadCopilotTurn`、`ThreadCopilotThreadCache`。
   - 创建 `ThreadCopilotEngine.swift`：
     - 将 `orderedMessages` + `selectedDetail` 正文构建为带 `[#1]..[#N]` 编号的 `<untrusted_thread>` 上下文；
     - 构造多轮 Prompt（携带最近 6 轮历史、输出语言指令与 `[#N]` 引用规范）；
     - 解析 AI 回复中的 `[#N]` 引用并过滤为合法 `ThreadCopilotCitation`；
     - 提供缓存键 `cacheKey(threadId:)`；
     - 提供高质量 `--demo` 双语离线多轮演示回答（引用当前线程真实发件人、主题与 `[#1]`/`[#2]` 节点）。
   - 创建 `ThreadCopilotL10n.swift`：完整 EN / `zh-Hans` 双语键对称。
4. **`PlumeReaderUI` 多轮对话工作室与时间轴接入**：
   - 创建 `ThreadCopilotSheetView.swift`：
     - 820×620 原生 macOS Atelier 弹窗，含顶部线程信息与输出语言切换、可点击 `[#1]..[#N]` 线程脉络条、5 大一键快捷分析卡片、多轮对话流、每条 AI 回复下的可点击 `[#N]` 溯源跳转胶囊、复制/双语互译（调用 `store.client.aiTranslateText`）/耗时徽标、底部提问栏；
     - 真实 AI 链路：`store.settings.ai.enabled == true` 时通过 `store.client.aiDraftReply` 发起多轮推理，并用 `store.client.getTranslationCache` / `setTranslationCache` 按 `threadId` 持久化历史；`!store.settings.ai.enabled && (store.isDemoMode || store.launchDemoMode)` 时自动走演示引擎；其余情况给出开启 AI 设置引导。
   - 修改 `ThreadTimelineView.swift`：在头部按钮区加入紧凑「AI Copilot」按钮（`sparkles` 图标 + 双语标签）及 `.sheet(isPresented: $showCopilotSheet)`，点击引用胶囊时自动关闭/保留并调用 `store.openThreadMessage(id:)` 跳转到目标邮件。

## 验收与快速验证（高速模式：不写测试、不运行测试）
1. 严禁编写单元测试文件，严禁运行 `cargo test` / `swift test`。
2. 严禁引入任何第三方 Swift 依赖包，严禁违反 Rust `#![forbid(unsafe_code)]`，严禁写入真实 API Key。
3. 执行以下命令全部通过且所有新增/修改文件 ≤ 800 行：
   - `bash scripts/check-file-lines.sh`
   - `cargo check --workspace`
   - `swift build --package-path apple --disable-index-store -debug-info-format none`
