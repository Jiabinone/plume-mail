# Ticket: ai-custom-prompts-bilingual-architect-and-sandbox-studio-01

## 目标
为 `AiCustomPromptsStudioSheetView` 交付 **AI 自定义提示词架构师、占位符保真多语种本地化与实时沙盒试跑工作室**，让用户能用自然语言生成高质量结构化 Prompt、无损翻译为 7 种语言并保真全部 `{{variable}}` 占位符，且在工作室中直接选邮件实时试跑（Responses API）与一键 AI 迭代微调。

## 严格开发约束（极速零编译模式）
1. **严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、测试、行数脚本与 UI 截图验收统一在每 3 轮的集中验收轮执行）。
2. **文件行数硬红线**：所有新建与修改的 `.swift` 文件**必须 ≤ 800 行**（建议单文件 ≤ 720 行），可用 `wc -l` 静态确认。特别注意：`AiCustomPromptsStudioSheetView.swift` 当前为 778 行，务必把现有的 `exportPromptsToPanel()` 和 `importPromptsFromPanel()` 迁至 `AiCustomPromptsStudioSheetView+AiArchitect.swift`（并将所需属性/方法从 `private` 放宽为 `internal`），使主文件保持在 **≤ 770 行**！
3. **零第三方依赖**、**严格 Swift 6 并发安全（`Sendable` / `@MainActor`）**、**严禁写入任何真实 API Key**、**严禁在 `PlumeModels` / `PlumeAppCore` 添加 `@_exported import`**。
4. **EN / zh-Hans 100% 键对称**：`AiPromptArchitectL10n.swift` 中英文与简体中文字典键集合必须完全一致，零裸英文/裸中文 UI 文本。

## Owned Paths（仅允许新建或修改以下文件）
- `apple/Sources/PlumeProductivityKit/AiPromptArchitectModels.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AiPromptArchitectEngine.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AiPromptArchitectL10n.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiCustomPromptsStudioSheetView.swift`（修改，保持 ≤ 770 行）
- `apple/Sources/PlumeProductivityUI/Views/AiCustomPromptsStudioSheetView+AiArchitect.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiPromptArchitectDrawerView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiPromptSandboxSheetView.swift`（新建）

## 详细实现步骤

### 1. `PlumeProductivityKit/AiPromptArchitectModels.swift`
定义 `public` 且 `Sendable`（必要时 `Codable, Equatable, Identifiable`）模型：
- `AiPromptArchitectTab`: `.architect` / `.localize`
- `AiPromptQualityDimension` & `AiPromptQualityAudit`: `score: Int` (0–100), `grade` (`excellent` / `good` / `needsWork`), `detectedPlaceholders: [String]`, `invalidPlaceholders: [String]`, `strengths: [String]`, `suggestions: [String]`
- `AiPromptArchitectProposal`: `name`, `icon`, `category: AiPromptCategory`, `mode: AiPromptActionMode`, `instructionTemplate`, `rationale`, `bilingualSummary`, `targetLanguage: TranslationTargetLanguage`, `qualityAudit: AiPromptQualityAudit`, `isDemo: Bool`, `generatedAtTs: Int64`
- `AiPromptTokenShieldResult`: `shieldedText: String`, `tokens: [String: String]`（`[[PLUME_VAR_N]]` -> 原始 `{{...}}`）
- `AiPromptPlaceholderGuardResult`: `expectedTokens: [String]`, `presentTokens: [String]`, `missingTokens: [String]`, `extraTokens: [String]`, `isExactMatch: Bool`
- `AiPromptLocalizationResult`: `targetLanguage: TranslationTargetLanguage`, `localizedName`, `localizedInstruction`, `backTranslationName`, `backTranslationInstruction`, `notes`, `placeholderGuard: AiPromptPlaceholderGuardResult`, `glossaryAppliedCount: Int`, `isDemo: Bool`, `generatedAtTs: Int64`
- `AiPromptSandboxRunResult`: `sampleTitle`, `renderedInstruction`, `outputText`, `translatedOutput: String?`, `elapsedMs: Int`, `isDemo: Bool`, `executedAtTs: Int64`
- `AiPromptRefineProposal`: `refinedInstruction`, `changeSummary`, `placeholderGuard: AiPromptPlaceholderGuardResult`, `isDemo: Bool`
- `AiPromptArchitectCacheEnvelope<T: Codable & Sendable>`: 带 `cachedAtTs` 与 12h TTL 校验。

