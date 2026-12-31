# Ticket: cli-workflow-and-insights-commands-01

## 目标
实现 `docs/specs/cli-workflow-and-insights-commands.md` 中定义的 `plume thread`、`plume labels`、`plume rules` 与 `plume insights` 四组原生 CLI 子命令。

## Owned Paths
- `crates/plume-cli/src/workflow_cmds.rs` (new)
- `crates/plume-cli/src/workflow_cmds_tests.rs` (new)
- `crates/plume-cli/src/commands.rs` (edit)
- `crates/plume-cli/src/lib.rs` (edit)

## 实现步骤
1. **核对 RPC 参数与返回结构（只读参考）**：
   - 检查 `crates/plume-protocol/src/params.rs`、`crates/plume-protocol/src/insights.rs`、`crates/plume-daemon/src/rpc/organization.rs`、`crates/plume-daemon/src/rpc/rules.rs`、`crates/plume-daemon/src/rpc/messages.rs` 中 `messages.thread`、`labels.*`、`messages.set_labels`、`rules.list`/`rules.run`、`inbox.insights` 的精确 JSON 字段名，确保请求 payload 与响应解析 100% 对齐。
2. **新建 `crates/plume-cli/src/workflow_cmds.rs`**：
   - 定义 `LabelsAction`（`List`, `Create`, `Delete`, `Set`）与 `RulesAction`（`List`, `Run`）两个 `#[derive(Debug, Subcommand)]` 枚举；
   - 实现 `run_thread`、`run_labels`、`run_rules`、`run_insights` 异步执行函数（复用 `RpcClient` 发送 JSON-RPC 请求）；
   - 实现清晰、稳定、无 panic 的人类可读 formatter 函数（独立纯函数，方便单元测试直接断言）及 `--json` 透传分支；
   - 对 `--days` 做合法范围校验（如 1..=365，默认 30），对 `--clear` 与 `--label` 组合做清晰参数校验。
3. **注册路由（`commands.rs` 与 `lib.rs`）**：
   - 在 `commands.rs` 的 `CliCommand` 中添加 `Thread`、`Labels`、`Rules`、`Insights` 4 个变体（保持简洁以控制 `commands.rs` 行数远低于 800 行）；
   - 在 `lib.rs` 中声明 `mod workflow_cmds;`（以及 `#[cfg(test)] mod workflow_cmds_tests;`），并在主分发 `match` 中将 4 个变体路由至 `workflow_cmds`。
4. **单元测试与端到端 Mock RPC 测试（`crates/plume-cli/src/workflow_cmds_tests.rs`）**：
   - 测试 4 组子命令及各类标志（`--json`、`--days`、`--account`、`--clear`、`--rule-id`）的 `CliArgs::try_parse_from` 解析；
   - 启动本地临时 Unix Socket mock RPC server，端到端验证 `thread`、`labels list/create/set/delete`、`rules list/run`、`insights` 的请求方法、参数 payload、人类可读输出与 `--json` 输出；
   - 测试空列表、错误响应与非法参数路径。

## 验证要求
- 编译与 lint：`cargo clippy -p plume-cli --all-targets -- -D warnings`；
- 单元测试：`cargo test -p plume-cli`；
- 行数红线：`bash scripts/check-file-lines.sh` 全部通过。
