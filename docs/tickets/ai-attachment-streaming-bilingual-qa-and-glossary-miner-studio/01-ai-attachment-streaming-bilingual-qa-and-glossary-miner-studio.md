# Ticket: ai-attachment-streaming-bilingual-qa-and-glossary-miner-studio-01

## 目标
基于 `docs/specs/ai-attachment-streaming-bilingual-qa-and-glossary-miner-studio.md`，将 `AttachmentAiStudioSheetView` 的文档问答全面升级为 **Responses API 实时流式双语深读问答 + 可折叠思考过程 + 数值事实守卫 + 附件术语挖掘锁入 SQLite 术语词库**。

## 仅允许新建或修改的文件（Owned Paths）
- `apple/Sources/PlumeAttachmentsKit/AttachmentStreamingQaModels.swift`（新建）
- `apple/Sources/PlumeAttachmentsKit/AttachmentStreamingQaEngine.swift`（新建）
- `apple/Sources/PlumeAttachmentsKit/AttachmentStreamingQaL10n.swift`（新建）
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView.swift`（修改：抽离 Ask Tab 到扩展文件以瘦身至 ≤ 650 行，并补齐流式问答所需 `@State`）
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView+StreamingQa.swift`（新建）
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentStreamingQaCardsView.swift`（新建）

## 实现要点
1. **Models & L10n（`PlumeAttachmentsKit`）**：
   - 定义 `AttachmentQaAnswerMode`（`.bilingualCited` / `.targetOnly`）、`AttachmentMinedGlossaryCandidate`（含 `id`, `sourceTerm`, `targetTerm`, `preserveOriginal`, `domain`, `note`, `isLockedToGlossary`）、`AttachmentFactCheckStatus`（`.verified(matchedCount: Int)` / `.unverifiedTokens([String])` / `.noNumericClaims`）、`AttachmentStreamingQaTurn`（含 `question`, `answer`, `reasoningTrace`, `verbatimQuote`, `translatedQuote`, `sectionHint`, `factCheck`, `minedTerms`, `ttftMs`, `glossaryInjectedCount`, `isDemo`）。
   - `AttachmentStreamingQaL10n` 提供 100% EN / ZH 对称键（`att_stream_qa.*`）。
2. **Engine（`AttachmentStreamingQaEngine.swift`）**：
   - `buildStreamingQaPrompt(...)`：生成面向 `ai.complete_text_stream` 的高质量提示词，要求先流式输出自然语言双语/目标语核心结论（便于边流边读），再以清晰分段标记输出 `VERBATIM_QUOTE:`、`TRANSLATED_QUOTE:`、`SECTION_HINT:` 与 `GLOSSARY_TERMS_JSON:`，确保流式阶段即可可读、结束后精准结构化解析。
   - `parseStreamingQaOutput(...)`：稳健解析上述分段与 JSON 术语数组，对非严格格式回退为正文结论不报错。
   - `buildTermMiningPrompt(...)` & `parseMinedTerms(...)`：支持独立「一键挖掘本附件术语」流式/结构化提取。
   - `verifyNumericFacts(answer:sourceText:)`：提取回答中的金额/百分比/日期/编号并与附件原文比对，输出 `AttachmentFactCheckStatus`。
   - `quickPrompts(for:localeCode:)`：依据附件扩展名/内容（PDF 合同、发票、表格、技术文档等）生成 4 个高价值快捷提问芯片。
   - `demoStreamingPayload(...)` & `demoMinedTerms(...)`：针对 `--demo` 提供真实多语种附件（含金额、截止日、专有名词）的确定性思考过程、双语引文与术语候选。
3. **UI & 流式闭环（`PlumeAttachmentsUI`）**：
   - 在 `AttachmentAiStudioSheetView.swift` 中将 `askTabView`、`qaTurnCard`、`submitQuestion` 移出至 `AttachmentAiStudioSheetView+StreamingQa.swift`，确保 `AttachmentAiStudioSheetView.swift` 行数明显下降（≤ 650 行），并在 `.onDisappear` 时同时取消活跃问答流。
   - 在 `AttachmentAiStudioSheetView+StreamingQa.swift` 中通过 `AiCompleteStreamHub.shared.start(client: store.client, prompt: ..., system: ..., scenario: .analysis, outputLanguage: lang, injectStoredGlossary: true)` 发起真实 Responses API 流式问答；实时观察 `AiCompleteStreamHub.shared.streamedText`、`reasoningText`、`isReasoningActive`、`ttftMs`、`charsPerSecond`、`glossaryInjectedCount` 并提供一键「停止生成」按钮。
   - 渲染可折叠思考过程面板（流式思考中自动展开呼吸态指示，回答开始后自动平滑折叠，用户可随时展开查看）。
   - 每条挖掘出的术语候选支持点击「锁入词库」，真实调用 `store.client.upsertTranslationGlossary(entries: [DaemonTranslationGlossaryUpsertItem(...)])` 持久化到 SQLite（`--demo` 下同样走安全本地反馈），并在卡片上切换为「已锁入」绿色状态。
   - 支持每轮问答一键「复制双语 Markdown」与「带引文填入草稿」（更新 `store.composeState.body` / `subject` 并触发 `store.showActionToast(...)` 清晰反馈，或打开写信草稿状态）。

## 极速零编译模式红线（必须严格遵守）
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（统一在每 3 轮的验收轮集中编译与验证）。
- 请通过仔细人工代码审查保证：所有 `import`、`package`/`public` 可见性、Swift 6 `Sendable`/`@MainActor` 标注、现有 `AppStore` / `PlumeAPIClient` / `AiCompleteStreamHub` 方法签名完全匹配且无语法/类型错误。
- 所有新增与修改文件严格控制在 **≤ 800 行**以内，严禁留占位 stub 或假按钮，严禁写入任何真实 API Key。
