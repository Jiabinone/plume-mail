# Spec: Multi-Turn Thread AI Copilot & Responses API Reasoning Observability

## 1. 背景与用户痛点
Plume Mail 拥有出色的长会话时间轴（`ThreadTimelineView`）与本地静态规则纪要（`ThreadBriefSheetView`），但存在两大核心空白：
1. **长会话缺乏真正的多轮 AI Copilot**：面对 5–20 封来回拉锯的跨时区/跨语言项目邮件会话，现有 `ThreadBriefSheetView` 仅做本地正则启发式扫描，用户无法像对话专家一样向整条会话持续追问（如“各方最终达成共识了吗？”“Alex 和法务各自承诺了什么？”“把整个线索结论翻成英文高管纪要”“帮我起草一封收口回复只回应未决阻塞项”），也无法点击 AI 答案中的 `[#2]` 角标秒跳对应邮件。
2. **Responses API (`/responses`) 深度推理模型兼容性与可观测性待加固**：查看 `crates/plume-ai/src/providers.rs` 与 `streaming.rs` 可见：
   - `is_reasoning_model` 未覆盖 `deepseek-r1` / `deepseek-reasoner` / `deepseek-v4`；
   - `complete_responses` 在遇到部分上游 `/responses` 网关（强制返回 `text/event-stream` SSE 流或嵌套 `response.output` 结构、或 `content.text` 对象格式）时可能触发 `invalid responses api json` 或空输出误判；
   - `complete_responses_stream` 忽略了 `response.output_text.done`、`response.content_part.done`、`response.reasoning_summary_text.delta` 与 `response.completed` 中的 `usage` 统计。

## 2. 核心设计方案

### 2.1 Rust `plume-ai` Responses API 推理流与容错加固（`providers.rs` + `streaming.rs`）
- **`crates/plume-ai/src/providers.rs`**：
  - 扩展 `is_reasoning_model` 识别 `deepseek-r1`、`deepseek-reasoner`、`deepseek-v4`、`qwq` 等推理模型；
  - 强化 `extract_responses_text`：支持 `output_text`、`response.output_text`、`output[].content[].text`（兼容字符串与 `{"value": "..."}`）、`output[].text` 及跳过纯 `reasoning` item 只提取真实最终回答文本；
  - 强化 `complete_responses`：若上游 `/responses` 接口即使在非流式请求下返回 `text/event-stream`（部分兼容代理的常见行为），自动复用 SSE 解析器提取最终输出文本而不再报 `invalid responses api json`；
  - 新增 `extract_responses_usage` 提取 `input_tokens` / `output_tokens` / `reasoning_tokens` 并通过 `tracing::debug!` 记录协议、延迟与 Token 可观测日志，在 `test_connection` 返回更清晰的人类可读诊断。
- **`crates/plume-ai/src/streaming.rs`**：
  - 在 `complete_responses_stream` 完整处理以下 OpenAI Responses SSE 事件：
    - `response.output_text.delta`（增量正文流）；
    - `response.output_text.done` / `response.content_part.done`（当增量缺失时兜底补全正文）；
    - `response.reasoning_summary_text.delta` / `response.reasoning_text.delta`（安全消费推理阶段流而不误判失败，且不把内部思维链污染到严格 JSON 业务输出）；
    - `response.completed`（兜底提取最终文本并记录 Token usage 诊断）；
  - 在 `complete_chat_completions_stream` 兼容跳过 `delta.reasoning_content` 阶段，确保推理型模型流式输出稳定无乱码。

### 2.2 长会话多轮 AI Copilot 引擎（`PlumeReaderKit`）
- **`ThreadCopilotModels.swift`**：
  - `ThreadCopilotMessageNode`（`index: Int` 从 1 开始、`messageId`、`senderName`、`senderAddr`、`dateTs`、`subject`、`excerpt`、`isVip`）；
  - `ThreadCopilotQuickAction`（5 个内置高杠杆指令：`consensusAndGaps`、`commitmentsByOwner`、`risksAndBlockers`、`bilingualExecSummary`、`draftClosingReply`）；
  - `ThreadCopilotCitation`（`index: Int`、`messageId`、`senderName`、`subject`）；
  - `ThreadCopilotTurn`（`id`、`role: .user | .assistant`、`text`、`citations: [ThreadCopilotCitation]`、`outputLanguage`、`createdAtTs`、`isDemoFallback`、`latencyMs`）。
