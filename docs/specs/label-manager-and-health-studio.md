# 自定义标签管理与整理工坊（Custom Labels Manager & Consolidation Studio）

## 1. 背景与痛点
Plume Mail 已经具备自定义颜色标签表（`labels` / `message_labels`）及基础 RPC（`labels.list`、`labels.upsert`、`labels.delete`、`messages.set_labels`、`messages.batch_set_labels`），但在产品体验与数据一致性上存在两个明显断层：
1. **后端缺失原子操作**：没有事务级 `labels.merge`（把一个或多个源标签的所有邮件关系迁移至目标标签并删除源标签，避免主键冲突或遗留孤儿关系）与 `labels.reorder`（按顺序批量更新 `position`）。
2. **前端缺乏集中管理台**：侧边栏右键标签只能「删除」，没有集中查看标签分布占比、检测空标签（0 封邮件）与近似重复标签（大小写/空白/标点归一化冲突，如 `"Client-A"` vs `"Client A"`）、拖拽/按钮调整排序、一键合并、批量清理空标签或导入/导出标签配置的工坊界面。

## 2. 目标与非目标
### 目标
- **Rust 全栈原子 RPC（`#![forbid(unsafe_code)]`，无 SQLite schema 迁移）**：
  - `labels.merge`：接收 `{ source_label_ids: Vec<String>, target_label_id: String, delete_sources: bool }`，在单一 SQLite 事务内校验目标与源标签均存在、拒绝 self-merge，执行 `INSERT OR IGNORE INTO message_labels (message_id, label_id) SELECT message_id, ?target FROM message_labels WHERE label_id = ?source`，按需删除源关系或直接 `DELETE FROM labels`，返回 `{ merged_source_count, migrated_links, target_label: MailLabel, labels: Vec<MailLabel> }`。
  - `labels.reorder`：接收 `{ label_ids: Vec<String> }`，在单一事务内按提交顺序重写 `position = 0, 1, 2...`（未列出的现有标签顺延排在末尾，确保不丢失），返回更新后的有序 `Vec<MailLabel>`。
- **Swift 模型与客户端层**：
  - `PlumeClient+LabelStudio.swift` 封装 `mergeLabels(sourceIds:targetId:deleteSources:)` 与 `reorderLabels(ids:)`。
  - `LabelManagerModels.swift` 提供纯函数健康分析引擎 `LabelManagerEngine`：
    - 统计概览（总标签数、总标记次数、空标签数、近似重复分组数、最常用标签）；
    - `detectEmptyLabels(_:)`；
    - `detectNearDuplicateGroups(_:)`（归一化小写、折叠空白与 `-`/`_`/`/` 分隔符后分组，检测 ≥2 个标签的冲突组）；
    - `shareRatio(for:in:)`；
    - `LabelExportBundle` JSON 导出/导入规划（去重、色板归一化、最大 48 字符校验）；
    - `--demo` 环境下支持内存模拟合并/排序以便 UI 完整交互演示。
- **原生 Atelier 工坊 UI**：
  - `LabelManagerStudioSheetView`（780×560）：顶部 4 个统计胶囊、健康提醒条（空标签一键清理、近似重复组一键打开合并确认弹层）、排序/搜索栏、标签行列表（色点+实时色板弹出切换、行内重命名、邮件数量与占比进度条、上移/下移排序按钮、设为合并源/删除确认）、JSON 导出与导入预览。
  - 两个无冲突挂载入口（**零触碰 `SidebarView*`**）：
    1. `SettingsView+Rules.swift`（当前 431 行）挂载 `LabelManagerSettingsCardView`；
    2. `LabelPickerPopover.swift`（当前 561 行）底部/头部增加紧凑「管理标签…」按钮。

### 非目标
- 不修改 `SidebarView*`、`MessageListView*`、`MessageDetailView*`、`ComposeWindowView*`、`Localizable.strings` 或 MCP server 代码。
- 不触发跨全库远端 IMAP/Gmail 标签同步风暴（本票聚焦本地原子标签整理；后续如有远端标签重命名需求可独立排期）。

## 3. 架构与关键文件
- Rust 协议与存储：
  - `crates/plume-protocol/src/params.rs`（当前 549 行）：新增 `LabelMergeParams`、`LabelReorderParams`。
  - `crates/plume-protocol/src/results.rs`（当前 181 行）：新增 `LabelMergeResult`。
  - `crates/plume-store/src/ops/labels_and_threads.rs`（当前 504 行）：新增事务函数 `merge_labels`、`reorder_labels`。
  - `crates/plume-store/src/store_productivity.rs`（当前 519 行）：新增 async 代理方法 `merge_labels`、`reorder_labels`。
  - `crates/plume-daemon/src/rpc/mod.rs`（当前 397 行）& `crates/plume-daemon/src/rpc/organization.rs`（当前 586 行）：注册并分发 `labels.merge`、`labels.reorder`。
  - `crates/plume-store/src/ops/tests/labels_and_threads.rs`（当前 612 行）：覆盖原子合并去重（同一封邮件同时含源+目标标签不报主键错误）、`delete_sources=false`、self-merge/缺失 ID 拒收、排序完整性（未包含标签顺延末尾）。
- Swift 客户端/模型/状态/视图：
  - `apple/Sources/PlumeClient/PlumeClient+LabelStudio.swift`
  - `apple/Sources/PlumeModels/LabelManagerModels.swift`
  - `apple/Sources/PlumeModels/LabelManagerL10n.swift`
  - `apple/Sources/PlumeApp/State/AppStore+LabelManager.swift`
  - `apple/Sources/PlumeApp/Views/LabelManagerStudioSheetView.swift`
  - `apple/Sources/PlumeApp/Views/LabelManagerSettingsCardView.swift`
  - `apple/Sources/PlumeApp/Views/LabelPickerPopover.swift`（小幅接线）
  - `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`（小幅接线）
  - `apple/Tests/PlumeModelsTests/LabelManagerTests.swift`

## 4. 验收标准与测试
- Rust 单测覆盖 `merge_labels` 与 `reorder_labels` 全部边界；`cargo clippy --workspace --all-targets -- -D warnings` 零警告。
- Swift 单测覆盖空标签/近似重复检测、占比计算、JSON 导入导出预演、demo 合并/排序语义及 EN/ZH-Hans 键 100% 对齐。
- `bash scripts/check-file-lines.sh` 全部文件满足生产 ≤ 800 行、测试 ≤ 1,000 行红线。
- Zero-Hijack UI 快检：`--demo --open-settings rules` 与 `--demo --view unified_inbox`（Light/Dark × EN/ZH-Hans）确认无截断、无重叠。
