# Ask My Inbox Multi-Turn Conversational RAG, Cross-Language Retrieval & Bilingual Citations

## 1. 背景与目标
当前 `Ask My Inbox`（位于 `InboxBriefingSheet+AskInbox.swift` 与 `ai_briefing.rs`）仅支持**单轮一次性问答**：
- 每次提交新问题都会直接覆盖上一轮回答，丢失全部上下文，无法继续追问（如 `"把上面提到的费用汇总"`、`"把第 2 封邮件的关键条款翻成中文"`、`"据此帮我起草一封英文跟进邮件"`）；
- 跨语言检索能力有限：用户用中文问 `"最近有哪些发票或合同续约邮件？"` 时，本地 FTS5 若只搜中文词容易漏检纯英文标题/正文的 `invoice / contract / renewal` 邮件；
- 引用卡片仅展示原始外语摘录，用户无法在问答面板内一键核对引用的双语译文，也无法把问答结果直接转为跟进草稿。

本规格在不破坏任何已有 `AiAskInboxResult` 结构体签名（零改动 `plume-core` 与 `PlumeModels`）的前提下，将 `Ask My Inbox` 升级为**多轮对话式跨语言邮箱分析师**。

## 2. Rust 后端升级设计（100% 向后兼容）
1. **向后兼容协议扩展（`crates/plume-protocol/src/params.rs`）**：
   - 新增 `AiAskHistoryTurn { pub question: String, pub answer: String, #[serde(default)] pub cited_message_ids: Vec<String> }`。
   - 在 `AiAskInboxParams` 中新增可选字段 `#[serde(default)] pub conversation_history: Vec<AiAskHistoryTurn>`（旧客户端不传此字段时默认空列表，100% 兼容）。
2. **跨语言检索增强与多轮锚点融合（`crates/plume-daemon/src/rpc/ai_briefing.rs`）**：
   - 新增确定性中英双向领域词扩展函数 `expand_cross_language_rag_query(question: &str, history: &[AiAskHistoryTurn]) -> String`：
     - 覆盖高频办公与生活邮箱实体词对（发票/账单/收据 ↔ invoice/receipt/billing/payment、合同/协议/续约 ↔ contract/agreement/renewal、报价/预算 ↔ quote/pricing/budget、会议/日程/邀请 ↔ meeting/schedule/invite、物流/快递/航班/酒店 ↔ shipping/tracking/flight/hotel、面试/录用/薪资 ↔ interview/offer/compensation、安全/登录/验证码 ↔ security/login/verification）；
     - 当本轮为追问且实体词较少（例如 `"多少钱？"` / `"什么时候截止？"` / `"translate that"`）时，自动合并上一轮 `conversation_history.last()` 的非泛化关键词，确保多轮追问仍能稳定召回相关邮件！
   - 响应打包：使用内部包装结构 `AiAskInboxRpcResponse { #[serde(flatten)] base: AiAskInboxResult, #[serde(default, skip_serializing_if = "Vec::is_empty")] suggested_follow_ups: Vec<String> }`，旧版只解码 `AiAskInboxResult` 的调用方自动忽略附加字段，新版客户端可完整获取 AI 生成的 2–3 条上下文追问建议。
   - `--demo` 模式支持多轮追问感知与上下文相关追问芯片生成。
3. **多轮对话 Prompt 与追问建议生成（`crates/plume-ai/src/briefing.rs`）**：
   - 新增 `AiClient::ask_inbox_conversational(question, history, candidates, locale) -> Result<(AiAskInboxResult, Vec<String>)>`（保留原 `ask_inbox` 委托调用，不破坏已有签名）。
   - 仅截取最近 4 轮对话历史并做长度裁剪与分隔符转义后放入 `<conversation_history>...</conversation_history>`，提示模型基于历史上下文解析代词与追问意图，并严格只引用当前候选邮件中的真实 `message_id`，同时输出 2–3 条简洁高价值 `suggested_follow_ups`。
   - 自动复用用户配置的 `Responses API (/responses)` / `Chat Completions` / 本地 CLI 后端。

## 3. Swift 客户端与多轮对话界面设计
1. **`apple/Sources/PlumeClient/PlumeClient+AskInboxChat.swift`**：
   - 定义 `AiAskHistoryTurnPayload` 与 `AiAskInboxConversationalResult`（解码 `answer`、`citations`、`retrieved_count` 及可选 `suggested_follow_ups`）。
   - 提供 `PlumeAPIClient.aiAskInboxConversational(...)`，零修改 `PlumeClient+AI.swift`。
2. **`apple/Sources/PlumeProductivityKit/`**：
   - `AskInboxConversationModels.swift`：定义 `AskInboxChatTurn`（id、question、appliedScope、answer、citations、retrievedCount、suggestedFollowUps、errorMessage、timestamp）、`AskInboxCitationTranslationState`（按 `messageId` 缓存引用标题与摘录的双语译文）。
   - `AskInboxConversationEngine.swift`：
     - 检测引用文本是否为异语种（对比当前 UI 语言，利用 `EmailTranslationHelper`），决定是否高亮显示「译文」胶囊；
     - 构建默认上下文追问芯片回退逻辑；
     - 生成「复制本轮问答摘要 Markdown」与「一键转为跟进草稿」的正文与建议收件人标题；
     - 提供 `--demo` 下外语引用一键双语译文的逼真离线译文支持。
   - `AskInboxConversationL10n.swift`：完整对称 EN / ZH-Hans 双语词典。
3. **`apple/Sources/PlumeAppCore/State/AskInboxConversationController.swift`**：
   - 独立 `@Observable @MainActor` 控制器，管理多轮 `turns: [AskInboxChatTurn]`、`isSubmitting: Bool`、单条引用译文缓存 `citationTranslations`、`submitTurn(...)`、`translateCitation(...)`、`resetConversation()`、`draftFollowUpFromTurn(...)`（通过 `store.prepareNewCompose()` + `store.onRestoreComposeWindow?()` 打开预填好的撰写窗口）。
4. **`apple/Sources/PlumeProductivityUI/Views/` & `InboxBriefingSheet+AskInbox.swift`**：
   - `AskInboxCitationCardView.swift`：增强型引用卡片——支持语言识别微徽章、一键「译文 / 原文」双语对照切换（真实 AI 模式调用 `store.client.aiTranslateText`，`--demo` 未开 AI 时走离线高质量演示译文）、以及「打开原邮件」按钮。
   - `AskInboxChatThreadView.swift`：流畅多轮对话时间线，展示每轮用户提问气泡 + 生效范围标签 + AI 回答卡 + 引用折叠/展开区 + 最新一轮下方的 3 个智能追问芯片 + 操作条（「复制回答」「转为跟进草稿」「新对话」）。
   - `InboxBriefingSheet+AskInbox.swift`：接入 `AskInboxConversationController` 与 `AskInboxChatThreadView`，在输入栏旁增加「新对话」按钮，保留原有 ScopeBar、Starter Prompts 与最近提问历史交互体验，确保文件 ≤ 680 行。

## 4. 红线与约束
- Rust 严守 `#![forbid(unsafe_code)]`，禁止破坏 `AiAskInboxResult` 现有公开结构体定义。
- Swift 零第三方依赖；所有文件 ≤ 800 行；不编写、不运行单元测试（高速模式）。
