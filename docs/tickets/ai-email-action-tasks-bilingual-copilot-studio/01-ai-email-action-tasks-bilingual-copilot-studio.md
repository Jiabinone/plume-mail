# Ticket 01: AI Per-Message Action Tasks Bilingual Extractor, Priority Strategist & Delegation Studio

- **ID**: `ai-email-action-tasks-bilingual-copilot-studio-01`
- **Spec**: `docs/specs/ai-email-action-tasks-bilingual-copilot-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox --lang en --appearance dark`, `--view unified_inbox --lang zh-Hans --appearance light`)

## 1. Goal
升级阅读器中的单封邮件行动清单卡片 `EmailActionTasksCardView`（当前 529 行），集成 **AI 深度双语任务挖掘、优先级/责任方分级与跨语言 ETA 确认/委派回复工作室**，补足静态正则在隐性承诺、多语种任务规范化以及跨语言确认回复上的短板，并与现有 `onAddTask` / Apple Reminders 导出与 Compose 快捷回复无缝闭环。

## 2. Owned Paths (Strict Scope)
仅允许新建/修改以下文件，严禁触碰任何其他路径：
- `apple/Sources/PlumeProductivityKit/EmailActionTasksAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/EmailActionTasksAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/EmailActionTasksAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/EmailActionTasksCardView.swift` (modify, keep ≤ 590 lines)
- `apple/Sources/PlumeProductivityUI/Views/EmailActionTasksCardView+AiCopilot.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/EmailActionTasksAiDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/EmailActionTasksAiStudioSheetView.swift` (new)

## 3. Implementation Requirements

### 3.1 Domain Layer (`PlumeProductivityKit`) — 全部对外符号声明为 `public`
1. **`EmailActionTasksAiModels.swift`**（仅 `import Foundation` / `import PlumeModels`）：
   - 定义 `EmailTaskAiOwner`（`me`, `sender`, `colleague`）、`EmailTaskAiPriority`（`urgent`, `high`, `normal`）、`EmailTaskAiTitleFormat`（`targetLanguage`, `sourceLanguage`, `bilingualPair`）、`EmailTaskAiReplyMode`（`confirmEta`, `delegateHandoff`）、`EmailTaskAiTone`（`executive`, `polite`, `collaborative`）、`EmailTaskAiLanguage`（7 语种：`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`）。
   - 定义 `EmailTaskAiExtractedItem`（`id`, `sourceTitle`, `translatedTitle`, `remindersTitle`, `owner`, `priority`, `dueHint`, `timezoneCue`, `evidenceSnippet`, `blockerNote`, `isAlreadyInChecklist`）。
   - 定义 `EmailTaskAiFactCheck`（核验日期/金额/编号保真情况与告警列表）、`EmailTaskAiAnalysis`（`messageId`, `detectedSourceLanguage`, `summaryHeadline`, `summaryNarrative`, `items`, `factCheck`, `usedLiveAi`, `generatedAtTs`, `isDemoData`）与 `EmailTaskAiReplyDraft`（`mode`, `language`, `tone`, `subject`, `body`, `backTranslationBody`, `factCheck`, `usedLiveAi`）。
2. **`EmailActionTasksAiEngine.swift`**：
   - 实现 FNV-1a 64-bit 缓存键（前缀 `email_action_tasks_ai_v1:`，融合 `messageId`、当前任务标题集合摘要、UI 语言与术语表指纹）与 6 小时 TTL 编解码。
   - 实现 `formatTitle(for:format:)`（按目标语 / 原语 / `目标语 · 原语` 输出干净的 Reminders 友好短标题，长度截断合理）与 `isDuplicateTask(_:existingTasks:)` 去重判定。
   - 实现确定性多语种隐性承诺挖掘器 `analyzeLocally(messageId:subject:senderName:bodyText:existingTasks:localeCode:glossaryEntries:)`，能从英文/中文/日文/德文邮件正文提取隐性请求、推导责任方与紧急度，并识别邮件主要语种。
   - 实现 AI 结构化提示词构造（`buildMiningPrompt`、`buildReplyPrompt`）与容错 JSON 解析器（兼容 markdown code fence 与字段兜底），以及合并 `AiTodoItem`（来自 `ai.extract_todos`）与翻译/分析结果的合并器。
   - 实现 Fact Guard（提取邮件中的日期/货币数字/工单号，校验挖掘结果与草稿中关键数字未丢失或篡改）。
   - 实现 7 语种确认 ETA / 委派同事双语草稿的本地兜底生成器（附带回译文本），以及高质量 EN / ZH-Hans `--demo` 演示数据。
