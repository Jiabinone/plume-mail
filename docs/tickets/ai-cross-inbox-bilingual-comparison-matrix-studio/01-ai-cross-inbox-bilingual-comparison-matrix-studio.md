# Ticket: ai-cross-inbox-bilingual-comparison-matrix-studio-01

## 目标
基于 `docs/specs/ai-cross-inbox-bilingual-comparison-matrix-studio.md`，构建 **跨邮件 AI 双语对比矩阵与多会话情报研报工作室**，让用户在 `InboxBriefingSheet`（Ask My Inbox）中一键将多封跨语种邮件流式综合为结构化双语横向对比矩阵。

## 仅允许新建或修改的文件（Owned Paths）
- `apple/Sources/PlumeProductivityKit/CrossInboxMatrixModels.swift`（新建）
- `apple/Sources/PlumeProductivityKit/CrossInboxMatrixEngine.swift`（新建）
- `apple/Sources/PlumeProductivityKit/CrossInboxMatrixL10n.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/CrossInboxMatrixTriggerButtonView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/CrossInboxMatrixTableView.swift`（新建）
- `apple/Sources/PlumeProductivityUI/Views/CrossInboxMatrixStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+AskInbox.swift`（修改：新增约 10 行挂载 `CrossInboxMatrixTriggerButtonView`）

## 实现要点
1. **Models & L10n（`PlumeProductivityKit`）**：
   - 定义 `CrossInboxMatrixPreset`（`.vendorQuotes`, `.projectMilestones`, `.contractTerms`, `.executivePulse`）、`CrossInboxMatrixCellDisplayMode`（`.bilingual`, `.targetOnly`）、`CrossInboxMatrixCellStatus`（`.best`, `.risk`, `.missing`, `.neutral`）、`CrossInboxMatrixColumn`（含 `citationIndex`, `messageId`, `entityLabel`, `senderLabel`, `sourceLanguageCode`, `dateLabel`）、`CrossInboxMatrixCell`（含 `columnId`, `translatedValue`, `originalValue`, `status`, `note`）、`CrossInboxMatrixRow`（含 `criterion`, `criterionOriginal`, `cells`）、`CrossInboxMatrixReport`（含 `title`, `executiveRecommendation`, `openQuestions`, `columns`, `rows`, `reasoningTrace`, `isDemo`）。
   - `CrossInboxMatrixL10n` 保持 EN / ZH 键 100% 一致（`cross_matrix.*`）。
2. **Engine（`CrossInboxMatrixEngine.swift`）**：
   - `selectCandidates(from messages: [MessageSummary], query: String, preset: CrossInboxMatrixPreset, limit: Int = 6)`：基于主题、摘要、发件人关键词与多语种相关度对收件箱邮件打分，默认返回最多 6 封最高相关邮件（不足时回退最近高信噪比邮件）。
   - `buildStreamingMatrixPrompt(query:preset:candidates:targetLanguage:)`：构造要求模型先输出简短流式执行摘要、再输出标准 JSON 对比矩阵块（含双语字段 `translated_value` / `original_value` / `status` / `open_questions`）的提示词，兼容 `ai.complete_text_stream` 实时流式展示与结束解析。
   - `parseMatrixReport(rawText:reasoningTrace:candidates:query:targetLanguage:)`：支持从含 markdown fence 或混合前缀文本中提取 JSON；若 JSON 截断或不完整则优雅降级构建可读矩阵，绝不崩溃。
   - `exportMarkdown(report:displayMode:localeCode:)`、`exportCsv(report:)`、`composeBriefDraft(report:localeCode:)`（输出高管双语对比邮件主题与正文）。
   - `demoReport(preset:query:candidates:targetLanguage:localeCode:)`：在 `--demo` 模式下生成逼真的跨语种 3 列 × 5 维度对比矩阵（含 EN/JA/ZH 原文摘录、价格/SLA 归一、风险红标与优胜绿标）。
3. **UI（`PlumeProductivityUI` + `InboxBriefingSheet+AskInbox.swift`）**：
   - `CrossInboxMatrixTriggerButtonView`：紧凑 Atelier 风格按钮，自持 `@State private var showMatrixSheet = false`，点击弹出 `CrossInboxMatrixStudioSheetView`。
   - `CrossInboxMatrixStudioSheetView`：900×640 工作室，集成 `AiCompleteStreamHub.shared.start(...)` 与 `cancel(using:)`；流式生成时展示实时增量预览、可折叠 Reasoning Trace 思考轨迹、TTFT/字符速率/术语命中数徽章；生成完成后平滑切换展示 `CrossInboxMatrixTableView`。
   - `CrossInboxMatrixTableView`：展示高管结论卡、双语/目标语切换开关、横向滚动高对比度网格（固定维度首列 + 多实体对比列 + 状态徽章 + 可点 `[#N]` 跳原邮件按钮）、待澄清问题清单。
   - 底部操作条提供「复制 Markdown」「复制 CSV」「生成双语汇报邮件」（调用 `store.prepareNewCompose()` 填充 `store.composeState.subject` / `body` 并调用 `onOpenCompose()` 打开写信窗口）。
   - 在 `InboxBriefingSheet+AskInbox.swift` 的 `askInboxTabContent` 中（作用域条旁边或输入区下方精简位）挂载 `CrossInboxMatrixTriggerButtonView`，传入 `onOpenCompose: { openWindow(id: "compose") }` 与 `onOpenEmail: { id in store.openCitedMessage(id: id) }`。

## 极速零编译模式红线（必须严格遵守）
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（统一在每 3 轮的验收轮集中编译与验证）。
- 请通过严谨代码自查确保 Swift 6 并发安全、`package`/`public` 导出边界、所有 `AppStore` / `AiCompleteStreamHub` 调用签名准确无误。
- 所有新增与修改文件严格控制在 **≤ 800 行**以内，严禁修改 `InboxBriefingSheet.swift` 或任何在途占用文件，严禁留假按钮或真实 API Key。