### 2. `PlumeProductivityKit/AiPromptArchitectEngine.swift`
实现纯 Swift 无依赖引擎：
- **Token Shield**：`shieldPlaceholders(in:)` 正则提取全部 `\{\{[^{}\n]+\}\}` 替换为 `[[PLUME_VAR_0]]` 等令牌；`restorePlaceholders(in:tokens:)` 容错还原（允许 LLM 输出空格变体如 `[[ PLUME_VAR_0 ]]` 或大小写变体）；`verifyPlaceholderIntegrity(source:localized:)` 产出 `AiPromptPlaceholderGuardResult`，并提供 `autoRepairMissingPlaceholders(source:localized:)` 安全补全缺失占位符。
- **确定性 Prompt 质量体检**：`auditPrompt(name:instruction:mode:localeCode:)` 评分维度：长度与结构分段、清晰角色/目标动词、明确输出格式约束、有效 `AiPromptPlaceholder` 使用与拼写校验（标出非法 `{{foo}}`）、防幻觉/语言输出约束。
- **Responses API 提示词构造与容错解析**：
  - `buildArchitectInstruction(goal:category:mode:targetLanguage:uiLocale:glossaryEntries:)`：要求返回严格 JSON（含 `name`, `icon`, `category`, `mode`, `instruction_template`, `rationale`, `bilingual_summary`, `tips`），附带 `TranslationGlossaryStore.shared.enabledEntries` 术语提示。
  - `buildLocalizeInstruction(name:shieldedInstruction:targetLanguage:uiLocale:includeBackTranslation:glossaryEntries:)`：要求保持 `[[PLUME_VAR_N]]` 原样不变并返回 JSON。
  - `buildRefineInstruction(currentInstruction:sandboxOutput:feedback:uiLocale:)`：基于试跑结果和用户反馈输出修订后模板与改动说明 JSON。
  - `parseArchitectResponse(...)` / `parseLocalizationResponse(...)` / `parseRefineResponse(...)`：支持剥离 Markdown ```json 围栏与首尾杂文本，解析失败时安全降级为高质量确定性结果。
- **FNV-1a 64-bit 稳定缓存键**：`architectCacheKey(...)` (`prompt_arch:<hex>:<lang>`) 与 `localizeCacheKey(...)` (`prompt_loc:<hex>:<lang>`)，TTL 12 小时。
- **高质量 `--demo` 双语夹具**：覆盖中/英（及多语种目标）的 `demoArchitectProposal`、`demoLocalizationResult`、`demoSandboxRun`、`demoRefineProposal`，确保 `--demo` 模式下点击所有按钮均有真实丰富效果。

### 3. `PlumeProductivityKit/AiPromptArchitectL10n.swift`
- 提供 `public enum AiPromptArchitectL10n`（`string(_:localeCode:)` 与 `format(_:localeCode:_:)`），覆盖所有标题、按钮、Tab、质量徽章、Token Shield 保真状态、沙盒标签、错误/成功 Toast 与空态，EN 与 zh-Hans 键集合 100% 对称。

### 4. `PlumeProductivityUI/Views/AiCustomPromptsStudioSheetView.swift` & `+AiArchitect.swift`
- 在 `AiCustomPromptsStudioSheetView.swift` 中：
  - 将 `promptStore`, `selectedId`, `isCreatingNew`, `draftName`, `draftIcon`, `draftCategory`, `draftMode`, `draftInstruction`, `draftPinned`, `statusMessage`, `errorMessage`, `locale`, `isDemoActive`, `selectedTemplate`, `previewContext`, `liveRenderedPreview`, `selectTemplate(_:)`, `loadDraft(from:)` 中扩展所需的成员去掉 `private`（改为默认 `internal`）；
  - 将 `exportPromptsToPanel()` 和 `importPromptsFromPanel()` 迁移至 `AiCustomPromptsStudioSheetView+AiArchitect.swift` 腾出行数余量；
  - 新增 `@State var showAiArchitectDrawer: Bool = false`、`@State var showAiSandboxSheet: Bool = false` 及架构师/本地化状态；
  - 在 `headerBar` 增加紧凑 **AI Architect**（`sparkles`）切换按钮与 **Sandbox**（`play.rectangle`）按钮；
  - 在 `editorPane` 顶部按需展示 `AiPromptArchitectDrawerView`，并挂载 `.sheet(isPresented: $showAiSandboxSheet)` 打开 `AiPromptSandboxSheetView`；
  - 确认 `AiCustomPromptsStudioSheetView.swift` 总行数 **≤ 770 行**。
- 在 `AiCustomPromptsStudioSheetView+AiArchitect.swift` 中：
  - 编排 `runAiPromptArchitect(forceRefresh:)`：优先读 `store.client.getTranslationCache`，`isDemoActive` 走 demo 夹具；Live 模式优先 `store.client.aiDraftReply(messageId: anchorId, instruction: ..., outputLanguage: ...)`（`anchorId = store.selectedDetail?.summary.id ?? store.messages.first?.id`），当邮箱为空（`anchorId == nil`）时回退 `store.client.aiTranslateText(subject: ..., body: ..., targetLanguage: ...)` 并解析/合并启发式结构，写回 `setTranslationCache`（跳过 demo 写入）；
  - 编排 `runAiPromptLocalize(forceRefresh:)`：先 `shieldPlaceholders` -> 调 AI（带 `TranslationGlossaryStore.shared.enabledEntries`）-> `restorePlaceholders` -> `verifyPlaceholderIntegrity` -> 可选回译核验；
  - 提供真实回写操作：`applyArchitectProposalToDraft(_:)`、`saveArchitectProposalAsNew(_:)`（调用 `promptStore.addCustomTemplate(...)`）、`applyLocalizedPromptToDraft(_:)`、`saveLocalizedPromptAsCopy(_:)`。

### 5. `AiPromptArchitectDrawerView.swift` & `AiPromptSandboxSheetView.swift`
- `AiPromptArchitectDrawerView`：Plume Atelier 卡片设计（适配深/浅色 `plumePalette` 与 `reduceMotion`），内置 **Architect / Localize** 分段切换、目标语言选择器（`TranslationTargetLanguage.allCases`）、快捷意图 Chips（如“合同风险核查”“双语高管摘要”“温和跨语种拒信”）、质量分徽章、占位符保真状态条、回译折叠预览、一键采纳/另存为按钮，以及非 Demo 且 AI 关闭时的 Settings CTA（`store.selectedSettingsTab = .ai; openSettings()`）。
- `AiPromptSandboxSheetView`（820×580）：顶部样本邮件选择器（支持从 `store.messages` 挑选或选 `--demo` 商务样本）+ 运行按钮与耗时徽章；左右/上下对照展示渲染后指令与真实 AI 输出；内置 **Translate Output（双语对照）** 开关与目标语选择；底部 **Refine with AI** 输入框 + 快捷优化 Chips（“更简洁”“表格输出”“保留原文专有名词”），展示修订 diff 预览并支持一键回写编辑器。

## 静态核对清单（不执行编译与测试命令）
- [ ] `wc -l` 核对 7 个 owned 文件均 **≤ 800 行**（`AiCustomPromptsStudioSheetView.swift` ≤ 770 行）。
- [ ] 静态核对 `AiPromptArchitectL10n.swift` 中 EN 与 zh-Hans 键数量与键名 100% 一致。
- [ ] 静态核对所有 `store` / `PlumeAPIClient` / `AiCustomPromptStore` / `TranslationGlossaryStore` 调用签名与源码完全匹配，无 `private` 跨文件访问错误。
- [ ] 静态核对无真实 API Key、无假按钮、无第三方依赖。
