# Ticket: ask-inbox-conversational-rag-and-bilingual-citations-01

## 目标
将 `Ask My Inbox` 从单轮一次性问答升级为**多轮对话式跨语言邮箱分析师**：支持连续上下文追问、中英双向本地 FTS5 检索增强、引用卡片内一键双语译文核对、上下文追问建议芯片以及「一键转为跟进草稿」行动闭环。

## 允许修改/新建的 `owned_paths`（严禁越界）
- `crates/plume-protocol/src/params.rs`（新增 `AiAskHistoryTurn` 及 `AiAskInboxParams.conversation_history` 可选字段）
- `crates/plume-ai/src/briefing.rs`（新增 `ask_inbox_conversational` 多轮上下文 Prompt 与 `suggested_follow_ups` 解析，保留 `ask_inbox` 兼容签名）
- `crates/plume-daemon/src/rpc/ai_briefing.rs`（跨语言检索词扩展、多轮锚点关键词融合、`conversation_history` 透传、返回附带 `suggested_follow_ups` 的兼容 JSON、增强 Demo 多轮回复）
- `apple/Sources/PlumeClient/PlumeClient+AskInboxChat.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AskInboxConversationModels.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AskInboxConversationEngine.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AskInboxConversationL10n.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AskInboxChatThreadView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AskInboxCitationCardView.swift`（新建）
- `apple/Sources/PlumeAppCore/State/AskInboxConversationController.swift`（新建）
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`（升级 Ask Inbox Tab 接入多轮对话控制器与对话流视图，严控文件 ≤ 680 行）

## 实施清单
1. **Rust 后端多轮上下文与跨语言检索**
   - `crates/plume-protocol/src/params.rs`：定义 `AiAskHistoryTurn`（`question`, `answer`, `#[serde(default)] cited_message_ids: Vec<String>`），并在 `AiAskInboxParams` 末尾添加 `#[serde(default)] pub conversation_history: Vec<AiAskHistoryTurn>`。
   - `crates/plume-ai/src/briefing.rs`：
     - 扩展 `AiAskInboxDraft` 解析可选 `#[serde(default)] suggested_follow_ups: Vec<String>`；
     - 实现 `ask_inbox_conversational(&self, question, history, candidates, locale) -> Result<(AiAskInboxResult, Vec<String>)>`，将最多最近 4 轮安全截断并转义后的对话历史放入 `<conversation_history>`，指导模型理解追问与指代并返回 2–3 条高价值追问建议；原有 `ask_inbox(...)` 委托至 `ask_inbox_conversational(..., &[], ...)`。
   - `crates/plume-daemon/src/rpc/ai_briefing.rs`：
     - 实现 `expand_cross_language_rag_query(question, history)`：自动补全中英高频邮箱同义词（发票/账单/合同/续约/报价/会议/物流/航班/面试/验证码等），并在追问轮自动合并上一轮实体关键词；
     - 通过内部 `AiAskInboxRpcResponse { #[serde(flatten)] base: AiAskInboxResult, suggested_follow_ups }` 返回 JSON，零破坏旧客户端；
     - `--demo` 模式根据问题、历史轮次与检索候选生成有上下文连贯性的回答与 3 条推荐追问。

2. **Swift 客户端、领域引擎与状态控制器**
   - `apple/Sources/PlumeClient/PlumeClient+AskInboxChat.swift`：新增 `AiAskHistoryTurnPayload`、`AiAskInboxConversationalResult` 与 `aiAskInboxConversational(...)` 方法。
   - `apple/Sources/PlumeProductivityKit/`：
     - `AskInboxConversationModels.swift`：多轮 `AskInboxChatTurn`、引用译文模型 `AskInboxTranslatedCitation`；
     - `AskInboxConversationEngine.swift`：异语种引用检测、上下文回退追问生成、Markdown 摘要构建、跟进草稿正文与主题组装、`--demo` 引用离线双语译文；
     - `AskInboxConversationL10n.swift`：EN / ZH-Hans 完全对称双语文案。
   - `apple/Sources/PlumeAppCore/State/AskInboxConversationController.swift`：
     - 管理多轮 `turns`、提交状态 `isSubmitting`、错误态、`needsAiConfig`、以及按 `(turnId, messageId)` 索引的引用双语译文缓存；
     - `submitQuestion(...)` 自动携带最近 4 轮 `conversation_history` 调用 `client.aiAskInboxConversational`，同时保留 `AskInboxScopeController` 范围过滤与历史记录；
     - `toggleCitationTranslation(...)` 在 AI 启用时调用 `store.client.aiTranslateText`，`--demo` 未开 AI 时调用离线高质量译文；
     - `handoffToComposeDraft(turn:store:)` 预填主题与整理后的要点正文并调用 `store.onRestoreComposeWindow?()` 打开撰写窗口。

3. **SwiftUI 多轮对话与引用译文 UI**
   - `apple/Sources/PlumeProductivityUI/Views/AskInboxCitationCardView.swift`：支持原邮件跳转、语言标签以及一键「译文 / 原文」双语切换展示。
   - `apple/Sources/PlumeProductivityUI/Views/AskInboxChatThreadView.swift`：支持自动滚动到最新轮次、用户提问气泡 + Scope 芯片、AI 回答卡、引用列表、3 个可点击追问建议芯片、以及「复制摘要」「转为跟进草稿」「新对话」动作条。
   - `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`：整合 `AskInboxConversationController` 与 `AskInboxChatThreadView`，空对话时仍展示清晰的引导与 Starter Prompts / 最近提问历史；有对话时输入框切换为追问占位文案并在头部提供「新对话」重置按钮。

## 高速开发验收步骤（严禁写测试或运行 `cargo test` / `swift test`）
1. 运行行数红线检查：`bash scripts/check-file-lines.sh`（全部文件 ≤ 800 行，退出码 0）。
2. 运行 Rust 编译检查：`cargo check --workspace`（零错误）。
3. 运行 Swift 编译检查：`swift build --package-path apple --disable-index-store -debug-info-format none`（零错误）。
4. 核对 `#![forbid(unsafe_code)]`、向后兼容 `AiAskInboxParams`/`AiAskInboxResult`、EN/ZH 词典键对称、无硬编码 API Key。
