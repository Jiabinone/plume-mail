# 单封邮件行动任务 AI 深度双语挖掘、优先级排序与跨语言确认/委派草稿工作室（AI Per-Message Action Tasks Bilingual Extractor, Priority Strategist & Delegation Studio）

## 1. Problem & Opportunity
阅读器内的 `EmailActionTasksCardView`（位于 `PlumeProductivityUI`）目前依赖零延迟本地正则（`EmailActionTaskExtractor`）为当前邮件生成行动清单，并支持导出至 Apple Reminders。但在跨语言与高密度的日常邮件场景中，仅靠静态正则存在明显短板：
1. **隐性承诺漏提**：委婉的商务措辞（如“Would appreciate your sign-off before Tokyo open”、“下周二前麻烦再确认下报价单差异”、“木曜までにご確認いただけますでしょうか”）常被正则遗漏；
2. **责任主体与优先级混淆**：正则无法区分“我需要做的事（Owner: Me）”、“等对方交付的事（Owner: Sender）”与“需转交同事的事（Owner: Colleague）”，也无法按紧急度排序；
3. **跨语言执行与回信断层**：外语邮件提取出的原文任务直接导入 Apple Reminders 不便于母语快速扫读，而确认 ETA 或转交同事时仍需手动切换语言重写一遍并核对日期/金额细节。

本特性直接在 `EmailActionTasksCardView` 中无缝集成 **单封邮件行动任务 AI 双语副驾驶（Inline AI Drawer + Dedicated 780×580 Studio）**，将「深度挖掘隐性任务 → 双语规范化并一键采纳进当前清单/Reminders → 生成带回译核验的跨语言 ETA 确认/委派回复」打通为一条丝滑闭环。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 行动洞察抽屉（`EmailActionTasksAiDrawerView`）
- **入口**：在 `EmailActionTasksCardView` 头部操作区新增紧凑型 AI 挖掘按钮（`AI Deep Tasks` / `AI 深度任务`），保持展开态卡片轻盈不拥挤。
- **核心展示**：
  - 统计胶囊（新增发现任务数 / 我方待办数 / 待对方确认数 / 紧急项数）+ Fact Guard 数值与截止日保真标识；
  - 展示 AI 从当前邮件（`store.selectedDetail`）挖掘出的任务预览（含原语任务标题 + 术语锁双语译文、责任方徽章 `Me` / `Sender` / `Colleague`、优先级 `Urgent` / `High` / `Normal`、截止时间提示）；
  - **一键采纳格式切换**：支持按「母语译文 / 原文 / 双语对照」三种格式将缺失任务一键加入当前邮件任务列表（直接调用 `onAddTask(formattedTitle)`，与现有持久化与 Apple Reminders 导出完全打通！）。
- **快捷入口**：一键 **全部采纳新增任务（Adopt New Tasks）** 或打开 780×580 完整工作室。

### 2.2 独立模态工作室（`EmailActionTasksAiStudioSheetView`，780×580）
- **Tab 1 — 深度双语挖掘与清单规范化（Deep Mining & Bilingual Adopt）**：
  - 按责任方（全部 / 我方负责 / 等待对方 / 建议委派）筛选 AI 挖掘的行动项；
  - 每项展示原文依据摘录（Source Evidence）、动词开头的 Reminders 规范化标题（目标语 + 原语双行对照）、推断截止日与阻塞风险说明；
  - 区分“已在清单中”与“新发现”，支持单条采纳、全选批量采纳（通过 `onAddTask`）以及复制双语 Markdown 行动简报。
