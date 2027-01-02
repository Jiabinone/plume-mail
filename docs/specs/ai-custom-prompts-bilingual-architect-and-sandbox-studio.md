# AI Custom Prompts Bilingual Architect, Variable-Safe Localizer & Live Sandbox Studio

## 1. 背景与用户痛点
Plume Mail 已有自定义 AI 提示词库（`AiCustomPromptsStudioSheetView` / `AiCustomPromptStore`），允许用户在阅读器中复用快捷指令，支持 `{{sender}}`、`{{subject}}`、`{{date}}`、`{{output_language}}`、`{{snippet}}` 等变量插值。但目前纯手工表单存在三大高频痛点：
1. **起草门槛高**：重度办公用户知道目标（如“把英文合同违约条款提炼成中文风险表并起草温和反提案”），但手写结构化 System/User 指令耗时且容易漏掉约束与变量占位符。
2. **跨语种复用脆弱**：多语种团队常需把同一提示词本地化为中/英/日/韩/法/德/西版本，直接机翻极易把 `{{output_language}}`、`{{sender}}` 等占位符误译或破坏花括号，导致插值静默失效。
3. **缺少闭环试跑（Dry-Run）**：修改提示词后必须关窗、选邮件、再触发真实草稿流才能看到效果，无法在工作台内直接用真实邮件或 `--demo` 样本即时试跑、查看双语输出与耗时并一键微调指令。

## 2. 产品目标与核心能力
在不引入任何第三方依赖、不修改后端 RPC 协议的前提下，在 `PlumeProductivityKit` + `PlumeProductivityUI` 为 `AiCustomPromptsStudioSheetView` 注入三大闭环能力：

### 2.1 AI 提示词架构师（Natural-Language Prompt Architect & Quality Audit）
- 在 `AiCustomPromptsStudioSheetView` 头部操作区新增紧凑 **AI Architect / AI 架构师** 开关按钮与 **Live Sandbox / 试跑沙盒** 入口按钮，在编辑区顶部展开可折叠 `AiPromptArchitectDrawerView`（Plume Atelier 卡片风格）。
- 用户用任意自然语言输入目标描述（如“提取外文供应商报价中的隐性费用并生成双语追问清单”），选择目标语种（`TranslationTargetLanguage` 全 7 语种）、期望模式（`draftReply` / `copyPrompt`）与分类（`AiPromptCategory`），一键调用 AI 合成：
  - 建议标题（双语/目标语）、推荐 SF Symbol 图标、分类与执行模式；
  - 结构化提示词模板（明确角色、任务步骤、输出格式、约束红线，并合理嵌入标准 `{{...}}` 占位符）；
  - **Prompt Quality Audit（质量体检分 0–100）**：本地确定性 + AI 联合检查清晰度、输出格式约束、占位符合法性、防幻觉边界，并列出可一键采纳的优化建议；
  - 双语说明（当目标语与当前 UI 语言不同时展示回译说明），支持一键 **Apply to Editor（写入编辑器）** 或 **Save as New（另存为新模板）**。

### 2.2 占位符保真多语种本地化（Token-Shielded Bilingual Prompt Localizer）
- 在 `AiPromptArchitectDrawerView` 中提供 **Localize Current Prompt（本地化当前提示词）** 选项卡：
  - 先通过 **Token Shield** 将 `{{sender}}`、`{{subject}}`、`{{date}}`、`{{output_language}}`、`{{snippet}}`（以及任意 `{{...}}` 占位符）编码为 `[[PLUME_VAR_0]]` 等不可变令牌；
  - 调用 Responses API（`aiDraftReply` 锚定会话或 `aiTranslateText` 回退，结合 `TranslationGlossaryStore.shared` 启用术语词库）翻译/文化适配为目标语种，并支持同时生成面向当前 UI 语言的 **Back-Translation（回译核验）**；
  - 译后自动还原令牌并执行 **Placeholder Integrity Guard（占位符保真核验）**：逐项比对原模板与译文中的占位符集合，标绿“全部保真”或标黄提示缺失/新增变量并提供一键修复；
  - 支持一键 **Replace Draft（替换当前草稿）** 或 **Save Localized Copy（另存为多语种副本）**。

