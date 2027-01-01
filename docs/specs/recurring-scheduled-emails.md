# Spec: 周期性定时发信引擎与排程工坊（Recurring Scheduled Emails & Cadence Studio）

## 1. 背景与产品价值
重度邮件用户（创始人、管理者、工程负责人、财务与自由职业者）经常需要按固定周期发送重复邮件（如每周一团队站会同步、每月账单/报销提醒、双周迭代评审、季度复盘）。目前 Plume Mail 仅支持单次 `Scheduled` 定时发送；得益于本地常驻的 Rust `plume-daemon` 与两阶段幂等 Outbox 引擎，原生支持周期性定时发信无需依赖任何云端付费扩展。

## 2. 核心设计
### 2.1 Rust 领域模型与确定性时间计算（`crates/plume-core/src/recurring.rs`）
- 严守 `#![forbid(unsafe_code)]`，**不引入任何新 Cargo 依赖**（使用 Howard Hinnant `days_from_civil` / `civil_from_days` 纯公历算法完成 UTC 偏移时区下的闰年、月末与星期换算）。
- `RecurrenceCadence`：`Daily`、`Weekdays`、`Weekly`、`Biweekly`、`Monthly`、`LastDayOfMonth`。
- `RecurringSchedule`：
  - `id: String`（空时自动生成 UUID/确定性 ID）
  - `account_id: AccountId`
  - `title: String`（便于管理的排程名称，≤ 120 字符）
  - `to: Vec<EmailAddress>`、`cc: Vec<EmailAddress>`、`bcc: Vec<EmailAddress>`
  - `subject: String`、`text_body: String`
  - `cadence: RecurrenceCadence`
  - `hour: u8`（0..=23）、`minute: u8`（0..=59）、`tz_offset_minutes: i32`（-720..=840）
  - `weekday: Option<u8>`（1=Mon..=7=Sun，用于 `Weekly`/`Biweekly`）
  - `day_of_month: Option<u8>`（1..=31，月末自动钳位至当月最后一天，用于 `Monthly`）
  - `enabled: bool`
  - `next_run_ts: Option<i64>`
  - `end_at_ts: Option<i64>`、`max_runs: Option<u32>`、`run_count: u32`
  - `last_run_ts: Option<i64>`、`last_outbox_id: Option<String>`
  - `created_at_ts: i64`、`updated_at_ts: i64`
- `RecurringRunEntry`：`id`、`schedule_id`、`scheduled_for_ts`、`outbox_id`、`status`（`enqueued` / `manual` / `skipped`）、`created_at_ts`。
- 关键纯函数：
  - `validate_recurring_schedule(&RecurringSchedule) -> Result<()>`（校验收件人非空、标题/主题上限、时间范围、时区偏移范围）。
  - `compute_next_run_ts(schedule: &RecurringSchedule, after_ts: i64) -> Option<i64>`（若超出 `end_at_ts` 或达到 `max_runs` 返回 `None`；严格返回 `> after_ts` 的下次时间戳）。
  - `preview_next_runs(schedule: &RecurringSchedule, from_ts: i64, count: usize) -> Vec<i64>`（最多 10 条预览时间）。
  - `build_occurrence_idempotency_key(schedule_id: &str, scheduled_for_ts: i64) -> String`（格式 `recurring:<schedule_id>:<scheduled_for_ts>`，保证两阶段 Outbox 绝对幂等、绝不重复发送）。

### 2.2 SQLite Schema v13 与存储层（`plume-store`）
- `schema.rs` 幂等升级至 `schema_version = 13`，新增表：
  - `recurring_schedules`（按 `enabled, next_run_ts` 建索引，外键 `account_id` 级联删除）
  - `recurring_runs`（外键 `schedule_id` 级联删除，按 `schedule_id, created_at_ts DESC` 建索引）
- 新建 `crates/plume-store/src/ops/recurring.rs` 与 `crates/plume-store/src/store_recurring.rs`（仿照 `ops/ooo.rs` 与 `store_ooo.rs`），提供：
  - `list_recurring_schedules`、`get_recurring_schedule`、`upsert_recurring_schedule`、`delete_recurring_schedule`、`set_recurring_paused`
  - `claim_due_recurring_schedules(now_ts, limit)`（事务内原子更新 `run_count`、`last_run_ts`、`next_run_ts`，达上限自动 `enabled = 0`，避免重复触发）
  - `record_recurring_run`、`list_recurring_runs(schedule_id, limit)`

### 2.3 Daemon RPC、调度器与 Demo 种子（`plume-daemon`）
- 新建 `crates/plume-daemon/src/rpc/recurring.rs` 并在 `rpc/mod.rs` 注册最小路由：
  - `recurring.list` / `recurring.upsert` / `recurring.delete` / `recurring.set_paused` / `recurring.list_runs` / `recurring.preview` / `recurring.run_now`
- 在 `scheduler.rs` 的 `process_maintenance_tick`（15s 周期）挂载 `process_recurring_tick(state)`：
  - `state.config.demo_mode` 下跳过自动后台触发（仅保留手动 `run_now` 体验，防止演示期间无限入队）；
  - 对到期排程通过 `enqueue_outbox`（`undo_window_secs: Some(0)`，使用确定性 `idempotency_key`）入队，并写入 `recurring_runs` 与推送 `DaemonEvent::OutboxUpdated`。
- 在 `demo/mod.rs` 种子化 3 条逼真的示例排程（启用中的「每周工程站会同步」、「每月账单催收提醒」及暂停中的「季度复盘材料征集」）与 2 条历史执行记录。

### 2.4 SwiftUI 原生工坊（`PlumeModels` / `PlumeClient` / `PlumeApp`）
- `RecurringEmailModels.swift`：`Codable`/`Sendable` 模型与格式化辅助。
- `RecurringEmailL10n.swift`：100% EN / ZH-Hans 键值与占位符对齐（独立字典，不碰 `Localizable.strings`）。
- `PlumeClient+Recurring.swift`：封装全部 7 个 RPC 方法。
- `RecurringEmailsStudioSheetView.swift`：Atelier 风格双栏工坊弹窗（780×560，左侧排程列表含启用/暂停状态与下次发送倒计时，右侧编辑表单支持周期选择器、星期/日期、时分与时区偏移、结束日期/最大次数、实时「未来 5 次发送预览」、暂停/启用开关、立即发送一次、删除与历史投递日志），并在顶部提供 `RecurringEmailsSidebarRow`（严格仿照 `MeetingsAgendaSidebarRow` 挂在 `SidebarView+Sections.swift` 中）。

## 3. 非目标（Out of Scope）
- 暂不引入完整 RFC 5545 `RRULE` 解析或服务端 Cron 同步。
- 暂不修改 `ComposeWindowView*` 或 `CommandPaletteView*`（避免与在途单票冲突）。
- 暂不在本票扩展 MCP 工具。

## 4. 验收标准
- Rust：`recurring` 纯函数与 store 单元测试覆盖全部 6 种周期、闰年 2 月 29 日、31 日月末钳位、跨时区偏移、`max_runs`/`end_at_ts` 自动停止、原子防重 claim、幂等键与级联删除；相关 crate `cargo clippy --all-targets -- -D warnings` 零警告。
- Swift：`RecurringEmailTests` 验证 JSON 编解码、参数校验及 100% EN/ZH 键对称；`PlumeApp` 编译通过。
- 所有新增/修改文件严格符合行数红线（生产 ≤ 800 行、测试 ≤ 1,000 行）。
