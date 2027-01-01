# Spec: MCP 3.5 与 CLI 周期定时发信及假期自动回复控制面 (`mcp-cli-recurring-and-ooo-ops`)

## 1. 背景与产品价值
Plume Mail 已在 Rust 守护进程与 SQLite 中上线两大后台自动化能力：
- **周期性定时发信**（7 个既有 RPC：`recurring.list`、`recurring.upsert`、`recurring.delete`、`recurring.set_paused`、`recurring.list_runs`、`recurring.preview`、`recurring.run_now`）；
- **按账号假期自动回复与冷却日志治理**（6 个既有 RPC：`accounts.list_ooo`、`accounts.get_ooo`、`accounts.set_ooo`、`accounts.preview_ooo`、`accounts.list_ooo_log`、`accounts.clear_ooo_log`）。

然而目前 `plume-cli` 与 `plume mcp` 均无任何入口可查询或操控这 13 个 RPC，削弱了 Plume Mail 的核心差异化护城河——**AI Agent 优先自动化（零凭据暴露 + 严格权限分级 + `--json` 契约）**。本规格书在 **仅改动 `crates/plume-cli/`**、不触碰 daemon/store/Swift 的前提下补齐完整 CLI 与 MCP 3.5 控制面。

## 2. 硬性边界与安全设计
- 严格遵守 `#![forbid(unsafe_code)]` 与文件行数红线（生产 `.rs` ≤ 800 行，测试 `.rs` ≤ 1,000 行）。
- **严禁扩大 `crates/plume-cli/src/mcp/tools.rs`（当前 776 行）**：通过 `crates/plume-cli/src/mcp/automation_ops.rs`（当前 348 行）链式委托到新模块 `scheduling_ops.rs`。
- `crates/plume-cli/src/commands.rs`（当前 771 行）仅做极简接线（≤ 15 行增量，引入 `scheduling_cmd::{RecurringCommandArgs, OooCommandArgs}`）。
- **严格三层权限门禁（`ToolTier`）**：
  - **ReadOnly（默认可见）**：
    - `plume_list_recurring` (`recurring.list`)
    - `plume_list_recurring_runs` (`recurring.list_runs`)
    - `plume_preview_recurring` (`recurring.preview`)
    - `plume_list_ooo` (`accounts.list_ooo`)
    - `plume_get_ooo` (`accounts.get_ooo`)
    - `plume_preview_ooo` (`accounts.preview_ooo`)
    - `plume_list_ooo_log` (`accounts.list_ooo_log`)
  - **Triage（需 `--allow-triage`）**：
    - `plume_set_recurring_paused` (`recurring.set_paused`)
    - `plume_delete_recurring` (`recurring.delete`)
    - `plume_set_ooo` (`accounts.set_ooo`)
    - `plume_clear_ooo_log` (`accounts.clear_ooo_log`)
  - **Send（需 `--allow-send`，防止 Agent 在仅授予分拣权限时触发真实外发）**：
    - `plume_upsert_recurring` (`recurring.upsert`)
    - `plume_run_recurring_now` (`recurring.run_now`)
- **新增 2 个只读 MCP 资源**：
  - `plume://automation/recurring` → 调用 `recurring.list`
  - `plume://accounts/ooo` → 调用 `accounts.list_ooo`

## 3. CLI 接口设计（`crates/plume-cli/src/scheduling_cmd.rs`）
支持 `--json` 原始 RPC JSON 输出与简洁可读表格/文本输出：

```bash
# 周期性定时发信
plume [--json] recurring list [--account <ACCOUNT_ID>]
plume [--json] recurring upsert --file <SCHEDULE_JSON_PATH>
plume [--json] recurring delete <ID> [--yes]
plume [--json] recurring pause <ID>
plume [--json] recurring resume <ID>
plume [--json] recurring runs <SCHEDULE_ID> [--limit <1..=200>]
plume [--json] recurring preview --file <SCHEDULE_JSON_PATH> [--count <1..=20>] [--from-ts <EPOCH>]
plume [--json] recurring run-now <ID> [--yes]

# 假期自动回复与冷却日志
plume [--json] ooo list
plume [--json] ooo get <ACCOUNT_ID>
plume [--json] ooo set --file <CONFIG_JSON_PATH>
plume [--json] ooo preview <ACCOUNT_ID> [--file <CONFIG_JSON_PATH>] [--limit <1..=100>]
plume [--json] ooo log <ACCOUNT_ID> [--limit <1..=200>]
plume [--json] ooo clear-log <ACCOUNT_ID> [--sender <EMAIL>] [--yes]
```

### 输入校验与防误操作护栏
- 破坏性/外发 CLI 动作（`recurring delete`、`recurring run-now`、`ooo clear-log`）在非 `--yes` 模式下直接返回 `ExitCode::Usage` 提示确认（`--json` 输出结构化错误 JSON）。
- `--file` 读取 `RecurringSchedule` / `OutOfOfficeConfig` JSON 时校验文件可读且为 JSON 对象，拒绝空字符串 ID 与越界 `limit` / `count`。
- MCP 参数校验：校验必填非空字符串（`id`/`schedule_id`/`account_id`）、`limit` 上下界钳制（默认 50，最大 200）、`preview` 的 `count` 上下界（默认 5，最大 20）、`schedule`/`config` 必须为 JSON 对象；`recurring.upsert` 支持 `{"schedule": ...}` 包装体（与 daemon `UpsertRecurringParams` 兼容）。

## 4. 非目标（Non-Goals）
- 不修改 `crates/plume-daemon/`、`crates/plume-store/`、`crates/plume-core/` 或任何 Swift 文件；
- 不新增独立提示词模板或修改 `mcp/tools.rs`。

## 5. 测试与验收标准
- `crates/plume-cli/src/mcp/scheduling_ops_tests.rs` 覆盖：
  - 仅 ReadOnly / 开启 `--allow-triage` / 开启 `--allow-send` 三种配置下 13 个工具可见性与 `tool_tier` 精确匹配；
  - 权限不足时返回拒绝错误且不调用后端 RPC；
  - 全部 13 个工具的精确 RPC 方法名与参数载荷、边界值校验（空 ID、非对象 schedule/config、越界 limit/count）；
  - 2 个新 MCP 资源 URI 读取与未知 URI 返回 `None`。
- `crates/plume-cli/src/scheduling_cmd_tests.rs` 覆盖：
  - `clap` 子命令解析（全部 `recurring` / `ooo` 分支）；
  - `--yes` 安全守卫触发与放行；
  - `--file` JSON 读取与无效 JSON 拦截；
  - 人类可读输出格式化器（空列表、正常列表、运行日志与冷却日志）。
- `cargo test -p plume-cli` 定向通过、`cargo clippy -p plume-cli --all-targets -- -D warnings` 零警告、`bash scripts/check-file-lines.sh` 全绿。
