# 规则模板库 AI 跨语言关键词扩展、自然语言定制与双语命中演练工作室（AI Rule Templates Multilingual Keyword Expander, NL Customizer & Live Match Studio）

## 1. Problem & Opportunity
`RuleTemplatesGalleryView`（位于 `Settings -> Rules` 的规则模板画廊）提供了发票/收据、订阅简报、重要客户、物流追踪、验证码/安全提醒等精选内置规则模板（`MailRuleTemplate.builtInTemplates()`）。然而在跨语言办公用户的真实邮箱中，这些模板面临三个突出痛点：
1. **单语关键词漏抓**：内置模板的条件词往往偏英文或单一语种，面对中文（“发票/电子客票/报销/运单”）、日文（“請求書/領収書/配送”）、德文（“Rechnung/Lieferung”）、法文（“Facture/Expédition”）等跨国邮件时大量漏匹配；
2. **不敢直接安装**：用户无法在安装模板前直观看到“如果把这套规则扩展到中/英/日/德多语种关键词，会命中我当前邮箱里哪几封真实邮件？是否会误伤普通对话或重要合同？”；
3. **缺少自然语言微调模板**：用户常常只想基于某个模板说一句母语需求（例如“保留发票模板，但同时匹配日文請求書和中文电子发票，并且跳过来自公司内部域名的邮件，命中后自动标星并归类”），不愿手工逐条拼装十几个 `RuleCondition`。

本特性在 `RuleTemplatesGalleryView` 中原生集成 **AI 跨语言规则模板架构师与多语种关键词扩展工作室（Inline AI Drawer + Dedicated 780×580 Studio）**，实现一键多语种同义词扩展、自然语言定制模板、基于本地真实邮件的双语命中演练与误伤预警，以及一键直接安装或带入可视化规则编辑器微调。

## 2. User Experience & Capabilities

### 2.1 内嵌 AI 模板多语种洞察抽屉（`RuleTemplatesAiDrawerView`）
- **入口**：在 `RuleTemplatesGalleryView` 头部操作区及展开态顶部新增紧凑型 AI 入口按钮（`AI Multilingual Customizer` / `AI 多语种模板定制`），同时允许在每个模板卡片快速唤起针对该模板的 AI 多语种扩展。
- **抽屉摘要**：
  - 展示当前选定模板的**跨语种覆盖度评估**（原生语种 vs AI 扩展后的 `EN / ZH / JA / KO / DE / FR / ES` 覆盖语种数）、新增多语种关键词预览标签、预计命中邮件数与误伤风险等级；
  - 提供一键 **直接安装多语种增强规则（Install Localized Rule）**、**在规则编辑器中打开（Open in Rule Editor）** 与 **打开完整工作室（Open Studio）**。

### 2.2 独立模态工作室（`RuleTemplatesAiStudioSheetView`，780×580）
- **Tab 1 — 多语种关键词扩展与自然语言定制（Multilingual Expander & NL Customizer）**：
  - 顶部模板选择器（列出全部 `MailRuleTemplate.builtInTemplates()`）+ 目标语种包多选胶囊（`EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`，默认勾选 `EN + ZH + JA`）；
  - 自然语言微调输入框（例如“同时覆盖德文 Rechnung 与法文 Facture，排除内部域名，命中后标记已读并归类”），点击 **AI 扩展与编译（Expand & Compile）** 实时生成结构化 `MailRule` 草案；
  - 清晰展示：双语规则名称、原生条件 vs AI 新增多语种条件 Diff（每条条件附带中文/英文自然语言释义，可逐条勾选启用/禁用）、动作列表与防误伤建议（如自动切换 `matchMode = .any` 或提醒添加排除条件）。
- **Tab 2 — 双语命中演练与团队共享文档（Live Inbox Dry-Run & Bilingual Policy Doc）**：
  - 对编译出的 `MailRule` 草案立即在 `store.messages`（以及远端 `store.previewMailRule` 若可用，失败自动回退本地实时匹配引擎）执行 Dry-Run 演练，列出命中的跨语种邮件样本、高亮命中的具体条件与语种、以及潜在误伤提示（False-Positive Risk）；
  - 生成可导出的 7 语种规则策略说明文档（Markdown），支持一键复制，以及底部 **一键安装为生效规则（`store.saveMailRule`）** 与 **送入可视化规则编辑器微调（`store.openNewRuleEditor(template:)`）** 双闭环动作！

