# Ticket 01: Compose Cross-Inbox Bilingual RAG Grounding & Prior-Commitment Copilot Studio

## 0. 执行模式红线（必须遵守）
- **极速零编译模式**：本轮为非验收轮，**严禁编写单元测试，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build`、`scripts/check-file-lines.sh` 等编译/测试/检查命令**。
- 专注一次写出高质量、类型完备、可直接编译的生产代码；严控每个新建与修改文件均 `<= 800` 行；确保 `en` / `zh-Hans` 双语键 100% 对称且 `--demo` 模式下开箱可演示。

## 1. 交付范围（Owned Paths）
仅允许新建或修改以下文件（严禁越界修改任何其他文件）：
- `apple/Sources/PlumeComposeKit/ComposeRagGroundingModels.swift`（新建）
- `apple/Sources/PlumeComposeKit/ComposeRagGroundingL10n.swift`（新建）
- `apple/Sources/PlumeComposeKit/ComposeRagGroundingEngine.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeRagGroundingEvidenceCardsView.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeRagGroundingStreamPanelView.swift`（新建）
- `apple/Sources/PlumeComposeUI/Views/ComposeRagGroundingStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+RagGrounding.swift`（新建）
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift`（增量接入 ≤ 22 行，保持总行数 `<= 700`）

## 2. 详细实现步骤

### Step 1: `PlumeComposeKit` 模型、L10n 与跨邮箱检索/提示词引擎
1. `ComposeRagGroundingModels.swift`：
   - 定义 `public enum ComposeRagStudioTab: String, CaseIterable, Identifiable, Sendable`（`.evidence`, `.consistencyAudit`, `.groundedDraft`）。
   - 定义 `public enum ComposeRagDraftIntent: String, CaseIterable, Identifiable, Sendable`（`.confirmWithCitation`, `.clarifyChange`, `.alignMilestones`, `.answerWithHistory`）。
   - 定义 `public enum ComposeRagDraftTone: String, CaseIterable, Identifiable, Sendable`（`.professional`, `.warm`, `.executive`, `.concise`）。
   - 定义 `public struct ComposeRagDraftSnapshot: Equatable, Sendable`（`to`, `cc`, `subject`, `body`, `suggestedTargetLanguage: TranslationTargetLanguage?`）。
   - 定义 `public struct ComposeRagQueryChip: Identifiable, Hashable, Sendable`（`id`, `label`, `query`, `systemImage`）。
   - 定义 `public struct ComposeRagEvidenceItem: Identifiable, Hashable, Sendable`（`id`, `messageId`, `senderName`, `senderAddress`, `subject`, `dateTs`, `excerpt`, `detectedLanguage`, `relevanceReason`, `isPinned`, `translatedExcerpt: String?`, `isTranslating: Bool`）。
   - 定义 `public struct ComposeRagExtractedDraft: Equatable, Sendable`（`targetParagraph`, `backTranslation`, `citedMessageIds: [String]`）。
2. `ComposeRagGroundingL10n.swift`：
   - 提供 `public enum ComposeRagGroundingL10n`（`en` 与 `zh-Hans` 双语词典键 100% 对称，覆盖菜单项、3 个 Tab 标题、智能检索芯片、证据卡片操作、流式思考轨迹折叠、TTFT/吞吐提示、插入/替换/撤销提示及 `--demo` 示例说明）。
3. `ComposeRagGroundingEngine.swift`：
   - 实现 `deriveQueryChips(from draft: ComposeRagDraftSnapshot, localeCode: String) -> [ComposeRagQueryChip]`：从 `to`/`cc` 提取首个外部收件人/域名，从 `subject`/`body` 去除 `Re:/Fwd:` 后提取核心主题与报价/日期议题，生成 3–4 个一键检索芯片。
   - 实现 `mergeAndRankEvidence(askCitations: [AskInboxCitation], searchHits: [MessageSummary], draft: ComposeRagDraftSnapshot, existingPinnedIds: Set<String>) -> [ComposeRagEvidenceItem]`：合并 `aiAskInboxConversational` 引用与 `searchMessages` 命中，去重并优先置顶匹配收件人域名/包含金额日期的证据。
   - 实现 `formatReferenceQuote(for item: ComposeRagEvidenceItem, includeTranslation: Bool, localeCode: String) -> String`：生成干净可插入草稿的引用文本。
   - 实现 `buildConsistencyAuditPrompts(draft: ComposeRagDraftSnapshot, pinnedEvidence: [ComposeRagEvidenceItem], uiLocaleCode: String) -> (system: String, prompt: String)`：要求 AI 逐条对照历史邮件核查金额/日期/交付范围冲突与漏提承诺，输出清晰分节 Markdown（含可复制修正建议句）。
   - 实现 `buildGroundedDraftPrompts(draft: ComposeRagDraftSnapshot, pinnedEvidence: [ComposeRagEvidenceItem], targetLanguage: TranslationTargetLanguage, tone: ComposeRagDraftTone, intent: ComposeRagDraftIntent, customNote: String, includeBackTranslation: Bool, uiLocaleCode: String) -> (system: String, prompt: String)`，并配套 `parseGroundedDraftOutput(_ raw: String) -> ComposeRagExtractedDraft`（提取 `TARGET_DRAFT:` 与 `BACK_TRANSLATION:` 区块）。
   - 实现 `demoEvidenceItems(for draft: ComposeRagDraftSnapshot, localeCode: String) -> [ComposeRagEvidenceItem]`：在 `--demo` 模式提供 4 条逼真跨语种（英/日/中）历史报价、交付日期与 SLA 约定卡片，支持完整演示闭环。

