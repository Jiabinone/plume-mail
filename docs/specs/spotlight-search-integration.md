# macOS Native Spotlight Search Integration (`CoreSpotlight`)

## 1. 背景与目标
作为替代 Electron 的原生 macOS 邮件客户端，与系统级 **Spotlight（`⌘Space`）** 的深度集成是原生 SwiftUI 应用的核心体验优势。用户无需先切换或唤醒邮件客户端，即可在系统任意位置通过 `⌘Space` 检索 Plume Mail 中的邮件主题、发件人、标签与可选摘要，回车后直达 Plume Mail 对应邮件详情页。

本规格书定义基于 Apple 第一方 `CoreSpotlight` 框架（零第三方依赖）的端到端隐私优先 Spotlight 索引与跳转方案。

## 2. 核心设计原则
1. **零第三方依赖**：仅使用 macOS 系统内置 `CoreSpotlight` 与 `UniformTypeIdentifiers` 框架。
2. **隐私优先可控**：
   - 在 **设置 → 通用** 提供独立「Spotlight 系统搜索」卡片，支持开关启停（默认开启，可一键关闭并自动清空系统索引）。
   - 提供「仅索引主题与发件人（隐藏正文预览）」隐私开关（默认关闭；开启后 `contentDescription` 仅包含发件人与账号信息，不向系统 Spotlight 写入邮件正文 snippet）。
   - 索引数量上限默认 `500` 条最新邮件，避免无界膨胀。
3. **`--demo` 与测试严格隔离**：
   - `SpotlightIndexingService` 通过协议 `SpotlightIndexBackend` 抽象底层索引器；
   - 真实模式使用 `CSSearchableIndex.default()`，而 `--demo` 模式与单元测试使用内存实现 `InMemorySpotlightIndexBackend`，确保演示与 CI 绝不污染宿主用户的真实 Spotlight 索引，同时设置页状态与按钮交互保持完整可用。
4. **复用既有消息打开链路**：
   - Spotlight 点击回调通过 `.onContinueUserActivity(CSSearchableItemActionType)` 接收 `NSUserActivity`，解析 `CSSearchableItemActivityIdentifier`（格式 `plume.message.<message_id>`），唤起主窗口并调用 `store.openMessageById(messageId)`。

## 3. 数据模型与标识符规范（`PlumeModels`）
- **新增 `SpotlightIndexingModels.swift`**：
  - `SpotlightIndexingPreferences`（`Codable, Equatable, Sendable`）：
    - `isEnabled: Bool`（默认 `true`）
    - `privacySubjectAndSenderOnly: Bool`（默认 `false`）
    - `maxIndexedItems: Int`（默认 `500`，范围 `50...2000`）
  - `SpotlightSearchableRecord`（`Equatable, Sendable`）：
    - `uniqueIdentifier: String` — 固定前缀 `plume.message.<messageId>`
    - `domainIdentifier: String` — 固定前缀 `plume.account.<accountId>`
    - `messageId: String`
    - `title: String` — 邮件主题（空主题回退为本地化无主题文案）
    - `contentDescription: String` — 隐私开启时仅显示发件人；关闭时显示发件人 + 截断至 200 字符的 snippet
    - `keywords: [String]` — 发件人姓名、发件人邮箱、标签名列表、`"Plume Mail"`
    - `contentModificationDate: Date`
    - `static func from(summary: MessageSummary, preferences: SpotlightIndexingPreferences, localeCode: String) -> SpotlightSearchableRecord`
    - `static func parseMessageId(fromUniqueIdentifier identifier: String) -> String?`
- **新增 `SpotlightIndexingL10n.swift`**：
  - 独立 EN / 简体中文双语词典（遵循 `SmartSnoozeL10n` / `FocusModeL10n` 规范，不修改 `Localization.swift`），覆盖设置卡片标题、开关说明、隐私模式说明、状态统计、重建/清空按钮与 Toast 提示。

