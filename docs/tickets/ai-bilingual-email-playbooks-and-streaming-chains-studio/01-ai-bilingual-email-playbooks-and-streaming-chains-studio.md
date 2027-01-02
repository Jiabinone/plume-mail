# Ticket 01: AI Multi-Step Bilingual Email Playbooks & Live Streaming Prompt Chain Studio

## 0. 执行模式红线（必须遵守）
- **极速零编译模式**：本轮为非验收轮，**严禁编写单元测试，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build`、`scripts/check-file-lines.sh` 等编译/测试/检查命令**。
- 专注一次写出高质量、类型完备、可直接编译的生产代码；严控每个新建与修改文件均 `<= 800` 行；确保 `en` / `zh-Hans` 双语键 100% 对称且 `--demo` 模式下开箱可演示。

## 1. 交付范围（Owned Paths）
仅允许新建或修改以下文件（严禁越界修改任何其他文件）：
- `apple/Sources/PlumeProductivityKit/AiEmailPlaybookModels.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AiEmailPlaybookL10n.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AiEmailPlaybookEngine.swift`（新建）
- `apple/Sources/PlumeProductivityKit/AiEmailPlaybookStore.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybooksButtonView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybookStepCardView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiEmailPlaybooksStudioSheetView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/AiCustomPromptsSettingsCardView.swift`（增量接入 ≤ 30 行，保持总行数 `<= 450`）
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`（增量接入 ≤ 15 行，保持总行数 `<= 485`）

## 2. 详细实现步骤

### Step 1: `PlumeProductivityKit` 模型、L10n、链式引擎与持久化 Store
1. `AiEmailPlaybookModels.swift`：
   - 定义 `public enum AiPlaybookLanguageMode: String, Codable, CaseIterable, Identifiable, Sendable`（`.followUi`, `.matchSender`, `.bilingual`, `.english`, `.chinese`, `.japanese`）。
   - 定义 `public struct AiEmailPlaybookStep: Identifiable, Codable, Hashable, Sendable`（`id`, `title`, `localizedTitleKey: String?`, `icon`, `scenario: AiStreamingScenarioOption`, `languageMode: AiPlaybookLanguageMode`, `injectStoredGlossary: Bool`, `promptTemplate: String`, `localizedPromptKey: String?`, `isReplyDraftStep: Bool`）。
   - 定义 `public struct AiEmailPlaybook: Identifiable, Codable, Hashable, Sendable`（`id`, `name`, `localizedNameKey: String?`, `summary`, `localizedSummaryKey: String?`, `icon`, `isBuiltIn`, `isPinned`, `steps: [AiEmailPlaybookStep]`, `updatedAtTs: Int64`）。
   - 定义 `public struct AiPlaybookEmailContext: Equatable, Sendable`（`messageId`, `subject`, `senderName`, `senderAddress`, `body`, `threadDigest`, `detectedSenderLanguageCode`）。
   - 定义 `public enum AiPlaybookStepRunStatus: Equatable, Sendable`（`.idle`, `.queued`, `.running`, `.completed`, `.failed(String)`, `.canceled`）及 `public struct AiPlaybookStepRunState: Identifiable, Equatable, Sendable`（`stepId`, `status`, `outputText`, `reasoningText`, `ttftMs`, `elapsedMs`, `charsPerSecond`, `glossaryInjectedCount`, `isEditedByUser`）。
2. `AiEmailPlaybookL10n.swift`：
   - 提供 `public enum AiEmailPlaybookL10n`（`en` 与 `zh-Hans` 双语键 100% 对称，涵盖 4 套内置剧本的标题/摘要/全部步骤标题与提示词模板、变量说明、运行控制、思考轨迹、编辑模式、导入导出及交接动作文案）。
3. `AiEmailPlaybookEngine.swift`：
   - 实现 `builtInPlaybooks() -> [AiEmailPlaybook]`（4 套 3 步跨语种专业剧本：外语精解+风险+速回、报价/合同拆解+风险+反提案、事故根因+内部简报+对外通报、长文摘要+待办拆解+委派草稿）。
   - 实现 `makeContext(from detail: MessageDetail?, threadMessages: [MessageSummary], localeCode: String) -> AiPlaybookEmailContext`：当 `detail == nil`（从 Settings 打开试跑）时提供高质量跨语种供应商报价演示邮件上下文；当有真实邮件时清洗正文（上限 5,000 字符）并识别发件人主语种。
   - 实现 `interpolateStepPrompt(step: AiEmailPlaybookStep, stepIndex: Int, context: AiPlaybookEmailContext, priorOutputs: [String], localeCode: String) -> (system: String, prompt: String, resolvedOutputLanguage: String?)`：准确替换 `{{subject}}`、`{{sender}}`、`{{body}}`、`{{thread_context}}`、`{{prev_output}}`、`{{step_1_output}}`..`{{step_4_output}}`、`{{ui_language}}`、`{{sender_language}}`，并根据 `languageMode` 组装清晰系统指令。
   - 实现 `compileFullMarkdownDossier(playbook: AiEmailPlaybook, context: AiPlaybookEmailContext, stepStates: [AiPlaybookStepRunState], localeCode: String) -> String` 与 `extractFinalReplyBody(playbook: AiEmailPlaybook, stepStates: [AiPlaybookStepRunState]) -> String?`。
