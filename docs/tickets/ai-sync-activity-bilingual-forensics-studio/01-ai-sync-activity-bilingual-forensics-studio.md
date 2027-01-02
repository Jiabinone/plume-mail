# Ticket 01: Sync Activity Log AI Bilingual Timeline Forensics & Provider Escalation Studio

## 目标
基于 [spec](../../specs/ai-sync-activity-bilingual-forensics-studio.md)，在 `PlumeTriageKit` 与 `PlumeTriageUI` 中端到端实现 `SyncActivityLogSheetView` 的 AI 双语时间线法证抽屉、故障聚类脱敏引擎与跨语言 IT/服务商工单工作室。

## 极速零编译模式约束（必须严格遵守）
- **本票处于非验收轮的极速零编译模式**：**严禁**编写单元测试、**严禁**运行 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`。
- 请专注一次性写出高质量、可直接通过 Swift 6 严格并发编译的生产代码。
- 自觉控制每个新增/修改的 `.swift` 文件严格 **≤ 800 行**（`SyncActivityLogSheetView.swift` 现有 584 行，改动后保持在 ≤ 635 行）。
- 严禁写入任何真实 API Key，严禁留假按钮或占位 stub。

## 允许修改与新建的文件（strictly owned_paths）
1. `apple/Sources/PlumeTriageKit/SyncActivityAiModels.swift`（新建）
2. `apple/Sources/PlumeTriageKit/SyncActivityAiL10n.swift`（新建）
3. `apple/Sources/PlumeTriageKit/SyncActivityAiEngine.swift`（新建）
4. `apple/Sources/PlumeTriageUI/Views/SyncActivityLogSheetView.swift`（轻量集成）
5. `apple/Sources/PlumeTriageUI/Views/SyncActivityLogSheetView+AiForensics.swift`（新建）
6. `apple/Sources/PlumeTriageUI/Views/SyncActivityAiDrawerView.swift`（新建）
7. `apple/Sources/PlumeTriageUI/Views/SyncActivityAiStudioSheetView.swift`（新建）
8. `docs/specs/ai-sync-activity-bilingual-forensics-studio.md`（已由主控落盘，可按实现同步）
9. `docs/tickets/ai-sync-activity-bilingual-forensics-studio/01-ai-sync-activity-bilingual-forensics-studio.md`（本票）

## 实现步骤

### Step 1: `PlumeTriageKit` 法证模型、L10n 与聚类脱敏引擎
- **`SyncActivityAiModels.swift`**：
  - 定义 `SyncActivityAiLanguage`（7 语种：`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`）、`SyncActivityForensicVerdict`、`SyncActivityPatternKind`、`SyncActivityCluster`、`SyncActivityRemediationStep`、`SyncActivityTicketAudience`、`SyncActivityFactGuardReport`、`SyncActivityAiReport`、`SyncActivityAiTicketDraft`。
  - 所有跨模块公共类型严格 `public` + `Sendable`（需缓存项同时遵循 `Codable`）。
- **`SyncActivityAiL10n.swift`**：
  - 实现 `public enum SyncActivityAiL10n: Sendable`，包含完整且 100% 键对称的 EN 与 `zh-Hans` 双语字典。
- **`SyncActivityAiEngine.swift`**：
  - 实现 `sanitizeLogMessage(_ raw: String?) -> (sanitized: String, redactedCount: Int)`，覆盖 Bearer / Authorization / XOAUTH2 / JWT / `ya29.` / `sk-` / `refresh_token` / `password` / 长随机 Token 脱敏。
  - 实现 `extractErrorCodes(from:)`、`analyzeLocally(report:targetLanguage:userLocaleCode:)`、`buildHeuristicTicket(report:audience:targetLanguage:userLocaleCode:)`、`buildTranslationGlossary(from:)`、`evaluateFactGuard(codes:against:)`、`cacheKey(...)`、`buildMarkdownExport(...)` 与 `makeDemoReport()`。
  - 精确对齐 `PlumeModels/SyncActivityModels.swift` 的既有字段（`SyncActivityEntry`: `seq`, `ts`, `accountId`, `displayName`, `email`, `protocolName`, `kind`, `level`, `durationMs`, `backoffSecs`, `consecutiveErrors`, `message`；`SyncActivityReport` 字段请先读取 `SyncActivityModels.swift` 确认完整定义）。

### Step 2: `PlumeTriageUI` 视图与实时 AI 编排
- **`SyncActivityLogSheetView.swift`**：
  - 显式 `import PlumeTriageKit`，新增 `@Environment(\.openWindow) var openWindow` 及精简的 AI 视图状态（`isAiForensicsExpanded`, `showAiForensicsStudio`, `aiForensicsReport`, `isRunningAiForensics`, `aiTargetLanguage`, `showAiBilingualSecondary`, `aiTicketDraft`, `selectedTicketAudience`, `isGeneratingAiTicket`）。
  - 在 `filterToolbar` 下方或独立操作条提供清晰不截断的 `AI 时间线法证` 切换按钮与「工单工作室」入口；在 `timelineContainer` 上方按需渲染 `SyncActivityAiDrawerView`；在根视图挂载 `.sheet(isPresented: $showAiForensicsStudio)` 打开 `SyncActivityAiStudioSheetView`。
- **`SyncActivityLogSheetView+AiForensics.swift`**：
  - 实现 `runAiForensics(forceRefresh:)` 与 `generateAiEscalationTicket(forceRefresh:)`：
    1. 优先对当前 `report`（或 `--demo` 且条目为空时的 `makeDemoReport()`）执行本地脱敏聚类。
    2. 查 `store.client.getTranslationCache(key:)`；未命中且 `store.settings.ai.enabled` 时，使用 `buildTranslationGlossary` 锁定错误码/协议名/脱敏占位符，调用 `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 获取真实大模型双语叙事或跨语言工单并写回 `setTranslationCache`。
    3. 离线/未启用 AI/异常时平滑降级至确定性双语结果并清晰标注模式。
  - 实现 `openTicketInCompose(subject:body:targetLanguage:)`，写入 `store.composeState` 并调用 `openWindow(id: "compose")`。
- **`SyncActivityAiDrawerView.swift`** 与 **`SyncActivityAiStudioSheetView.swift`**：
  - 遵循 Plume Atelier 设计体系与 `accessibilityReduceMotion` 动效规范。
  - 头部与卡片布局避免多控件挤压导致标题/副标题截断；错误码与时间戳采用等宽字体；展示脱敏计数安全徽章与 Fact-Guard 保真状态。

## 完成定义（Definition of Done）
- 所有 7 个 Swift 文件编译类型完整、导入准确（显式导入 `PlumeTriageKit`, `PlumeClient`, `PlumeModels`, `PlumeAppCore`, `SwiftUI`），每个文件严格 ≤ 800 行。
- EN/ZH 文案 100% 键对称。
- `--demo` 与真实 AI 通道下均能完成时间线法证、脱敏统计、工单生成、回译核验与 Compose 直达闭环。
