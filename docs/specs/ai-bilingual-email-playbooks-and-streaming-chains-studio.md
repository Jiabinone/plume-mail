# AI Multi-Step Bilingual Email Playbooks & Live Streaming Prompt Chain Studio

## 1. 背景与痛点
面对高价值的复杂外语邮件（海外供应商报价、跨国合同条款、线上故障升级、高管跨区同步），用户往往需要连续做 2–4 个相互依赖的动作：先双语提炼核心事实与金额日期 → 再做潜台词/商业风险拆解 → 最后起草对方语言的得体回复或双语内部交接备忘。
Plume Mail 现有的单条自定义提示词（`AiCustomPromptsLibrary`）与单个独立 AI 工具只支持单步调用，无法把上一步 AI 结论（尤其是用户人工微调后的结果）自动喂给下一步，也缺乏一套可复用、可流式观看每步思考过程的 **多步 AI 双语工作流剧本（Playbooks）**。

## 2. 产品目标与核心能力
1. **可串联的多步 AI 双语剧本模型与持久化存储（`PlumeProductivityKit`）**
   - 每个 `AiEmailPlaybook` 包含 2–4 个有序步骤（`AiEmailPlaybookStep`），每步独立声明：
     - 标题、步骤图标、AI 场景路由（`AiStreamingScenarioOption`：`.translation` / `.analysis` / `.compose` / `.triage`）；
     - 输出语言策略（`followUi`、`matchSender`、`explicit(TranslationTargetLanguage)`、`bilingualSideBySide`）；
     - 是否自动注入 SQLite 专业术语词库（`injectStoredGlossary`）；
     - 提示词模板，支持上下文与链式变量插值：`{{subject}}`、`{{sender}}`、`{{body}}`、`{{thread_context}}`、`{{prev_output}}`、`{{step_1_output}}`、`{{step_2_output}}`、`{{ui_language}}`、`{{sender_language}}`。
   - 内置 **4 套开箱即用的高价值跨语种专业剧本**（全 EN/ZH 双语本地化）：
     1. **外语邮件全链路精解 → 风险洞察 → 目标语速回**：Step 1 术语锁定双语核心摘要与数值清单 → Step 2 隐含诉求与沟通风险核查 → Step 3 匹配发件人语种的地道回复草稿 + 母语回译；
     2. **供应商报价/合同收件 → 结构化对比表 → 谈判反提案**：Step 1 提取价格/周期/条款 Markdown 表 → Step 2 商业风险与缺失项审计 → Step 3 礼貌跨语种砍价/澄清回复；
     3. **事故/客诉升级 → 根因双语脉络 → 内外双受众通报**：Step 1 故障时间线与责任缺口 → Step 2 内部中文/母语复盘简报 → Step 3 对外客户安全口径通报；
     4. **长文周报/战略邮件 → 高管三行结论 → 待办清单与委派文案**：Step 1 跨语种执行摘要 → Step 2 拆解可执行行动项（含负责人与截止日）→ Step 3 一键委派邮件草稿。
   - **自定义剧本工坊与本地持久化（`AiEmailPlaybookStore`）**：支持新建、复制内置剧本改造、增删改/重排步骤、Pin 置顶常用剧本，以及带上限校验的 JSON 持久化（`UserDefaults`）与一键导入/导出。
2. **实时流式分步执行器与可编辑中间态（`AiEmailPlaybooksStudioSheetView` + `AiEmailPlaybookStepCardView`）**
   - 串联调用已贯通的 Rust `ai.complete_text_stream`（`AiCompleteStreamHub.shared`），逐步骤自动推进：
     - 每一步实时渲染 **Responses API 流式正文** + **可折叠思考过程（Reasoning Trace）** + **TTFT/吞吐速率/术语命中数徽章**；
     - 支持 **「一键连跑全部步骤」**、**「仅重跑当前步及后续」**、**「随时停止」**；
     - **人类在环（Human-in-the-Loop）步骤编辑**：用户可直接编辑任意已完成步骤的输出内容（如修正 Step 1 中的某条业务决策或预算上限），再点击「从此步继续执行后续步骤」，下一步自动注入修改后的 `{{prev_output}}`！
   - **一站式成果交接**：
     - 一键复制整套多步双语卷宗（Markdown）；
     - 一键将最终回复步骤送入写信窗口（`store.openCompose(...)` 自动带入收件人、主题与正文）；
     - 支持在「无当前选中邮件」时（例如从 Settings → AI 进入）以内置跨语种演示邮件上下文直接试跑剧本。
3. **双入口无缝发现（严格零冲突）**
   - **阅读器工具栏入口**：自包含按钮组件 `AiEmailPlaybooksButtonView(store:detail:)`，仅用 ~6 行接入 `MessageDetailView+Toolbar.swift`（当前 461 行，不触碰 `MessageDetailView.swift`！），点击即携带当前邮件与会话上下文打开剧本工作室。
   - **Settings → AI 入口**：在 `AiCustomPromptsSettingsCardView.swift`（当前 411 行，不触碰 `SettingsView+AI.swift`！）底部增加「AI 多步剧本工坊（Playbooks）」快捷按钮，方便管理与编排自定义剧本链。

## 3. 架构与文件边界约束
- 严禁引入第三方 Swift 依赖包；所有新建与修改文件严格 `<= 800` 行。
- 严禁触碰在途路径与前两张票的 `owned_paths`（不碰 `MessageDetailView.swift`、`SettingsView+AI.swift`、`AppStore+Events.swift`、`ComposeWindowView*`）。
- 串联执行循环必须在 `onDisappear` 与用户点击 Stop 时立即取消 Task 与 `AiCompleteStreamHub.shared.cancel(using:)`，绝不残留后台任务。
