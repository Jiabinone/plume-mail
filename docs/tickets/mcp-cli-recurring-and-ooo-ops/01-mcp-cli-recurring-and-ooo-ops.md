# Ticket: mcp-cli-recurring-and-ooo-ops-01

- **Spec**: `docs/specs/mcp-cli-recurring-and-ooo-ops.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **Owned Paths**:
  - `crates/plume-cli/src/scheduling_cmd.rs` (new)
  - `crates/plume-cli/src/scheduling_cmd_tests.rs` (new)
  - `crates/plume-cli/src/commands.rs` (minimal hookup <= 15 lines; current 771 lines, must stay <= 800)
  - `crates/plume-cli/src/lib.rs` (minimal hookup)
  - `crates/plume-cli/src/mcp/scheduling_ops.rs` (new)
  - `crates/plume-cli/src/mcp/scheduling_ops_tests.rs` (new)
  - `crates/plume-cli/src/mcp/automation_ops.rs` (chain delegation to `scheduling_ops`)
  - `crates/plume-cli/src/mcp/mod.rs` (module declaration)

## 任务清单
1. 新建 `crates/plume-cli/src/mcp/scheduling_ops.rs`：
   - 定义 `scheduling_ops_tool_tier`、`scheduling_ops_tools(config)`、`scheduling_ops_resources()`、`call_scheduling_ops_tool`、`read_scheduling_ops_resource`。
   - 严格三层权限：
     - ReadOnly (7): `plume_list_recurring`, `plume_list_recurring_runs`, `plume_preview_recurring`, `plume_list_ooo`, `plume_get_ooo`, `plume_preview_ooo`, `plume_list_ooo_log`.
     - Triage (4): `plume_set_recurring_paused`, `plume_delete_recurring`, `plume_set_ooo`, `plume_clear_ooo_log`.
     - Send (2): `plume_upsert_recurring`, `plume_run_recurring_now`.
   - 暴露只读资源 `plume://automation/recurring` 与 `plume://accounts/ooo`。
   - 严格校验参数（非空 ID、JSON 对象、limit/count 边界钳制）并与 `crates/plume-daemon/src/rpc/{recurring,ooo}.rs` 请求结构完全一致。
2. 在 `crates/plume-cli/src/mcp/mod.rs` 注册 `pub mod scheduling_ops;` 与 `#[cfg(test)] mod scheduling_ops_tests;`。
3. 在 `crates/plume-cli/src/mcp/automation_ops.rs` 链式转发 `scheduling_ops_*`（严禁修改 `crates/plume-cli/src/mcp/tools.rs`）。
4. 新建 `crates/plume-cli/src/scheduling_cmd.rs`：
   - 定义 `RecurringCommandArgs` / `RecurringAction`（`list`/`upsert`/`delete`/`pause`/`resume`/`runs`/`preview`/`run-now`）与 `OooCommandArgs` / `OooAction`（`list`/`get`/`set`/`preview`/`log`/`clear-log`）。
   - 对 `delete`、`run-now`、`clear-log` 强制 `--yes` 确认护栏；对 `--file` 执行安全读取与 JSON 对象校验。
   - 支持 `--json` 与简洁人类可读格式化输出。
5. 在 `crates/plume-cli/src/commands.rs`（≤ 15 行增量，确保 ≤ 800 行）引入 `CliCommand::Recurring(RecurringCommandArgs)` 与 `CliCommand::Ooo(OooCommandArgs)`，在 `crates/plume-cli/src/lib.rs` 接入分发。
6. 编写单测 `crates/plume-cli/src/mcp/scheduling_ops_tests.rs` 与 `crates/plume-cli/src/scheduling_cmd_tests.rs`（覆盖权限矩阵、RPC 参数、边界拒绝、`--yes` 守卫、CLI 解析与可读输出）。

## 验收命令
- `cargo test -p plume-cli scheduling`
- `cargo clippy -p plume-cli --all-targets -- -D warnings`
- `bash scripts/check-file-lines.sh`