- **`ThreadCopilotEngine.swift`**：
  - **上下文构建器**：将 `store.threadMessages` 按时间排序映射为 `[#1]..[#N]` 编号节点（优先注入当前已加载详情正文与各封邮件摘要，严格用 `<untrusted_thread>` 隔离防 Prompt Injection）；
  - **多轮历史拼接**：携带最近 6 轮对话历史 + 当前提问 + 目标输出语言，要求 AI 在提及具体邮件结论时使用 `[#1]`、`[#2]` 等编号标注来源；
  - **溯源引用解析器**：正则提取回答中的 `[#N]` 标记并映射到合法的 `ThreadCopilotMessageNode`，过滤任何越界幻觉编号；
  - **持久化会话缓存键**：`thread_copilot:<threadId>`，通过 `translation.cache_get`/`set` 保存与恢复同一会话的问答历史；
  - **高质量 `--demo` 引擎**：在 `!store.settings.ai.enabled && isDemo` 时，基于当前真实线程消息节点生成含 `[#1]`、`[#2]` 真实发件人与可点击引用的多轮双语问答演示。
- **`ThreadCopilotL10n.swift`**：独立 EN / `zh-Hans` 双语键对称文件。

### 2.3 原生 macOS 多轮会话 Copilot 工作室 UI（`PlumeReaderUI`）
- **`ThreadCopilotSheetView.swift`**（宽敞现代对话工作室 `820 × 620`）：
  - **顶部导航栏**：会话标题、已索引邮件数徽标（如 `4 封邮件`）、输出语言快速切换菜单（自动/简中/英文/日文/韩文/法文/德文）、清空对话按钮、关闭按钮；
  - **线程脉络索引条（Thread Strip）**：横向紧凑胶囊列出 `[#1] 发件人`、`[#2] 发件人`…，让用户随时清楚每个编号对应哪封邮件，点击可直接跳转；
  - **多轮对话主舞台**：
    - 空态展示 5 个高杠杆快捷指令卡片（「全线索共识与分歧」「承诺与待办归属」「阻塞与风险排查」「双语高管纪要」「起草收口回复」）；
    - 用户气泡 + AI 回复 Atelier 卡片（支持划选、显示耗时/实时 AI 或 Demo 徽标）；
    - AI 回复卡片下方自动渲染**可点击的 `[#N]` 溯源引用胶囊**（显示发件人与主题预览，点击立即调用 `onJumpToMessage(messageId)` 定位原邮件并高亮）；
    - 每条 AI 回复卡片带快捷动作：`复制回答`、`翻译为另一语言`（一键在当前回复下方追加/切换目标语译文，调用 `store.client.aiTranslateText`）、`作为回复草稿复制/应用`；
  - **底部多轮输入栏**：支持 `Return` 发送、加载态提示、错误重试、未开启 AI 时提供清晰的设置引导；
  - **真实 AI 端到端链路**：当 `store.settings.ai.enabled == true` 时调用 `store.client.aiDraftReply(messageId: anchorMessageId, instruction: multiTurnPrompt, outputLanguage: effectiveLang)`，直通 Rust `AiClient` → `Responses API (/responses)`！
- **`ThreadTimelineView.swift`**：在时间轴头部工具栏增加醒目的紧凑「AI Copilot」按钮与 `.sheet(isPresented: $showCopilotSheet)`（仅增 ≤ 25 行，总行数严控 ≤ 690 行）。

## 3. 安全与约束
- Rust 严守 `#![forbid(unsafe_code)]`，绝不把模型内部 reasoning 文本混入 JSON 结构化字段。
- 严格避让所有在途文件，不修改 `crates/plume-ai/src/lib.rs`、`crates/plume-daemon/src/rpc/mod.rs`、`AppStore.swift`、`Models.swift`。