### 2.3 实时邮箱试跑沙盒（Live Prompt Sandbox & AI Refine Loop）
- 独立 Sheet `AiPromptSandboxSheetView`（820×580）：
  - **样本选择器**：下拉选择当前收件箱最近邮件（来自 `store.messages` / `store.selectedDetail`，自动展示发件人+主题），或一键切换内置双语 `--demo` 商务样本邮件；
  - **实景试跑（Run Sandbox）**：使用 `AiCustomPromptEngine.renderInstruction(...)` 渲染最终指令，调用 `store.client.aiDraftReply(messageId:instruction:outputLanguage:)`（真实 Responses API 走 `/responses` 端点）实时生成结果，展示耗时（ms）与输入/输出字符估算；
  - **一键双语对照译文**：沙盒输出区提供 **Translate Output（对照翻译输出）** 开关，经 `aiTranslateText` 将结果翻译为当前 UI 语言或指定目标语并排/分栏对照；
  - **AI 迭代微调（Refine Prompt）**：输入一句话反馈（如“改用 Markdown 表格并更简洁” / “Add risk severity column”），AI 基于当前模板 + 试跑输出生成修订版指令及改动摘要，一键 **Apply Refined Prompt** 回写主编辑器并可立刻复跑。

## 3. 缓存、离线与降级策略
- **SQLite KV 持久化缓存**：Architect 生成与 Localize 本地化结果以 FNV-1a 64-bit 哈希构造稳定键 `prompt_arch:<hash>:<lang>` / `prompt_loc:<hash>:<lang>`，通过 `store.client.getTranslationCache` / `setTranslationCache` 缓存 12 小时（`skipDemoEntries` 避免污染非 demo 缓存），支持手动 Force Refresh。
- **`--demo` 零网络全链路**：当 `store.isDemoMode || store.launchDemoMode` 时，Architect、Localizer、Sandbox Run 与 Refine 全部提供高质量中/英双语确定性离线演示数据与逼真延迟反馈，不发网络请求。
- **非 Demo 且 AI 未启用**：展示本地确定性质量体检与启发式脚手架，并附清晰内联 CTA（`store.selectedSettingsTab = .ai; openSettings()`）直达 AI 设置页。

## 4. 架构边界与模块落点
- **Domain Kit (`PlumeProductivityKit`)**：纯 Swift、无 SwiftUI/AppKit 依赖、严格 Swift 6 `Sendable`：
  - `AiPromptArchitectModels.swift`：数据模型（请求、质量体检报告、Token Shield 映射、本地化结果、占位符保真核验、沙盒试跑与微调结果、缓存信封）。
  - `AiPromptArchitectEngine.swift`：Token Shield 编解码与容错还原、占位符保真校验器、确定性 Prompt Quality Scorer、Responses API Prompt 构造与容错 JSON 解析器、FNV-1a 缓存键、完整 `--demo` 双语离线夹具。
  - `AiPromptArchitectL10n.swift`：EN / zh-Hans 100% 键对称本地化表。
- **UI Kit (`PlumeProductivityUI`)**：
  - `AiCustomPromptsStudioSheetView.swift`：仅新增最小状态、头部双按钮、折叠抽屉挂载与 `.sheet`；同时将原有的 `exportPromptsToPanel()` / `importPromptsFromPanel()` 迁移至 `+AiArchitect.swift` 扩展文件中，确保主文件行数下降并安全控制在 ≤ 770 行。
  - `AiCustomPromptsStudioSheetView+AiArchitect.swift`：AI 编排逻辑（Architect / Localize / Sandbox / Refine / SQLite 缓存 / 导入导出迁移）。
  - `AiPromptArchitectDrawerView.swift`：可折叠架构师与多语种本地化双模式抽屉。
  - `AiPromptSandboxSheetView.swift`：820×580 实时试跑沙盒与 AI 迭代微调 Sheet。
