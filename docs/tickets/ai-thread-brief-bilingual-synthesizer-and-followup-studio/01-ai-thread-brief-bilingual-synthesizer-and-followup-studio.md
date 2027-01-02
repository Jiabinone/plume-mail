# Ticket: ai-thread-brief-bilingual-synthesizer-and-followup-studio-01

## 目标
为阅读器会话简报（`ThreadBriefSheetView`）交付 **AI Thread Decisions & Q&A Bilingual Synthesizer, Open-Loop Radar & Alignment Reply Studio**，补齐本地正则提取无法识别隐性语义决策、无法跨语种配对问答、无法直接生成双语对齐纪要或未决催办回复的核心空白。

## 严格开发约束（极速零编译模式）
1. **严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
2. **文件行数硬红线**：所有新建与修改的 `.swift` 文件**必须 ≤ 800 行**（建议 ≤ 720 行），仅可用 `wc -l` 静态确认。
3. **零第三方依赖**、**严格 Swift 6 并发安全（`Sendable` / `@MainActor`）**、**严禁写入任何真实 API Key**。
4. **EN / zh-Hans 100% 键对称**：`ThreadBriefAiL10n.swift` 中 EN 与 zh-Hans 键集合 100% 一致。
5. **严禁修改 `InboxInsights*` 等在途文件**，仅修改本票声明的 `owned_paths`。

## Owned Paths
- `apple/Sources/PlumeReaderKit/ThreadBriefAiModels.swift`（新建）
- `apple/Sources/PlumeReaderKit/ThreadBriefAiEngine.swift`（新建）
- `apple/Sources/PlumeReaderKit/ThreadBriefAiL10n.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/ThreadTimelineView.swift`（修改，仅在调用 `ThreadBriefSheetView` 处传入 `store: store`）
- `apple/Sources/PlumeReaderUI/Views/ThreadBriefSheetView.swift`（修改）
- `apple/Sources/PlumeReaderUI/Views/ThreadBriefSheetView+AiSynthesizer.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/ThreadBriefAiDrawerView.swift`（新建）
- `apple/Sources/PlumeReaderUI/Views/ThreadBriefAiAlignmentSheetView.swift`（新建）

## 详细实现步骤

### 1. `PlumeReaderKit/ThreadBriefAiModels.swift`
定义 `public` 且 `Sendable` / `Codable` 模型：
- `ThreadAiConsensusStatus`: `.confirmed`, `.tentative`, `.contested`
- `ThreadAiDecisionItem`: `id`, `summary`, `bilingualGloss: String?`, `owner: String?`, `status: ThreadAiConsensusStatus`, `sourceMessageId: String?`, `sourceSenderName: String?`
- `ThreadAiOpenLoopStatus`: `.blockingOpen`, `.resolvedCrossLingually`, `.needsClarification`
- `ThreadAiOpenLoopItem`: `id`, `question`, `bilingualGloss: String?`, `askedBy: String`, `ownerToAnswer: String?`, `status: ThreadAiOpenLoopStatus`, `resolutionSummary: String?`, `sourceMessageId: String?`
- `ThreadAiCommitmentItem`: `id`, `description`, `bilingualGloss: String?`, `dueDateText: String?`, `amountText: String?`, `owner: String?`, `sourceMessageId: String?`
- `ThreadAiSynthesisReport`: `headline`, `executiveTldr`, `bilingualTldr: String?`, `detectedLanguages: [String]`, `targetLanguage: TranslationTargetLanguage`, `decisions: [ThreadAiDecisionItem]`, `openLoops: [ThreadAiOpenLoopItem]`, `commitments: [ThreadAiCommitmentItem]`, `glossaryAppliedCount: Int`, `isHeuristicFallback: Bool`, `isDemo: Bool`, `generatedAtTs: Int64`
- `ThreadAiAlignmentIntent`: `.alignmentRecap`, `.chaseOpenLoops`, `.dualLanguageUpdate`
- `ThreadAiAlignmentTone`: `.executiveConcise`, `.collaborativeWarm`, `.formalBoard`
- `ThreadAiFactGuardResult`: `checkedFacts: [String]`, `preservedFacts: [String]`, `missingFacts: [String]`, `isClean: Bool`
- `ThreadAiAlignmentDraft`: `intent`, `tone`, `targetLanguage`, `replyAll: Bool`, `subject`, `body`, `backTranslationSubject: String?`, `backTranslationBody: String?`, `factGuard: ThreadAiFactGuardResult`, `isDemo: Bool`, `generatedAtTs: Int64`
- `ThreadAiSynthesisCacheEnvelope`: 6h TTL（21600s）。

