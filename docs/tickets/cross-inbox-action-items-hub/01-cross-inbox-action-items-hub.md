# Ticket: cross-inbox-action-items-hub-01

## 交付范围
基于现有 `EmailActionTaskExtractor`、`EmailActionTaskStore` 与 `AppleRemindersBridge`，打造**跨收件箱行动项与承诺追踪中心**，将分散在单封邮件里的待办和截止日聚合为一个统一可执行工作台。

## 所有权路径（owned_paths）
- `apple/Sources/PlumeModels/EmailActionTaskModels.swift`（最小扩展：仅增 `PersistedMessageTaskRecord` + `allPersistedRecords()`，≤ 25 行，现 718 行 → 改后 ≤ 745 行）
- `apple/Sources/PlumeModels/ActionItemsHubEngine.swift`（新建）
- `apple/Sources/PlumeModels/ActionItemsHubL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ActionItemsHubSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageListView.swift`（最小接线：`@State var showActionItemsHub = false` + `.sheet`，≤ 8 行，现 695 行 → 改后 ≤ 705 行）
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`（最小接线：在 `inboxInsightsButton` 旁加 `actionItemsHubButton`，≤ 30 行，现 476 行 → 改后 ≤ 510 行）
- `apple/Tests/PlumeModelsTests/ActionItemsHubTests.swift`（新建）

## 详细实现要求
1. **`EmailActionTaskModels.swift` 最小扩展**
   - 新增 `public struct PersistedMessageTaskRecord: Sendable, Equatable`（`messageId`, `tasks`, `dismissedExtractedIds`, `updatedAtTs`）。
   - 在 `EmailActionTaskStore` 新增 `public func allPersistedRecords() -> [PersistedMessageTaskRecord]`（加锁读取并按 `updatedAtTs` 降序返回）。

2. **聚合引擎 (`ActionItemsHubEngine.swift`)**
   - `ActionItemBucket`: `overdue`, `dueToday`, `dueThisWeek`, `noDueDate`, `completed`
   - `ActionItemFilter`: `all`, `open`, `overdue`, `dueToday`, `dueThisWeek`, `completed`
   - `ActionItemSort`: `urgency`, `newestMessage`, `subject`
   - `ActionHubEntry`: `id`（`messageId::taskId`）, `messageId`, `accountId`, `messageSubject`, `senderDisplay`, `messageDateTs`, `task: EmailActionTask`, `bucket: ActionItemBucket`, `isDemoEntry: Bool`
   - `ActionHubSummary`: `openCount`, `overdueCount`, `dueTodayCount`, `dueThisWeekCount`, `completedCount`, `exportedCount`
   - `bucket(for:nowTs:calendar:) -> ActionItemBucket`（严格基于本地日历日边界计算 `overdue` / `dueToday` / `dueThisWeek`）
   - `buildEntries(records:messages:nowTs:calendar:includeDemoFallback:localeCode:) -> [ActionHubEntry]`
     - 对每封 `messages` 执行 `EmailActionTaskExtractor`（无持久化时也能即时看到可行动邮件待办），与 `records` 合并并排除 `dismissedExtractedIds`；
     - 对仅存在于 `records`（不在当前页 `messages` 中）的持久化任务依然保留展示（保障跨文件夹/跨视图完整度）；
     - 独立个人待办使用约定 `messageId = "plume-personal-inbox"`；
     - `includeDemoFallback == true` 且非演示条目为空时，提供 6 条涵盖全部 5 个分桶的中英混合高质量演示条目。
   - `filterAndSort(_:filter:query:sort:)`
   - `summarize(_:) -> ActionHubSummary`
   - `exportMarkdown(entries:localeCode:) -> String`（按分桶分组，真实邮件附 `plume://message/<percentEncodedId>` 深度链接）

3. **双语 (`ActionItemsHubL10n.swift`)**
   - 完整 `en` / `zh-Hans` 字典，键集 100% 一致。

4. **UI (`ActionItemsHubSheetView.swift` + `MessageListView` + `MessageListView+Toolbar`)**
   - 工具栏图标按钮 `actionItemsHubButton` 与 `inboxInsightsButton` 同款 `24×22` 胶囊样式，图标 `checklist`。
   - `ActionItemsHubSheetView`（820×580）：
     - 顶部标题、计数角标、关闭按钮（`ESC`）；
     - 可点击 KPI 卡片行（逾期 / 今日 / 本周 / 待办 / 已完成）；
     - 搜索框 + 筛选胶囊 + 排序菜单；
     - 快速新增栏（标题输入 + 回车/点击添加，自动通过 `EmailActionTaskExtractor.extractDueInfo` 识别标题内日期提示并写入 `EmailActionTaskStore`）；
     - 按分桶展示的行动项列表，勾选状态直接写回 `EmailActionTaskStore`，支持跳转原邮件（`store.openMessageInInbox(id:)`）与删除；
     - 底部操作栏：复制 Markdown 清单、导出未完成项至 Apple Reminders（复用 `AppleRemindersBridge`，`--demo` 下安全模拟并标记 `exportedToReminders` 反馈条）。
     - 全部按钮 `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`。

5. **单元测试 (`ActionItemsHubTests.swift`)**
   - 分桶时间边界计算（过去昨天/今日早些/今日晚些/3 天后/10 天后/无日期/已完成）
   - 持久化记录与邮件抽取结果合并、已忽略 ID 不复现、跨视图孤立持久化记录保留
   - 排序、搜索、KPI 汇总精确性
   - Markdown 导出（分桶标题、完成标记 `[x]`/`[ ]` 与 `plume://` 深度链接）
   - `EmailActionTaskStore.allPersistedRecords()` 隔离目录读写测试
   - `ActionItemsHubL10n` EN/ZH-Hans 键集 100% 一致性校验

## 验收标准
- `bash scripts/check-file-lines.sh` 通过
- `swift build --package-path apple` 与 `swift test --package-path apple --disable-xctest --filter ActionItemsHubTests` 通过
- 不触碰任何被占用的 `owned_paths`
