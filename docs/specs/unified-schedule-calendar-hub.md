# 跨收件箱统一日程与承诺日历驾驶舱（Unified Schedule & Commitment Calendar Hub）

## 1. 背景与痛点
Plume Mail 已经具备 5 条高频的时间维度邮件工作流：
1. **会议与 `.ics` 邀请**（`MeetingsAgendaHubView` / `MeetingsAgendaEngine`）
2. **单次定时发信**（`OutboxItem.sendAtTs`）
3. **周期性定时发信**（`RecurringSchedule` / `client.listRecurringSchedules()`）
4. **稍后提醒唤醒**（`MessageSummary.snoozeUntilTs`）
5. **跟进到期提醒**（`MessageSummary.followUpAtTs`）

但它们目前分散在 5 个彼此孤立的视图与弹窗中，用户无法在一个统一的时间轴/日历上直观回答：*「我今天、明天和本周有哪些会议、定时发信、周期任务、稍后唤醒和逾期跟进？哪一天最拥堵？」*

## 2. 产品目标与核心能力
1. **统一日程事件模型（`UnifiedScheduleCalendarModels.swift`）**：
   - `UnifiedScheduleKind`: `.meeting` | `.scheduledSend` | `.recurringSend` | `.snoozeWake` | `.followUpDue`
   - `UnifiedScheduleViewMode`: `.week`（7 天时间条 + 当日议程）| `.month`（月历网格 + 选中日明细）| `.agenda`（连续时间流分组）
   - `UnifiedScheduleEvent`: `id`, `kind`, `title`, `subtitle`, `timestampTs`, `endTimestampTs?`, `accountId?`, `messageId?`, `outboxId?`, `recurringId?`, `joinUrl?`, `isOverdue`, `isConflict`, `badgeText?`
   - `UnifiedScheduleDaySummary`: `dayStart`, `events`, `countsByKind`, `densityTier`（`.free` / `.light` / `.busy` / `.heavy`）
   - `UnifiedScheduleStats`: `totalCount`, `todayCount`, `overdueCount`, `conflictCount`, `countsByKind`
2. **零依赖确定性聚合与周历引擎（`UnifiedScheduleCalendarEngine.swift`）**：
   - 聚合 5 类来源（`MeetingAgendaItem`、`OutboxItem`、`RecurringSchedule` 展开未来窗口内所有出现时间、`MessageSummary.snoozeUntilTs`、`MessageSummary.followUpAtTs`）并按时间确定性排序去重；
   - **周期发信展开**：基于 `RecurringSchedule` 的 `cadence`（`daily` / `weekdays` / `weekly` / `biweekly` / `monthly` / `lastDayOfMonth`）、`hour`、`minute`、`tzOffsetMinutes`、`weekday`、`dayOfMonth`、`endAtTs`、`enabled`，在给定日期区间 `[rangeStart, rangeEnd]` 内安全展开最多 64 个实例（优先包含 `nextRunTs`）；
   - **日密度与冲突汇总**：按本地 `Calendar` 分天生成 `UnifiedScheduleDaySummary`，标记 `≥ 4` 项为 `.busy`、`≥ 7` 项为 `.heavy`；
   - **筛选与搜索**：支持按 `Set<UnifiedScheduleKind>`、关键词（标题/副标题/邮箱）与「仅逾期/冲突」过滤；
   - **Markdown 周程导出**：一键生成带时间、类型标记与 `plume://message/<id>` 深度链接的干净 Markdown 议程报告；
   - **Demo 演示数据**：`demoEvents(now:calendar:localeCode:)` 在 `--demo` 模式下生成覆盖「昨天逾期 + 今天 + 未来 6 天」的 12+ 条中英混合真实感日程（覆盖全部 5 种类型，含 1 个会议冲突与 1 条逾期跟进），确保视觉验收立即可见丰富层次。
3. **Atelier 统一日程驾驶舱（`UnifiedScheduleCalendarSheetView.swift`）**：
   - 参照 `MeetingsAgendaHubView` 与 `RecurringEmailsStudioSheetView` 模式，提供 `UnifiedScheduleCalendarSidebarRow` 挂载于 `SidebarView+Sections.swift` 中 `if sf == .tempMail` 块末尾（仅新增 1 行！）；
   - 弹窗建议尺寸 `880×620`，适配 Light/Dark 与 `accessibilityReduceMotion`：
     - **顶栏**：标题 + 统计徽章（今日 / 逾期 / 冲突）+ `Week / Month / Agenda` 分段切换 + 上一周期/今天/下一周期导航 + 导出 Markdown 按钮（带复制成功反馈）；
     - **类型筛选胶囊条**：全部 + 5 类独立色标胶囊（含实时数量）+ 实时搜索框；
     - **主体**：
       - `Week` 模式：7 列横向日程卡片条（显示星期、日期、各色小圆点与密度条），点击日期在下方展开该日完整议程列表；
       - `Month` 模式：标准 7×6 月历网格（日期角标显示数量与逾期/冲突指示），点击任意日期在右侧/下方查看当天议程；
       - `Agenda` 模式：按「已逾期 / 今天 / 明天 / 本周 / 更晚」分组的时间线卡片流；
     - **事件卡片交互**：会议卡片支持「加入会议」（安全校验 `https`/`http`）与「打开原邮件」；稍后/跟进/定时/周期卡片支持「打开原邮件」（复用 `store.openMessageInInbox(id:)`）或跳转提示；
     - **数据加载**：打开弹窗时并行拉取 `client.listOutbox(pendingOnly: false)`、`client.listRecurringSchedules()`、复用 `store.messages` 与 `MeetingsAgendaEngine.buildAgenda(...)` / `demoShowcaseItems(...)`，单个 RPC 失败优雅降级绝不白屏；当 `store.isDemoMode || CommandLine.arguments.contains("--demo")` 时合并 `demoEvents(...)`。
4. **独立双语本地化（`UnifiedScheduleCalendarL10n.swift`）**：
   - 独立 `en` / `zh-Hans` 字典，键值与格式占位符 100% 对称，不改动共享 `Localizable.strings`。

## 3. 非目标（Non-Goals）
- 不引入任何第三方 Swift 依赖；
- 不修改任何 Rust 代码、RPC、SQLite schema、`AppStore.swift` 或 `Localizable.strings`；
- 不替换或删除既有 `MeetingsAgendaHubView` 与 `RecurringEmailsStudioSheetView`（作为统一总览入口互补共存）。

## 4. 关键约束与行数红线
- `SidebarView+Sections.swift` 现 672 行，仅新增 1 行（改后 673 行 ≤ 800）；
- 所有新建生产 `.swift` 文件 ≤ 800 行，测试文件 ≤ 1,000 行；
- 所有顶部按钮与筛选胶囊强制 `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`，防止英文长词折行不对称。