### 2. `PlumeReaderKit/ThreadBriefAiEngine.swift`
实现纯 Swift 无依赖引擎：
- **FNV-1a 64-bit 稳定缓存键**：`cacheKey(brief:messages:targetLanguage:glossaryFingerprint:)` -> `thread_brief_ai:<hex>:<lang>`。
- **紧凑会话上下文构造**：`buildThreadContextDigest(brief:messages:selectedDetail:maxChars:)` 按时间序汇编所有会话消息（发件人、时间、主题、摘要，以及 `selectedDetail` 正文摘录），控制在安全长度预算内（如 8,500 chars）且保留每条消息的 `[MSG_ID:...]` 锚点以便精确溯源跳转。
- **Responses API 提示词与容错 JSON 解析**：
  - `buildSynthesisPrompt(digest:targetLanguage:uiLocale:glossaryEntries:)`: 要求输出严格 JSON（`headline`, `executive_tldr`, `bilingual_tldr`, `detected_languages`, `decisions`, `open_loops`, `commitments`），明确要求识别跨语种问答配对与 `source_message_id`。
  - `buildAlignmentDraftPrompt(report:selectedDecisionIds:selectedOpenLoopIds:intent:tone:targetLanguage:uiLocale:glossaryEntries:)`: 要求输出目标语对齐/催办邮件（`subject`, `body`）以及面向 `uiLocale` 的回译字段；当意图为 `.dualLanguageUpdate` 时要求在正文清晰分隔双语版本。
  - `parseSynthesisResponse(...)` / `parseAlignmentDraftResponse(...)`：容错剔除 ```json 围栏；解析失败时调用 `heuristicSynthesis(from:targetLanguage:localeCode:)` 从 `ThreadExecutiveBrief` 优雅降级。
- **Fact Guard & Markdown 导出**：
  - `verifyFactPreservation(decisions:openLoops:commitments:draftBody:)` 核对金额、日期、百分比与关键编号；
  - `exportBilingualMarkdown(report:subject:localeCode:)` 一键导出结构化双语决策与未决问题纪要。
- **`--demo` 双语离线夹具**：`demoSynthesisReport(brief:messages:targetLanguage:localeCode:)` 与 `demoAlignmentDraft(...)`，包含真实的跨语种问答配对（如英文提问 + 中文确认回答）、已拍板/待定/有分歧决策、关键金额与截止日，以及带回译与 Fact Guard 校验的对齐回复草稿。

### 3. `PlumeReaderKit/ThreadBriefAiL10n.swift`
- 提供 `public enum ThreadBriefAiL10n`（`string(_:localeCode:)` 与 `format(_:localeCode:_:)`），100% EN / zh-Hans 键对称。

### 4. `ThreadTimelineView.swift`、`ThreadBriefSheetView.swift` & `+AiSynthesizer.swift`
- 在 `ThreadTimelineView.swift` 第 149 行附近向 `ThreadBriefSheetView(...)` 传入 `store: store`（保持 `store: AppStore? = nil` 默认参数或直接传 `store: store` 均可，推荐 `let store: AppStore` 并由 `ThreadTimelineView` 传入）。
- 在 `ThreadBriefSheetView.swift` 中：
  - 将扩展所需属性（`brief`, `store`, `localeCode`, `onJumpToMessage`, `palette`, `reduceMotion` 等）设为 `internal`；
  - 新增 AI 状态（`aiReport: ThreadAiSynthesisReport?`, `isLoadingAiSynthesis: Bool`, `aiSynthesisError: String?`, `aiTargetLanguage: TranslationTargetLanguage`, `isAiDrawerExpanded: Bool`, `showAlignmentSheet: Bool`, `didCopyAiMarkdown: Bool`）；
  - 在 `headerBar` 增加紧凑 **AI Deep Brief**（`sparkles`）按钮与 **Alignment Reply**（`paperplane`）按钮；
  - 在 `kpiStrip` 与 `segmentedTabBar` 之间按需展示 `ThreadBriefAiDrawerView`，并挂载 `.sheet(isPresented: $showAlignmentSheet)` 打开 `ThreadBriefAiAlignmentSheetView`；
  - 确认 `ThreadBriefSheetView.swift` 保持 **≤ 720 行**。
- 在 `ThreadBriefSheetView+AiSynthesizer.swift` 中：
  - 实现 `runAiThreadSynthesis(forceRefresh:)`：配置 `TranslationGlossaryStore.shared.configureForDemoIfNeeded(...)` -> 读 `store.client.getTranslationCache` -> `isDemoActive` 走 `demoSynthesisReport` -> Live 模式调用 `store.client.aiDraftReply(messageId: anchorId, instruction: ..., outputLanguage: ...)`（`anchorId` 取最新会话消息 ID 或 `store.selectedDetail?.summary.id`）-> 解析并写回 `setTranslationCache`（跳过 demo 写入）。
  - 实现 `generateAlignmentDraft(...)` 与 `openAlignmentDraftInCompose(_:)`（调用 `store.prepareReply(detail:replyAll:)` 或 `store.prepareNewCompose()` 填充主题/正文并 `openWindow(id: "compose")`）。

### 5. `ThreadBriefAiDrawerView.swift` & `ThreadBriefAiAlignmentSheetView.swift`
- `ThreadBriefAiDrawerView`：Plume Atelier 折叠卡片，展示 Executive Bilingual TL;DR、语种徽章（如 `EN ↔ ZH`）、语义决策列表（含共识状态胶囊 + 双语对照 + 点击跳转原消息）、跨语种未决问题雷达（明确标出阻塞未决 vs 跨语种已答复）、承诺与金额摘要、Copy Bilingual Markdown 按钮、目标语切换菜单与 AI 未启用时的 Settings CTA（`store.selectedSettingsTab = .ai; openSettings()`）。
- `ThreadBriefAiAlignmentSheetView`（820×580）：
  - 左侧：勾选需要纳入回复的决策项与未决问题项 + 意图（Alignment Recap / Chase Open Loops / Dual-Language Update）、语气（Concise / Warm / Board）、Reply All 开关、目标语 7 语种选择器与 Generate 按钮；
  - 右侧：可编辑主题与正文预览、可折叠 **Back-Translation Verification（回译核验）**、**Fact Guard（事实保真核验）**状态胶囊、Copy Draft 与 **Open in Compose** 主按钮。

## 静态核对清单（不执行编译与测试命令）
- [ ] `wc -l` 核对 8 个 owned 文件均 **≤ 800 行**。
- [ ] 静态核对 `ThreadBriefAiL10n.swift` 中 EN 与 zh-Hans 键 100% 一致。
- [ ] 静态核对 `ThreadTimelineView.swift` 与 `ThreadBriefSheetView.swift` 构造器签名匹配，以及 `store.threadMessages` / `store.selectedDetail` / `store.prepareReply(detail:replyAll:)` / `store.selectedSettingsTab` / `PlumeAPIClient` 签名 100% 匹配。
- [ ] 静态核对零真实 API Key、零假按钮、零第三方依赖。