## 4. 服务层与主窗口接线（`PlumeApp`）
- **新增 `SpotlightIndexingService.swift`**：
  - 定义 `SpotlightIndexBackend` 协议（`index(records:) async throws`、`delete(identifiers:) async throws`、`deleteAll() async throws`）。
  - 实现 `CoreSpotlightIndexBackend`（封装 `CSSearchableIndex.default()`，`UTType.emailMessage`）与 `InMemorySpotlightIndexBackend`（用于 `--demo` 与单测）。
  - `@MainActor @Observable final class SpotlightIndexingService`：
    - `static let shared = SpotlightIndexingService()`
    - `preferences: SpotlightIndexingPreferences`（`UserDefaults` 持久化，key: `plume.spotlight.preferences.v1`）
    - `indexedCount: Int`、`lastIndexedAt: Date?`、`isIndexing: Bool`、`lastError: String?`
    - `configureForDemoIfNeeded(isDemo: Bool)`：在 `--demo` 启动时切换为内存后端，并在首次同步时填充演示消息计数。
    - `syncMessages(_ messages: [MessageSummary], localeCode: String) async`：按 `maxIndexedItems` 截断并防抖增量 upsert；若 `isEnabled == false` 则直接跳过。
    - `reindexNow(messages: [MessageSummary], localeCode: String) async`：清空并全量重建。
    - `clearIndex() async`：清空全部 Plume 域索引并归零计数。
    - `setEnabled(_ enabled: Bool, messages: [MessageSummary], localeCode: String) async`：关闭时自动清空索引，开启时立即触发重建。
- **修改 `PlumeApp.swift`**：
  - 在 `Window(store.l("app.name"), id: "main")` 根视图挂载 `.onContinueUserActivity(CSSearchableItemActionType)`：提取 `CSSearchableItemActivityIdentifier`，通过 `SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier:)` 解析 `messageId`，调用 `openWindow(id: "main")` 与 `Task { await store.openMessageById(messageId) }`。
  - 挂载轻量 `SpotlightIndexSyncModifier(store: store)`（监听 `store.messages` 列表变化，自动同步到 `SpotlightIndexingService.shared`；首次 `.task` 根据 `--demo` 环境自动选择后端）。

## 5. 设置页 UI（`SettingsView+General.swift` + `SpotlightSettingsSectionView.swift`）
- **新增 `SpotlightSettingsSectionView.swift`**：
  - 复用 `SettingsSectionCard`、`SettingsControlRow`、`SettingsRowDivider`、`SettingsActionButtonStyle` 等原生 Atelier 组件：
    - 标题行：Spotlight 搜索（`⌘Space`）+ 状态胶囊（已索引 N 封 / 已停用 / 索引中）。
    - 主开关：启用 macOS Spotlight 索引。
    - 隐私开关：仅索引主题与发件人（不索引正文摘要）。
    - 底部操作行：显示最近更新时间 + 「立即重建」与「清空索引」按钮（`--demo` 下展示轻量标识提示当前为演示内存索引）。
- **修改 `SettingsView+General.swift`**：
  - 在 `GeneralSettingsTab` 内嵌入 `SpotlightSettingsSectionView(store: store)`（仅增约 3–5 行，保持文件远低于 800 行红线）。

## 6. 测试与验证
- **新增 `apple/Tests/PlumeModelsTests/SpotlightIndexingTests.swift`**：
  - 验证 `SpotlightSearchableRecord.from(...)` 正确生成 `uniqueIdentifier`、`domainIdentifier`、关键词，以及 `privacySubjectAndSenderOnly = true` 时严格不包含 snippet 内容；
  - 验证 `parseMessageId(fromUniqueIdentifier:)` 对合法 ID、非法前缀、空字符串的边界处理；
  - 验证 `SpotlightIndexingPreferences` 序列化/反序列化与 `maxIndexedItems` 边界裁剪；
  - 验证 `SpotlightIndexingL10n` EN/ZH 键值 100% 对齐无缺失。
- 视觉验证：使用 `--demo --open-settings general`（中英文 + 浅深色）确认设置卡片排版、间距、对比度与可交互性。
