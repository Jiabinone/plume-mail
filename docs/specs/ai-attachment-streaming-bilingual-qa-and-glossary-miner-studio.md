# Attachment AI Live Streaming Bilingual Q&A, Reasoning Trace & Term Miner Studio

## 1. 背景与痛点
当前 `AttachmentAiStudioSheetView` 的「Ask Document（文档问答）」标签页仍调用非流式 `store.client.aiDraftReply(...)`：
- 提问 PDF/合同/报价单/财报附件时，用户只能等待静态转圈，看不到 Responses API 实时流式输出与思考过程，也无法中途停止；
- 缺少**双语对照回答与原文/译文证据引用**：跨语种合同或技术附件中，用户希望用母语看懂结论，同时并排核对附件里的原文摘录及其精准译文；
- 附件中常出现关键项目代号、法务专名、产品型号或行业术语，目前无法在阅读问答时一键挖掘并锁入 SQLite 翻译术语词库（`ai.glossary_upsert`）供后续整封邮件与列表翻译复用；
- 缺少将问答结论与双语引文一键带入写信/回复草稿的闭环。

## 2. 目标与核心能力
1. **Responses API 实时流式文档问答与可折叠思考轨迹**：
   - 将附件文档问答升级为通过 `AiCompleteStreamHub.shared.start(...)`（底层走 `ai.complete_text_stream` / Responses API `/responses`）实时流式输出，支持实时增量渲染、可折叠 Reasoning Trace 思考过程、TTFT / 吞吐速率 / SQLite 术语命中数遥测条，以及一键停止流式生成（`AiCompleteStreamHub.shared.cancel(using:)`）。
2. **双语回答 + 原文/译文证据对照 + 事实守卫**：
   - 支持切换问答输出模式（**目标语精解 + 双语引文** / **纯目标语**），每轮问答解析并展示：
     - 目标语核心结论（`answer`）
     - 附件原文逐字证据引文（`verbatimQuote`）与对应译文（`translatedQuote`）以及章节/页码线索（`sectionHint`）
     - 自动数值/币种/日期事实一致性徽章（核对回答中出现的金额、比例、日期是否均来自附件原文，防 AI 幻觉串数）。
   - 提供针对附件类型的智能追问快捷芯片（如“提炼付款与违约条款”“核对所有金额与截止日”“总结风险点与需澄清问题”）。
3. **附件专有名词一键挖掘并锁入 SQLite 术语词库**：
   - 在问答流式返回或手动点击「从附件挖掘术语」时，提取附件中的高频/关键专有名词候选（原文 `sourceTerm`、建议译文 `targetTerm`、保留原文标记 `preserveOriginal`、领域 `domain`、说明 `note`）。
   - 每条术语卡片支持一键「锁入全局词库」，真实调用 `store.client.upsertTranslationGlossary(entries:)` 写入 Rust SQLite 词库，并显示「已入库」状态徽章。
4. **一键引文回信与导出**：
   - 支持将某轮双语问答（结论 + 原文/译文证据）一键复制为 Markdown，或一键创建带双语引文的回复草稿（填充 `store.composeState` 并提示/打开写信窗口，或通过回调交由宿主触发）。
5. **完整 `--demo` 离线演示与实时流式模拟**：
   - 当未开启实时 AI 且处于 `--demo` 模式时，基于附件文本与文件名提供高度真实的确定性流式打字 + 思考过程回放、双语引文与 4–5 条精选术语候选，确保零配置也能丝滑体验。

## 3. 架构与文件边界
- `PlumeAttachmentsKit`（纯 Swift 模型、Prompt 构建、流式解析、事实守卫与 L10n，无第三方依赖）：
  - `AttachmentStreamingQaModels.swift`：`AttachmentQaAnswerMode`、`AttachmentMinedGlossaryCandidate`、`AttachmentFactCheckBadge`、`AttachmentStreamingQaTurn`、`AttachmentStreamingQaTelemetry`、`AttachmentQaQuickPrompt`。
  - `AttachmentStreamingQaEngine.swift`：构建 Responses API 双语问答与术语挖掘 Prompt（兼容自由文本实时预览 + 结构化分隔段/JSON 尾块解析）、`verifyNumericFacts(answer:sourceText:)` 数值事实核验、Markdown 导出、回信引文格式化、确定性 `--demo` 问答与术语候选生成器。
  - `AttachmentStreamingQaL10n.swift`：EN / ZH 完整双语词典（key 前缀 `att_stream_qa.*`）。
- `PlumeAttachmentsUI`：
  - `AttachmentAiStudioSheetView.swift`：将原有 `askTabView`、`qaTurnCard`、`submitQuestion` 迁移至扩展文件 `AttachmentAiStudioSheetView+StreamingQa.swift`，保持主文件净瘦身（≤ 650 行），新增轻量 `@State` 属性支持流式问答与术语挖掘。
  - `AttachmentAiStudioSheetView+StreamingQa.swift`：接入 `AiCompleteStreamHub.shared`，实现流式问答生命周期管理、停止/重试、思考轨迹折叠状态、术语挖掘触发、SQLite `upsertTranslationGlossary` 写入、以及复制/插入草稿闭环。
  - `AttachmentStreamingQaCardsView.swift`：拆分独立子视图——流式实时渲染气泡 + 可折叠 Reasoning Trace 卡片、双语对照证据块、数值事实守卫徽章、术语候选横向芯片/列表与「一键锁入词库」按钮。

## 4. 红线与非功能要求
- 零第三方 Swift 依赖，严格 Swift 6 并发安全（`Sendable`、`@MainActor`）。
- 单文件严格 ≤ 800 行。
- EN / ZH 双语键 100% 对称，不得出现裸 key 或中英硬编码混写。
- 严禁在代码中硬编码任何真实 API Key。
