# 跨收件箱行动项与承诺追踪中心（Cross-Inbox Action Items Hub）

## 1. 背景与痛点
Plume Mail 已经具备高质量的 `EmailActionTaskExtractor`（中英双语确定性待办与截止日提取）与 `EmailActionTaskStore`（按邮件本地持久化勾选/新增/删除/已导出状态），并打通了 `AppleRemindersBridge`。
但目前用户**只能打开单封邮件才能看到该邮件的待办清单**，无法跨收件箱全局回答：「我今天有哪些邮件待办到期？哪些已经逾期？哪些邮件承诺还没完成？」。这是一个高频且能立即拉开效率代差的刚需闭环。

## 2. 目标
1. **最小扩展 `EmailActionTaskStore` 读接口**：新增 `PersistedMessageTaskRecord` 结构体与 `allPersistedRecords() -> [PersistedMessageTaskRecord]` 方法，允许聚合引擎读取全部已持久化任务（含用户新增、已勾选、已同步提醒事项状态），不破坏任何现有 API。
2. **跨收件箱聚合引擎 (`ActionItemsHubEngine`)**：
   - 将 **已持久化记录** 与 **当前可见邮件列表 (`store.messages`)** 的确定性抽取结果去重合并（尊重已删除/忽略的 `dismissedExtractedIds` 规则）；
   - 按截止时间精准分桶：`overdue`（已逾期）、`dueToday`（今日到期）、`dueThisWeek`（7 天内到期）、`noDueDate`（无截止日）、`completed`（已完成）；
   - 提供搜索（任务标题、源邮件主题、发件人）与排序（截止日紧急度 / 最新邮件 / 邮件主题）；
   - 提供 KPI 汇总（待办总数、逾期数、今日数、已完成数、已同步提醒事项数）；
   - 导出含 `plume://` 深度链接的 Markdown 任务清单（按分桶分组，可直接粘贴到 Obsidian / Notion / Things / Linear）；
   - 提供 `--demo` 丰富演示数据（当 `store.isDemoMode || store.launchDemoMode` 且本地持久化记录较少时补充多封中英混合、覆盖逾期/今日/本周/无截止日/已完成的行动项样本）。
3. **跨收件箱行动项工坊 (`ActionItemsHubSheetView`)**：
   - 在 `MessageListView+Toolbar.swift` 紧邻 `inboxInsightsButton` 新增紧凑 `24×22` 图标按钮（`checklist`），带悬停提示；在 `MessageListView.swift` 通过 `.sheet(isPresented: $showActionItemsHub)` 弹出 820×580 Atelier 工坊；
   - 顶部 KPI 条（逾期、今日、本周、已完成）支持点击直接联动筛选；
   - 快速新增行：输入标题与可选截止提示，可直接作为独立个人行动项写入 `EmailActionTaskStore`；
   - 行动项列表：复选框勾选完成（实时写回 `EmailActionTaskStore` 保持与单封邮件详情页完全同步）、截止日期徽章（逾期红 / 今日琥珀 / 本周主色）、源邮件主题与发件人、已同步 Reminders 徽章、一键「打开原邮件」（`store.openMessageInInbox(id:)`）、一键删除；
   - 底部操作栏：复制 Markdown 清单、将当前筛选的未完成项导出至 Apple Reminders（复用现有 `AppleRemindersBridge`，`--demo` 下自动走安全模拟模式绝不触发 TCC 弹窗）。
4. **双语本地化 (`ActionItemsHubL10n`)**：独立 `en` / `zh-Hans` 字典，双语键集 100% 对称并受单测校验。

## 3. 非目标（Non-Goals）
- 不修改 `MessageDetailView.swift` 或 `MessageDetailView+ActionTasks.swift`（它们共享同一份 `EmailActionTaskStore` 文件，勾选状态天然互通）；
- 不修改 `SidebarView+Sections.swift` 或 `CommandPaletteView+Items.swift`；
- 不改动任何 Rust 代码、RPC 或 SQLite schema。

## 4. 关键约束与行数红线
- 零第三方 Swift 依赖；
- `EmailActionTaskModels.swift` 现 718 行，本次仅新增 ≤ 25 行，改后必须 ≤ 745 行；
- `MessageListView.swift` 现 695 行，本次仅新增 ≤ 8 行，改后必须 ≤ 705 行；
- `MessageListView+Toolbar.swift` 现 476 行，本次仅新增 ≤ 30 行，改后必须 ≤ 510 行；
- 所有新建生产 `.swift` 文件 ≤ 800 行，测试文件 ≤ 1,000 行；
- 所有头部/操作按钮保持单行 `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`。
