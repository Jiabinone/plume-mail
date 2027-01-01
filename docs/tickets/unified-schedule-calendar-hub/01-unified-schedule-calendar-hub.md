# Ticket: unified-schedule-calendar-hub-01

## 目标
端到端实现 Plume Mail 跨收件箱统一日程与承诺日历驾驶舱（纯 Swift 零依赖，无 Rust 改动）。

## 允许修改/新建文件（owned_paths）
- `apple/Sources/PlumeModels/UnifiedScheduleCalendarModels.swift`（新建）
- `apple/Sources/PlumeModels/UnifiedScheduleCalendarEngine.swift`（新建）
- `apple/Sources/PlumeModels/UnifiedScheduleCalendarL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/UnifiedScheduleCalendarSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`（仅在 `if sf == .tempMail` 块中 `RecurringEmailsSidebarRow(store: store)` 下方追加 1 行 `UnifiedScheduleCalendarSidebarRow(store: store)`）
- `apple/Tests/PlumeModelsTests/UnifiedScheduleCalendarTests.swift`（新建）

## 关键复用契约（已对照源码核实）
- `MessageSummary.snoozeUntilTs: Int64?`、`MessageSummary.followUpAtTs: Int64?`
- `OutboxItem.sendAtTs: Int64?`（通过 `store.client.listOutbox(pendingOnly: false)` 获取）
- `RecurringSchedule`（通过 `store.client.listRecurringSchedules()` 获取；字段含 `cadence`, `hour`, `minute`, `tzOffsetMinutes`, `weekday`, `dayOfMonth`, `enabled`, `nextRunTs`, `endAtTs`）
- `MeetingsAgendaEngine.buildAgenda(...)` / `MeetingsAgendaEngine.demoShowcaseItems(...)`
- 跳转原邮件：`store.openMessageInInbox(id:)`

## 验收标准
1. 引擎单测覆盖：5 类事件聚合去重、全部 6 种 `RecurrenceCadence` 在时间窗内展开（含 `enabled=false` 跳过与 `endAtTs` 截断）、日密度分级（free/light/busy/heavy）、类型/搜索/逾期冲突筛选、Markdown 导出包含 `plume://message/<id>` 深度链接、月历 7×6 格子对齐。
2. `UnifiedScheduleCalendarL10n` 双语键集与格式占位符 100% 对称测试通过。
3. `--demo` 模式下侧边栏可打开驾驶舱，Week / Month / Agenda 三视图完整呈现 5 类示例日程、日密度条与逾期/冲突标识；所有头部与胶囊按钮单行不折行。
4. `swift build --package-path apple` 与定向 `swift test --package-path apple --disable-xctest --filter UnifiedScheduleCalendarTests` 全绿，且 `bash scripts/check-file-lines.sh` 通过（`SidebarView+Sections.swift` ≤ 680 行）。