3. **`EmailActionTasksAiL10n.swift`**：
   - 完整 EN 与 ZH-Hans 本地化字典，确保键 100% 对称、零缺失。

### 3.2 UI Layer (`PlumeProductivityUI`)
1. **`EmailActionTasksCardView.swift`**（严格控制改动 ≤ 45 行）：
   - 添加 AI 分析状态、加载态、抽屉展开态、Studio 弹窗态、默认采纳标题格式与轻提示状态；
   - 在 `headerRow` 中加入紧凑型 AI 深度挖掘触发按钮（图标 `sparkles` + 简短文案），确保不与导出 Reminders 按钮挤压冲突；
   - 在 `expandedCard` 内合适位置挂载 `aiActionTasksDrawerSection`，并绑定 `.sheet(isPresented: $showActionTasksAiStudio)` 与 `.onChange(of: messageId)`（切换邮件时自动清空/重置当前 AI 状态）。
2. **`EmailActionTasksCardView+AiCopilot.swift`**：
   - 实现 `runActionTasksAiAnalysis(forceRefresh:)`：
     - 读取当前邮件上下文（优先 `store.selectedDetail` 若 `summary.id == messageId`，否则从 `store.messages` 按 `messageId` 查找主题/发件人/摘要，结合当前 `tasks`）；
     - 启用 `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)`；
     - 非 demo 下先查 `store.client.getTranslationCache(key:)`；
     - 在线模式优先尝试 `store.client.aiExtractTodos(messageId: messageId, outputLanguage: localeCode)`（若失败不阻塞），并调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 获取深度双语挖掘与责任/优先级 JSON；写入缓存（demo 跳过持久化）；失败平滑降级至本地确定性引擎。
   - 实现 `adoptAiTask(_:)` 与 `adoptAllNewAiTasks()`：将格式化后的任务标题逐条通过现有 `onAddTask(title)` 写入当前邮件清单并刷新已采纳状态。
   - 实现 `generateBilingualReply(mode:language:tone:)` 与 `openReplyDraftInCompose(_:)`：若 `store.selectedDetail?.summary.id == messageId` 则调用 `store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: draft.body)`，否则复制正文到 `NSPasteboard.general` 并展示成功反馈。
3. **`EmailActionTasksAiDrawerView.swift`** & **`EmailActionTasksAiStudioSheetView.swift`**：
   - 遵循 Plume Atelier 风格，完美支持 Light/Dark 与 `accessibilityReduceMotion`。
   - Studio 弹窗尺寸 `780 × 580`，包含 Tab 1「深度双语任务挖掘与采纳」与 Tab 2「跨语言确认与委派回复」（含目标语切换、语气切换、回译核验卡片、一键复制与一键填入写信回复）。

## 4. Constraints & Delivery Discipline (Fast Zero-Compile Mode)
- **严禁编写单元测试**；**严禁运行** `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。
- **自觉保证一次可编译**：仔细确认 `EmailActionTask`（`PlumeProductivityKit`）、`AiTodoItem`（`PlumeModels`）、`store.selectedDetail`、`store.expandQuickReplyToCompose(detail:replyAll:body:)`、`store.client.aiExtractTodos`、`store.client.aiTranslateText`、`store.client.getTranslationCache`、`store.client.setTranslationCache`、`TranslationGlossaryStore.shared` 的真实签名与模块导入。
- **文件行数红线**：每个文件严格 ≤ 800 行。
- 严禁写入真实 API Key 或留假按钮/stub。
