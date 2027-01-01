# Ticket: email-read-later-queue-01

## 目标
端到端实现「邮件稍后阅读书签队列与沉浸阅读工坊（Email Read-Later Queue Studio）」，包含 `PlumeModels` 纯 Swift 引擎/持久化/双语字典、`PlumeApp` 侧边栏入口 + 邮件列表右键菜单 + `780×580` Atelier 工坊弹窗、`--demo` 演示队列与完整单元测试。

## 允许修改的路径（Owned Paths）
- `apple/Sources/PlumeModels/ReadLaterModels.swift`（新建）
- `apple/Sources/PlumeModels/ReadLaterEngine.swift`（新建）
- `apple/Sources/PlumeModels/ReadLaterStore.swift`（新建）
- `apple/Sources/PlumeModels/ReadLaterL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/ReadLaterSidebarRowView.swift`（新建）
- `apple/Sources/PlumeApp/Views/ReadLaterQueueSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`（1 行挂载）
- `apple/Sources/PlumeApp/Views/MessageListView+Row.swift`（最小右键菜单项挂载）
- `apple/Tests/PlumeModelsTests/ReadLaterQueueTests.swift`（新建）

## 实施清单
1. **模型与双语字典（`PlumeModels`）**：
   - 在 `ReadLaterModels.swift` 定义 `ReadLaterStatus`、`ReadLaterTopic`、`ReadLaterSortOrder`、`ReadLaterItem`、`ReadLaterSummary`。
   - 在 `ReadLaterL10n.swift` 完整编写 `en` 与 `zh-Hans` 双语字典，键与格式占位符 100% 对齐。
2. **核心引擎与持久化（`PlumeModels`）**：
   - 在 `ReadLaterEngine.swift` 实现中英混排阅读时长估算、启发式主题打标、筛选/排序/预算汇总、`quickFiveMinutePick`、带 `plume://message/<id>` 的 Markdown 合集导出与 4 条 `--demo` 双语示例数据。
   - 在 `ReadLaterStore.swift` 实现 `UserDefaults` JSON 持久化（支持测试 suite 注入；`--demo` 模式下严格内存隔离并预置示例）、按 `messageId` 去重、进度 0–100 钳制与状态自动联动、清理已读完。
3. **SwiftUI 界面与最小接线（`PlumeApp`）**：
   - 新建 `ReadLaterSidebarRowView.swift`：独立管理 `showReadLaterSheet` 状态，显示待读篇数徽章与剩余时长 Tooltip。
   - 在 `SidebarView+Sections.swift` 紧跟 `UnifiedScheduleCalendarSidebarRow(store: store)` 挂载 1 行 `ReadLaterSidebarRow(store: store)`。
   - 在 `MessageListView+Row.swift` 右键菜单追加「加入稍后阅读 / 移出稍后阅读」切换项（不改动 `MessageListView+Toolbar.swift` 以保持窄列表栏清爽）。
   - 新建 `ReadLaterQueueSheetView.swift`（`780×580`）：预算 Hero、一键收藏当前选中邮件（含可选「同时归档出收件箱」）、5 分钟快读精选条、状态 Tab + 主题筛选 + 搜索 + 排序、进度步进与感悟笔记编辑、打开原邮件、清理已读完、复制/导出 Markdown 合集。
4. **单元测试（`PlumeModelsTests`）**：
   - 编写 `ReadLaterQueueTests.swift` 覆盖时长估算、自动分类、CRUD 去重与 demo 隔离、进度与状态联动、预算/精选/排序、Markdown 导出及 L10n 对称性。

## 验收标准
- `bash scripts/check-file-lines.sh` 通过（生产 ≤ 800 行，测试 ≤ 1,000 行）。
- `swift test --package-path apple --disable-xctest --filter ReadLaterQueueTests` 全绿。
- `swift build --package-path apple --disable-index-store` 编译零错误。
- 无第三方 Swift 依赖，窄列表工具栏零拥挤，`--demo` 不污染真实 `UserDefaults`。
