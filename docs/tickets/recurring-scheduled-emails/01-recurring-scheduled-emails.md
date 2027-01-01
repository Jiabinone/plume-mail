# Ticket 01: 周期性定时发信引擎与排程工坊

## 目标
端到端交付本地优先的周期性定时发信能力（`recurring-scheduled-emails-01`），让用户在 Plume Mail 中创建、预览、暂停、手动触发和审计每周/双周/工作日/每月/月末自动发信任务，底层复用现有两阶段幂等 Outbox 队列。

## Owned Paths（严禁越界）
- `crates/plume-core/src/recurring.rs`（新建）
- `crates/plume-core/src/recurring_tests.rs`（新建）
- `crates/plume-core/src/lib.rs`（仅导出 `recurring`）
- `crates/plume-store/src/schema.rs`（幂等 v13 建表与索引）
- `crates/plume-store/src/store_recurring.rs`（新建）
- `crates/plume-store/src/ops/recurring.rs`（新建）
- `crates/plume-store/src/ops/mod.rs`（仅导出 `recurring`）
- `crates/plume-store/src/lib.rs`（仅添加 `mod store_recurring;`）
- `crates/plume-store/src/ops/tests/recurring.rs`（新建）
- `crates/plume-store/src/ops/tests/mod.rs`（仅注册 `mod recurring;`）
- `crates/plume-daemon/src/rpc/recurring.rs`（新建）
- `crates/plume-daemon/src/rpc/mod.rs`（仅注册 `recurring.*` 路由）
- `crates/plume-daemon/src/scheduler.rs`（在 `process_maintenance_tick` 挂载 `process_recurring_tick`）
- `crates/plume-daemon/src/demo/mod.rs`（种子化 3 条示例排程与 2 条运行记录）
- `apple/Sources/PlumeModels/RecurringEmailModels.swift`（新建）
- `apple/Sources/PlumeModels/RecurringEmailL10n.swift`（新建）
- `apple/Sources/PlumeClient/PlumeClient+Recurring.swift`（新建）
- `apple/Sources/PlumeApp/Views/RecurringEmailsStudioSheetView.swift`（新建）
- `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift`（仅在 `MeetingsAgendaSidebarRow` 下挂载 1 行 `RecurringEmailsSidebarRow`）
- `apple/Tests/PlumeModelsTests/RecurringEmailTests.swift`（新建）

## 实现要点
1. 严格遵循 `#![forbid(unsafe_code)]`，`plume-core/src/recurring.rs` 使用零依赖公历算法（`days_from_civil` / `civil_from_days`），不修改 `Cargo.toml`。
2. `crates/plume-store/src/lib.rs` 现 734 行，仅增加 1 行 `mod store_recurring;`；`SidebarView+Sections.swift` 现 671 行，仅增加 1 行挂载，确保全部生产文件 ≤ 800 行。
3. `scheduler.rs` 在 `demo_mode` 下跳过自动后台派发，防止演示数据持续入队；`run_now` 允许用户在演示模式手动验证触发并刷新列表。
4. `claim_due_recurring_schedules` 必须在 SQLite 事务内原子推进 `next_run_ts` 与 `run_count`，防止并发重入重复发信；每期使用确定性 `idempotency_key = "recurring:<id>:<scheduled_for_ts>"`。
5. `RecurringEmailsStudioSheetView` 遵循 `PlumePalette`、`accessibilityReduceMotion` 与 Light/Dark 双模式适配；`RecurringEmailL10n` 保证 EN / ZH-Hans 100% 键与占位符对齐。

## 验证命令
- `cargo clippy -p plume-core -p plume-store -p plume-daemon --all-targets -- -D warnings`
- `cargo test -p plume-core recurring && cargo test -p plume-store recurring && cargo test -p plume-daemon`
- `swift test --package-path apple --disable-xctest --filter RecurringEmailTests`
- `bash scripts/check-file-lines.sh`
