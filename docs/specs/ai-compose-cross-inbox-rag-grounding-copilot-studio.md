# Compose Cross-Inbox Bilingual RAG Grounding & Prior-Commitment Copilot Studio

## 1. 背景与痛点
跨语言重度办公用户在写信或回信时（例如向海外客户确认报价、交付日期、合同条款或项目里程碑），最耗时且最容易出错的环节往往不是“怎么润色句子”，而是：
1. **跨会话与跨语种查证困难**：关键数据（报价、SLA、约定时间、发票号）散落在数周前的另一串邮件中，且可能是中文/日文/英文混合；
2. **前后承诺自相矛盾风险**：草稿中写下的价格、时间或范围可能与之前发给该客户或内部同事的邮件承诺不一致；
3. **跨语种引用起草低效**：找到历史邮件后，仍需手动翻译原文片段、整理措辞再组织成地道目标语回复。

目前 Plume Mail 的 `Ask My Inbox` 位于 `InboxBriefingSheet` 内，与写信窗口割裂；写信窗口内缺少直连本地 SQLite/FTS5 跨语种检索 + Responses API 流式推理的「历史上下文溯源与承诺核验副驾」。

## 2. 产品目标与核心能力
1. **草稿感知自动检索与跨语种证据召回（`ComposeRagGroundingEngine`）**
   - 自动解析当前写信草稿的 `to`、`cc`（提取收件人邮箱/组织域名）、`subject` 与 `body` 关键词（金额、日期、单号、核心议题），生成智能默认检索问句，同时允许用户输入任意自然语言检索词（中文搜英文/日文邮件或反之）。
   - 并行调用现有 Daemon RPC（`client.aiAskInboxConversational` + `client.searchMessages`）执行全邮箱跨会话召回，按收件人匹配度、时间新近度与事实密度排序并去重，产出结构化 **历史证据卡片（`ComposeRagEvidenceItem`）**：
     - 发件人、日期、主题、语种标签、相关性理由、原文核心摘录；
     - 支持 **一键行内双语译文核验**（调用 `client.aiTranslateText` 翻译外语证据摘录，并缓存于当前会话）；
     - 支持勾选/固定（Pin）1–5 条核心证据作为后续核验与起草的权威事实源；
     - 支持 **一键插入规范引用块**（如 `> On 2026-12-18, Kenji wrote: ...` 或双语对照引用块）直接写入写信正文。
2. **三标签实时流式工作台（`ComposeRagGroundingStudioSheetView`）**
   复用已贯通的 Rust `ai.complete_text_stream`（`AiCompleteStreamHub.shared`），提供真实 Responses API `/responses` 实时流式输出 + 可折叠 **思考过程（Reasoning Trace）** + TTFT/吞吐速率 HUD + SQLite 术语词库自动注入：
   - **Tab 1 — 跨邮箱证据与双语引用（Evidence & Quotes）**：搜索栏 + 自动派生查询芯片（如“与该收件人往来”、“报价与金额”、“交付与截止日”）+ 证据卡片列表（Pin / 行内翻译 / 插入引用）。
   - **Tab 2 — 历史承诺一致性流式审计（Consistency Audit）**：将当前写信草稿与已固定历史证据送入 `AiCompleteStreamHub.shared`，实时流式比对并输出：
     - 数值/日期/金额/范围冲突清单（如草稿写 `$12,000`，而 12 月 18 日历史邮件承诺 `$11,500`）；
     - 遗漏未回应的历史承诺点；
     - 建议修正句（支持一键追加或替换修正到草稿，并保留一键撤销）。
   - **Tab 3 — 基于证据流式生成双语段落（Grounded Bilingual Draft）**：选择目标语言（默认自动匹配收件人语言 / `suggestedTranslateLanguage`）、文化语气（Professional / Warm / Executive / Concise）及写作意图芯片（如“引用历史报价并确认”、“礼貌澄清变更原因”、“对齐交付里程碑”），结合已固定证据实时流式生成地道目标语段落 + 可选母语回译核验段，支持 **一键插入末尾 / 替换草稿 / 复制**，插入后保留即时撤销快照。
3. **零冲突写信入口（严格避让在途 `ComposeWindowView+Toolbar.swift`）**
   - 在 `ComposeWindowView+Polish.swift` 的 `polishMenu` 中新增清晰菜单项「跨邮箱上下文溯源与核验（Cross-Inbox RAG Grounding）」，并通过独立的 `ComposeWindowView+RagGrounding.swift` 与轻状态桥接器承载 sheet，**不触碰 `ComposeWindowView+Toolbar.swift`（在途）与 `ComposeWindowView.swift`（已 785 行接近红线）**。
4. **`--demo` 模式与 EN/ZH 双语对称**
   - `--demo` 模式下提供贴合演示收件人与演示收件箱的 4 条跨语种（英/日/中）历史证据卡片（含报价冲突与日期承诺），支持完整行内翻译、流式一致性审计与流式双语段落生成和一键插入正文。
   - 全部 UI 文案统一由 `ComposeRagGroundingL10n` 管理，`en` 与 `zh-Hans` 双语键 100% 一致。

## 3. 架构与文件边界约束
- 严禁引入第三方 Swift 依赖包；所有文件严格控制 `<= 800` 行。
- 严禁触碰 `ComposeWindowView+Toolbar.swift`、`ComposeWindowView.swift`、`AppStore+Events.swift`、`ComposeBilingualCowriter*`。
- 所有流式请求均通过 `AiCompleteStreamHub.shared.start(...)` 与 `cancel(...)` 驱动，关闭 sheet 或切换 Tab 启动新流时正确取消前序流，防止串流。