### Step 2: `PlumeComposeUI` 证据卡片、流式面板与工作室 Sheet
1. `ComposeRagGroundingEvidenceCardsView.swift`：
   - 渲染智能查询芯片条 + 搜索输入框 + 证据卡片列表：每张卡片展示发件人、日期、语种徽章、Pin 切换按钮、原文摘录、可选双语译文区块、**「译文核验」**按钮（单条异步翻译）及 **「插入引用」**按钮。
2. `ComposeRagGroundingStreamPanelView.swift`：
   - 通用流式结果渲染面板，直接绑定 `AiCompleteStreamHub.shared` 的只读流状态与当前 Tab 本地快照，支持：
     - Responses API 实时思考轨迹（`reasoningText`）折叠/展开卡片（流式思考中脉动指示）；
     - 实时正文流渲染 + TTFT / 字符速率 / SQLite 术语注入数量徽章；
     - 停止流式生成按钮（`AiCompleteStreamHub.shared.cancel(using:)`）与错误重试状态。
3. `ComposeRagGroundingStudioSheetView.swift`：
   - Atelier 风格 Sheet（约 760×620），顶部含草稿上下文摘要条（收件人、主题、已固定证据数）与 3 段 Tab 切换；
   - 进入 Sheet 自动执行一次初始跨邮箱证据召回（`--demo` 时结合本地 `store.messages` 与 `demoEvidenceItems`；真实连接时并行调用 `store.client.aiAskInboxConversational(...)` 与 `store.client.searchMessages(...)`）；
   - 单条证据翻译调用 `store.client.aiTranslateText(text:..., targetLanguage:..., tone:...)`（`--demo` 时回退高质量双语演示译文）；
   - Tab 2（一致性审计）与 Tab 3（流式双语段落生成）均通过 `AiCompleteStreamHub.shared.start(client:store.client, prompt:..., system:..., scenario:..., outputLanguage:..., injectStoredGlossary:true)` 驱动，并在流结束后将结果快照保存到本地 `@State`，防止切换 Tab 丢失内容；
   - 提供 **「插入到正文」 / 「替换正文」 / 「撤销上次插入」 / 「复制」** 回调，并保留草稿签名块位置（利用 `ComposeSignatureHelper.splitBodyAndSignature` / `rejoin`）。

### Step 3: `PlumeApp` 写信窗口零冲突接入
1. `ComposeWindowView+RagGrounding.swift`：
   - 使用轻量的 `@MainActor @Observable final class ComposeRagGroundingPresentationBridge`（按 `sessionId` 持有 `isPresented` 与 `lastUndoBody`），使 `ComposeWindowView+Polish.swift` 无需在 `ComposeWindowView.swift` 中新增 `@State` 即可弹窗并支持撤销；
   - 提供 `composeRagGroundingMenuButton()`、`composeRagGroundingSheetPresenter()` 及签名安全正文插入/替换/撤销辅助函数（自动同步 `draftSaved = false` 并触发 `scheduleDraftAutosave()`）。
2. `ComposeWindowView+Polish.swift`（≤ 22 行改动）：
   - 在 `polishMenu` 的扩展工作室区新增 `composeRagGroundingMenuButton()`（带 `text.magnifyingglass` / `sparkles` 图标与 EN/ZH 标题），并在 `polishMenu` 上挂载 `.sheet(isPresented: ...)` 调用 `composeRagGroundingSheetView()`（避免修改 `ComposeWindowView.swift` 和 `ComposeWindowView+Toolbar.swift`）。

## 3. 完成标准（自检清单，严禁运行编译/测试脚本）
- [ ] 所有新建与修改文件均严格 `<= 800` 行，未触碰 `ComposeWindowView+Toolbar.swift` 或 `ComposeWindowView.swift`；
- [ ] `ComposeRagGroundingL10n` 的 `en` 与 `zh-Hans` 键 100% 对称，无硬编码漏译；
- [ ] 插入/替换草稿正文时通过 `ComposeSignatureHelper` 保留用户签名，且支持一键撤销；
- [ ] 流式审计与流式生成严格复用 `AiCompleteStreamHub.shared`，支持实时思考轨迹折叠与中途取消；
- [ ] `--demo` 模式下打开写信窗口 → Polish 菜单 → Cross-Inbox RAG Grounding 即可完整演示跨语种检索、行内译文、流式核验与一键插入草稿。