### 2.3 实时 AI、术语锁、缓存与 `--demo` 体验
- **实时 AI 驱动**：优先调用 `store.client.aiParseMailRule(prompt:accountId:)` 与 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`（携带 `TranslationGlossaryStore.shared.rpcGlossaryParams` 保留用户专属项目名/品牌术语），确保多语种关键词精准地道；离线或远端不可用时自动无缝回退至内置的多语种领域同义词库（覆盖发票/账单、物流、新闻订阅、安全/OTP、会议日程、VIP 客户 6 大类 7 语种高频词库）。
- **6 小时 FNV-1a SQLite KV 缓存**：复用 `store.client.getTranslationCache` / `setTranslationCache`，缓存键涵盖模板 ID、选定语种包集合、自然语言微调指令、UI 语言与术语表指纹（`--demo` 下跳过持久化）。
- **Fact Guard 安全守卫**：校验生成的所有 `RuleCondition` 字段/操作符均合法非空、不会产生空值通配符导致误匹配全箱邮件、至少保留 1 条有效 `RuleAction` 且 `stopProcessing` 语义清晰。
- **开箱即用 `--demo` 演示数据**：在 `store.isDemoMode || store.launchDemoMode` 下直接提供高仿真跨语种发票/收据与物流模板扩展演练数据（含中/英/日/德命中样例与误伤提示），确保 `--open-settings rules` 视觉验收开箱即用。

## 3. Architecture & Module Boundaries
- **纯领域层（`PlumeTriageKit`，仅依赖 `PlumeModels`，对外符号 `public`）**：
  - `RuleTemplatesAiModels.swift`：`RuleTemplateAiLanguagePack`、`RuleTemplateAiConditionDiff`、`RuleTemplateAiMatchSample`、`RuleTemplateAiRiskLevel`、`RuleTemplateAiFactCheck`、`RuleTemplateAiLocalizedPlan` 等 `Sendable & Codable` 模型。
  - `RuleTemplatesAiEngine.swift`：FNV-1a 64-bit 6h 缓存编解码、内置 7 语种领域关键词扩展词典与确定性本地编译器、AI 提示词构造与容错 JSON 解析器、Fact Guard（拦截空值通配符与无效条件）、本地零延迟 Dry-Run 邮件匹配模拟器、以及 `materializeMailRule(priority:enabledConditionIds:)` 规则构建器与 `--demo` 样本引擎。
  - `RuleTemplatesAiL10n.swift`：100% 键对称的 EN 与 ZH-Hans 本地化字典。
- **UI 层（`PlumeTriageUI`，不改 `PlumeModels` / `PlumeAppCore` / `PlumeApp` / Rust）**：
  - `RuleTemplatesGalleryView.swift`（当前 503 行）：极简接入（≤ 45 行改动），新增 AI 状态、画廊头部与模板卡片快捷 AI 触发入口、抽屉插槽与 Studio Sheet 绑定，总行数严格 ≤ 565 行。
  - `RuleTemplatesGalleryView+AiLocalizer.swift`：承载 `aiParseMailRule` + `aiTranslateText` 实时调用、6h SQLite KV 缓存读写、Dry-Run 演练（`store.previewMailRule` + 本地匹配）、一键安装 `store.saveMailRule` 与打开编辑器 `store.openNewRuleEditor(template:)`。
  - `RuleTemplatesAiDrawerView.swift`：Plume Atelier 内嵌多语种模板扩展抽屉。
  - `RuleTemplatesAiStudioSheetView.swift`：780×580 双 Tab 多语种扩展定制、实时演练与一键安装弹窗。

## 4. Non-Goals & Redlines
- 严禁修改 `SettingsView+Rules.swift`、`RulesAuditorAndSimulatorView.swift`、`RuleExecutionLogView.swift`、`PlumeModels`、`PlumeAppCore`、`PlumeApp` 或任何 Rust crate。
- 严禁引入第三方 Swift 包；严禁写入任何真实 API Key；所有单文件严格 ≤ 800 行。
- 极速零编译模式：本票专注高质量可编译生产代码，不编写单元测试，不执行编译、测试或行数检查脚本。
