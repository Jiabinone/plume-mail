# Cross-Inbox AI Bilingual Comparison Matrix & Multi-Thread Research Studio

## 1. 背景与痛点
重度跨语言办公用户经常在收件箱中分散收到多封不同语种（英/中/日/德/法）的同类关键邮件——例如 3–5 家供应商报价单、多地区团队周报、多份候选人/合作伙伴方案、或同一项目跨月变更邮件。
当前 Plume Mail 中：
- `Ask My Inbox` 输出的是纯段落文字回答，难以一眼横向对比价格、SLA、交期、风险条款与缺失项；
- `Multi-Select Batch` 需要用户先在列表里手动筛选并逐封多选；
- 阅读器内的 `Decision Matrix` 仅针对单封邮件内部选项，无法跨多封/多语种邮件聚合对比。

用户迫切需要一个**直接从 `Ask My Inbox` 唤起的「跨邮件双语对比矩阵工作室」**：输入一个跨邮件研究命题，自动召回相关多语种邮件，通过 Responses API 实时流式推理生成**结构化双语横向对比矩阵 + 归一化指标 + 风险/优胜标注 + 可点引用溯源**，并一键导出 Markdown/CSV 或写入高管汇报草稿。

## 2. 目标与核心能力
1. **入口与非侵入集成**：
   - 在 `InboxBriefingSheet+AskInbox.swift` 的 Ask My Inbox 顶部工具区放置紧凑雅致的 `CrossInboxMatrixTriggerButtonView`（「双语对比矩阵 / Compare Matrix」按钮，自带独立 sheet 状态管理，不修改 `InboxBriefingSheet.swift`）。
2. **跨邮件自动召回与语料挑选条**：
   - 提供 4 个高频研究预设（如「供应商报价与 SLA 对比」「跨团队里程碑与风险矩阵」「合同/审批关键条款比对」「本周多语种高优议题全景」）+ 自由研究问题输入框 + 输出语言切换（简体中文 / English / 日本語 / Deutsch / Français）。
   - 根据关键词与语义词根从 `store.messages` 本地快速召回候选邮件（最多 6 封），以可勾选来源芯片（显示发件人、主题、语种标签、日期）呈现，用户可勾选增减参与对比的邮件集合。
3. **Responses API 实时流式推理 + 可折叠思考轨迹**：
   - 通过 `AiCompleteStreamHub.shared.start(...)`（`ai.complete_text_stream`）发起实时流式综合分析，支持可折叠 Reasoning Trace 思考过程、TTFT/速率/术语词库注入计数与一键停止。
   - 实时流式预览阶段展示增量文本，完成后自动解析为结构化双语对比矩阵。
4. **结构化双语横向对比矩阵（`CrossInboxMatrixTableView`）**：
   - 顶部展示**高管决策建议卡**（Recommendation Summary + 最佳方案/最高风险高亮徽章 + 仍需追问的空白问题列表）。
   - 主体为支持横向滚动的 Atelier 对比网格：**评估维度（行） × 候选邮件/实体（列）**：
     - 支持一键切换单元格显示模式：**双语对照**（译文主值 + 原文小字对照） / **仅目标语**；
     - 每个单元格可带状态标记（`best` 优胜绿标、`risk` 风险红标、`missing` 未提及灰标、`neutral` 中性）；
     - 每列列头与单元格附带可点击 `[#N]` 引用芯片，点击即可直接跳转到对应邮件（`store.openCitedMessage(id:)`）。
5. **一键导出与写信闭环 + 完整 `--demo` 体验**：
   - 支持一键「复制 Markdown 表格」、「复制 CSV」、「生成双语决策汇报邮件」（调用 `store.prepareNewCompose()` 预填双语标题与对比矩阵正文并打开/提示写信窗口）。
   - `--demo` 模式下提供 3 封多语种真实感报价/项目提案（英文 AWS/Cloud 报价、日文东京节点 SLA 方案、中文合规与成本评估），模拟丝滑流式输出与完整双语对比矩阵。

## 3. 架构与文件边界
- `PlumeProductivityKit`：
  - `CrossInboxMatrixModels.swift`：`CrossInboxMatrixPreset`、`CrossInboxMatrixCellDisplayMode`、`CrossInboxMatrixCellStatus`、`CrossInboxMatrixColumn`、`CrossInboxMatrixCell`、`CrossInboxMatrixRow`、`CrossInboxMatrixReport`、`CrossInboxMatrixCandidate`。
  - `CrossInboxMatrixEngine.swift`：候选邮件跨语种评分召回、Responses API 流式 Prompt 构建、容错 JSON/Markdown 解析器、Markdown/CSV/Compose 汇报导出器、确定性 `--demo` 多语种矩阵与思考轨迹生成器。
  - `CrossInboxMatrixL10n.swift`：EN / ZH 100% 对称词典（key 前缀 `cross_matrix.*`）。
- `PlumeProductivityUI`：
  - `CrossInboxMatrixTriggerButtonView.swift`：Ask My Inbox 紧凑触发按钮，自持 `@State private var showStudio = false` 并挂载 `.sheet`。
  - `CrossInboxMatrixTableView.swift`：响应式双语对比网格、状态徽章、双语单元格切换、高管建议卡与待追问清单。
  - `CrossInboxMatrixStudioSheetView.swift`：900×640 Atelier 工作室主视图（命题输入与预设条、邮件候选勾选条、`AiCompleteStreamHub.shared` 实时流式与可折叠思考轨迹面板、矩阵视图与底部导出/写信工具栏）。
- `PlumeApp`：
  - `InboxBriefingSheet+AskInbox.swift`：仅新增约 10 行接入 `CrossInboxMatrixTriggerButtonView`（传入 `store` 与 `onOpenCompose` / `onOpenEmail` 回调）。

## 4. 红线与非功能要求
- 严禁触碰 `AiEmailPlaybook*`、`AiCustomPromptsSettingsCardView.swift` 或 `InboxBriefingSheet.swift`。
- 零第三方依赖，严格 Swift 6 并发安全，所有文件 ≤ 800 行，EN/ZH 双语键 100% 对称，严禁写入真实 API Key。