- **Tab 2 — 跨语言 ETA 确认与委派回复（Bilingual Confirm & Delegate Reply）**：
  - 场景模式切换：**向发件人确认承诺与 ETA（Confirm Commitments）** vs **委派给同事跟进（Delegate Handoff）**；
  - 语气选择（简洁执行 / 专业礼貌 / 温和协商）+ 7 语种目标输出（`zh-Hans` / `en` / `ja` / `ko` / `de` / `fr` / `es`，默认自动匹配发件人/邮件语言）；
  - 同步展示目标语回复正文与用户母语**回译核验（Back-Translation）**，以及数字/日期 Fact Guard 对比；
  - 支持一键复制或直接调起 Compose 回复（当 `store.selectedDetail?.summary.id == messageId` 时调用 `store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: draft.body)`，否则自动复制并提示）。

### 2.3 实时 AI、术语锁、缓存与 `--demo` 体验
- **双引擎实时 AI**：优先结合 `store.client.aiExtractTodos(messageId:outputLanguage:)` 与 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（携带 `TranslationGlossaryStore.shared.rpcGlossaryParams`）完成跨语种深度结构化挖掘与双语回复生成；离线或远端失败时自动降级至确定性多语种启发式分析器（支持 EN/ZH/JA/DE 隐性承诺句式识别）。
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖 `messageId`、当前 `tasks` 标题签名、UI 语言与术语表指纹（`--demo` 下跳过持久化）。
- **Fact Guard 事实守卫**：提取邮件原文中的关键日期、金额、编号，核验 AI 挖掘的任务与生成的跨语言回复未遗漏或篡改关键事实。
- **丰富 `--demo` 演示数据**：在 `store.isDemoMode || store.launchDemoMode` 下开箱提供贴合演示邮件的高质量 EN / ZH-Hans 双语任务挖掘与跨语言 ETA 确认草稿，保证 `--view unified_inbox` 下直接可测。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumeProductivityKit`，仅依赖 `PlumeModels`，对外符号 `public`）**：
  - `EmailActionTasksAiModels.swift`：`EmailTaskAiOwner`、`EmailTaskAiPriority`、`EmailTaskAiTitleFormat`、`EmailTaskAiReplyMode`、`EmailTaskAiTone`、`EmailTaskAiLanguage`、`EmailTaskAiExtractedItem`、`EmailTaskAiFactCheck`、`EmailTaskAiAnalysis`、`EmailTaskAiReplyDraft` 等 `Sendable & Codable` 模型。
  - `EmailActionTasksAiEngine.swift`：FNV-1a 64-bit 6h 缓存编解码、去重匹配（判断 AI 任务是否已存在于 `tasks`）、确定性多语种隐性承诺挖掘器、AI 提示词构造与容错 JSON 解析器、Fact Guard 数字/日期守卫、7 语种确认/委派草稿兜底生成器与 `--demo` 演示引擎。
  - `EmailActionTasksAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumeProductivityUI`，不改 `PlumeModels` / `PlumeAppCore` / `PlumeApp` / Rust）**：
  - `EmailActionTasksCardView.swift`（当前 529 行）：仅做极简接入（≤ 45 行改动），增加 AI 状态、头部触发按钮、抽屉插槽、Studio Sheet 绑定以及 `onChange(of: messageId)` 状态重置，总行数严格 ≤ 590 行。
  - `EmailActionTasksCardView+AiCopilot.swift`：承载 `aiExtractTodos` + `aiTranslateText` 联合调用、6h SQLite KV 缓存读写、任务采纳去重调用 `onAddTask`、跨语言回复生成及 `expandQuickReplyToCompose` 联动。
  - `EmailActionTasksAiDrawerView.swift`：Plume Atelier 内嵌双语任务洞察抽屉。
  - `EmailActionTasksAiStudioSheetView.swift`：780×580 双 Tab 深度挖掘、规范化采纳与跨语言确认/委派回复弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `ActionItemsHubSheetView.swift`、`MessageDetailView+ActionTasks.swift`、`PlumeModels`、`PlumeAppCore`、`PlumeApp` 或任何 Rust crate。
- 严禁引入第三方 Swift 包；严禁写入任何真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量可编译生产代码，不编写单元测试，不执行编译、测试或行数检查脚本。
