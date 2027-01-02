# Ticket: Inbox AI Bilingual Eisenhower Priority & Effort Matrix Studio (`ai-inbox-bilingual-eisenhower-matrix-studio-01`)

> **极速零编译开发模式声明**：本轮为非验收轮，**严禁编写单元测试、严禁运行 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`**。请专注编写高内聚、一次可编译的生产代码，严格控制单文件 ≤ 800 行，确保 EN/ZH 双语键 100% 对称及 `--demo` 完整演示交互。

## 1. 目标与边界
在侧边栏智能工具区新增「AI 双语四象限优先级与耗时矩阵工作室」，严格限定在以下 `owned_paths` 内改动（**不改动 `MessageListView+Toolbar.swift` 及任何在途文件**）：
- `apple/Sources/PlumeTriageKit/InboxEisenhowerMatrixModels.swift`（新建）
- `apple/Sources/PlumeTriageKit/InboxEisenhowerMatrixL10n.swift`（新建）
- `apple/Sources/PlumeTriageKit/InboxEisenhowerMatrixEngine.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/InboxEisenhowerMatrixSidebarRow.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/InboxEisenhowerMatrixCardsView.swift`（新建）
- `apple/Sources/PlumeTriageUI/Views/InboxEisenhowerMatrixStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`（在 `UnifiedScheduleCalendarSidebarRow(store: store)` 后仅增加 ≤ 2 行挂载 `InboxEisenhowerMatrixSidebarRow(store: store)`）

## 2. 详细实现要点

### 2.1 模型层 (`InboxEisenhowerMatrixModels.swift`)
- `EisenhowerQuadrant`: `.doNow` (Q1), `.schedule` (Q2), `.quickDelegate` (Q3), `.lowPrioritySweep` (Q4)（含系统图标名、顺序与本地化键）。
- `EisenhowerEffortBucket`: `.twoMin` (`< 2 min`), `.short` (`5–15 min`), `.deepWork` (`20+ min`), `.noReply` (`No Reply`)（含预计分钟数用于统计总处理时间）。
- `EisenhowerFocusPreset`: `.balanced`, `.fifteenMinSprint`, `.revenueAndClients`, `.engineeringAndOps`。
- `EisenhowerMatrixItem`: `id` (`messageId`), `messageId`, `senderName`, `senderAddress`, `originalSubject`, `translatedSubject: String?`, `detectedLanguage`, `quadrant`, `effort`, `urgencyScore: Int` (0–100), `importanceScore: Int` (0–100), `reasonZh`, `reasonEn`, `suggestedReplyStarter: String?`, `hasDeadlineSignal: Bool`, `isUnread: Bool`, `isStarred: Bool`。
- `EisenhowerMatrixSnapshot`: `items`, `focusGoal`, `executiveSummaryZh`, `executiveSummaryEn`, `usedLiveAi: Bool`, `generatedAtTs: Int64`（含各象限计数与预计总分钟数计算属性）。

### 2.2 双语本地化 (`InboxEisenhowerMatrixL10n.swift`)
- 完整 `en` 与 `zh-Hans` 双语字典，覆盖侧边栏入口名/提示、4 个象限名称与副标题、4 档耗时标签、4 个焦点预设胶囊、自定义焦点输入框占位符、批执行按钮（批量延后 Q2 / 批量归档 Q4 / 复制行动清单）、单卡操作（打开邮件 / 移至象限 / 复制双语速回开场白）及反馈横幅。

### 2.3 引擎与 AI 编排 (`InboxEisenhowerMatrixEngine.swift`)
- **零成本即时初排 (`buildHeuristicMatrix(messages:focusPreset:customGoal:targetLanguage:)`)**：
  - 取收件箱前 24 封有效消息，基于未读/星标/分类（Primary/VIP/Updates/Newsletters/Promotions）、紧迫词（`urgent`, `asap`, `deadline`, `invoice`, `EOD`, `紧急`, `截止`, `至急`, `dringend`）与自定义焦点关键词打分，秒级分配到 Q1–Q4 并估算回复耗时与源语种代码。
- **AI 深度跨语种重排 Prompt & 容错解析**：
  - `buildAiRankingPrompt(messages:focusGoal:targetLanguage:localeCode:)`：要求 `ai.complete_text` 输出严格 JSON，包含 `executive_summary_zh`、`executive_summary_en` 与每封邮件的 `message_id`、`quadrant`、`effort`、`urgency_score`、`importance_score`、`translated_subject`、`reason_zh`、`reason_en`、`suggested_reply_starter`。
  - `parseAiRankingResponse(_:fallbackSnapshot:)`：容错剥离代码块，合并 AI 评分与本地未覆盖消息，保证绝不丢信或报错崩溃。
- **用户象限手动覆写 (`reassign(messageId:to:in:)`)** 与 **Markdown 四象限行动清单导出 (`buildMarkdownActionPlan(snapshot:localeCode:)`)**。
- **`--demo` 丰富双语矩阵 (`buildDemoSnapshot(messages:focusPreset:customGoal:)`)**：
  - 优先映射当前 `store.messages` 的真实 `messageId`（让“打开原邮件 / 延后 / 归档”真实可点！），补充精致的双语译题、耗时与跨语种速回开场白；若列表为空则回退内置 6 封多语种演示样本。

### 2.4 SwiftUI 侧边栏入口与 2×2 工作室 (`PlumeTriageUI`)
- **`InboxEisenhowerMatrixSidebarRow.swift`**：
  - `package struct InboxEisenhowerMatrixSidebarRow: View`，视觉样式与 `UnifiedScheduleCalendarSidebarRow` / `MeetingsAgendaSidebarRow` 完全一致（图标 `square.grid.2x2.fill`、柔和选中/悬停背景、右侧轻量化 Q1 计数徽章，内部持有 `@State private var showSheet = false` 弹出 `InboxEisenhowerMatrixStudioSheetView`）。
- **`InboxEisenhowerMatrixCardsView.swift`**：
  - 拆分 2×2 象限容器卡片（象限色带、标题、数量与总耗时胶囊、象限级快捷批按钮）与紧凑邮件决策卡（源语种胶囊、原文/译文双语标题、双语一句归类理由、耗时胶囊、移动象限菜单、打开原邮件按钮与复制双语回复开场白按钮）。
- **`InboxEisenhowerMatrixStudioSheetView.swift`**：
  - 宽敞 Atelier 工作台弹窗（约 `920×660`），顶部含标题栏、AI 深度重排按钮、复制 Markdown 清单按钮；
  - 焦点目标条：4 个快捷焦点预设胶囊 + 自定义焦点输入框 + 回车触发 AI 重排；
  - AI 执行摘要横幅（双语可读）与 2×2 响应式四象限网格（窄视口自动平滑适配，无截断无重叠）；
  - 真实批执行闭环：Q2「全部延后明早 9:00」批量调用 `store.snoozeMessage`；Q4「批量归档低优先」调用 `store.archiveMessages`（或逐条安全归档 `store.archiveMessage`），并显示明确操作反馈 Toast；点击单卡「打开原邮件」直接选中该邮件并关闭弹窗。

## 3. 代码质量自查清单（零编译模式）
- [ ] `SidebarView+Sections.swift` 仅增加 ≤ 2 行，总行数 ≤ 695 行；零改动 `MessageListView+Toolbar.swift`。
- [ ] 确认调用 `AppStore` 已有公开/`package` 方法签名准确无误（不臆造不存在的 `AppStore` 方法）。
- [ ] 所有新建文件严格 ≤ 800 行，无第三方依赖，`InboxEisenhowerMatrixL10n.swift` EN/ZH 键 100% 对称。
- [ ] `--demo` + `--view unified_inbox` 下侧边栏入口清晰可见，点击即展示完整双语四象限矩阵与交互。