4. `AiEmailPlaybookStore.swift`：
   - `@MainActor @Observable public final class AiEmailPlaybookStore`（单例 `shared`），自动合并内置剧本与持久化自定义剧本（`UserDefaults` 键 `plume.aiEmailPlaybooks.v1`，上限 30 个剧本、每剧本 1–4 步），提供 `savePlaybook`、`duplicatePlaybook`、`deleteCustomPlaybook`、`togglePin`、`resetBuiltIns`。

### Step 2: `PlumeProductivityUI` 剧本按钮、步骤流式卡片与编排工作室 Sheet
1. `AiEmailPlaybookStepCardView.swift`：
   - 展示单步序号圆章、标题、场景路由徽章、语种策略徽章、术语锁定徽章、运行状态（待执行 / 流式生成中 / 已完成 / 已手动修订 / 失败）；
   - 运行中直接展示实时 Responses API 流式文本与可折叠 **思考过程（Reasoning Trace）** + TTFT/吞吐速率；
   - 完成后支持切换「预览 / 编辑输出」模式（人工编辑 `outputText` 后标记 `isEditedByUser`），以及 **「仅重跑此步」**、**「从此步续跑后续」**、**「复制此步」** 快捷按钮。
2. `AiEmailPlaybooksStudioSheetView.swift`：
   - 左侧栏：置顶/全部剧本列表（内置 + 自定义）、一键「新建剧本」/「复制改造」；
   - 主工作区（支持「执行视图」与「编排编辑视图」切换）：
     - 顶部展示当前邮件上下文条（主题、发件人、识别语种）+ **「一键连跑全部步骤」** / **「停止」** / **「清空结果」**；
     - 竖向串联步骤列表（`AiEmailPlaybookStepCardView`），由本地 `chainTask` 顺序驱动每一步：调用 `AiCompleteStreamHub.shared.start(...)`，通过轻量轮询（每 60ms 同步 `hub.streamedText` / `hub.reasoningText` / 遥测指标到当前 `stepState`，直到 `!hub.isStreaming`），若出错或用户取消则优雅中止后续步骤；
     - 底部交接栏：**「复制完整双语卷宗」** + **「发送最终结果到回复草稿」**（调用 `store.openCompose(...)` 自动填入收件人、`Re: <subject>` 与最终步骤正文）；
     - 编排编辑模式支持修改剧本名/图标、增删/上下移动步骤（最多 4 步）、编辑每步场景路由/语言模式/术语注入开关与提示词模板（附一键插入 `{{prev_output}}` 等变量芯片）。
   - `onDisappear` 时取消 `chainTask` 并在 `hub.isStreaming` 时调用 `AiCompleteStreamHub.shared.cancel(using: store.client)`。
3. `AiEmailPlaybooksButtonView.swift`：
   - 自包含 `package struct AiEmailPlaybooksButtonView: View`（接收 `store: AppStore` 与 `detail: MessageDetail`），内部维护 `@State private var showStudio = false`，渲染与工具栏一致的 `PlumeIconButton`（`flowchart` / `wand.and.stars` 图标，带双语 tooltip）并 `.sheet(isPresented: $showStudio)` 呈现 `AiEmailPlaybooksStudioSheetView`。

### Step 3: 阅读器工具栏与 AI 设置卡片双入口接入
1. `MessageDetailView+Toolbar.swift`（≤ 15 行改动）：
   - 在 `detailActionOrganization`（`SmartFolderFilingAiButtonView` 旁）或 `detailActionReadingTools` 旁挂载 `AiEmailPlaybooksButtonView(store: store, detail: detail)`（需确认顶部已 `import PlumeProductivityUI`，已存在）。
2. `AiCustomPromptsSettingsCardView.swift`（≤ 30 行改动）：
   - 在底部操作行增加一个紧凑按钮 **「多步剧本工坊（Playbooks）」**（带置顶剧本计数提示）并弹出 `AiEmailPlaybooksStudioSheetView(store: store, detail: nil)`，使用户在 `--open-settings ai` 中也能一键管理与试跑剧本。

## 3. 完成标准（自检清单，严禁运行编译/测试脚本）
- [ ] 所有新建与编辑文件均严格 `<= 800` 行，未触碰 `MessageDetailView.swift`、`SettingsView+AI.swift` 及任何在途文件路径；
- [ ] `AiEmailPlaybookL10n` 的 `en` 与 `zh-Hans` 键 100% 对称，无硬编码漏译；
- [ ] 链式步骤准确透传 `{{prev_output}}` 与人工修订后的中间结果，停止/关闭 Sheet 时可靠取消流式任务；
- [ ] 支持一键将回复步骤直达 Compose 窗口，且 `--demo` 模式下从阅读器工具栏或 `--open-settings ai` 均可顺滑完成多步流式连跑演示。
