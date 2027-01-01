# Ticket: mcp-cli-hygiene-and-outbox-ops-01

## 标题
MCP 3.6 与 CLI 邮箱卫生、重复清理、缓存维护及发件箱恢复控制面

## 规格引用
- `docs/specs/mcp-cli-hygiene-and-outbox-ops.md`

## Owned Paths（严禁越界）
- `crates/plume-cli/src/hygiene_cmd.rs`（新建）
- `crates/plume-cli/src/hygiene_cmd_tests.rs`（新建）
- `crates/plume-cli/src/mcp/hygiene_ops.rs`（新建）
- `crates/plume-cli/src/mcp/hygiene_ops_tests.rs`（新建）
- `crates/plume-cli/src/commands.rs`（最小追加 ≤ 16 行，确保 ≤ 800 行）
- `crates/plume-cli/src/lib.rs`（最小分发接线）
- `crates/plume-cli/src/mcp/mod.rs`（导出 `hygiene_ops` 与测试模块）
- `crates/plume-cli/src/mcp/automation_ops.rs`（委托 `hygiene_ops` 工具与资源，不触碰 `mcp/tools.rs`）
- `crates/plume-cli/src/mcp/tests.rs`（最小更新工具数量与资源断言：ro 36->40、triage 57->66、full 60->70）

## 实现步骤
1. 参考 `crates/plume-cli/src/mcp/scheduling_ops.rs` 创建 `crates/plume-cli/src/mcp/hygiene_ops.rs`：注册 10 个 MCP 工具（严格 `ReadOnly`/`Triage`/`Send` 分级，`plume_retry_outbox` 必须为 `ToolTier::Send`）、2 个资源（`plume://storage/duplicates`、`plume://threads/muted`）、参数校验及 RPC 分发。
2. 在 `mcp/automation_ops.rs` 与 `mcp/mod.rs` 完成委托接线（保持 `mcp/tools.rs` 零修改）。
3. 参考 `crates/plume-cli/src/scheduling_cmd.rs` 创建 `crates/plume-cli/src/hygiene_cmd.rs`，实现 `plume storage`（`hogs` / `evict` / `duplicates scan` / `duplicates cleanup` / `prune` / `vacuum`）、`plume outbox`（`inspect` / `retry` / `discard`）、`plume muted`，包含 `--json` 支持与 `--dry-run` / `--yes` 防误删护栏。
4. 在 `commands.rs`（保持总行数 ≤ 800）与 `lib.rs` 接线新子命令。
5. 编写 `hygiene_ops_tests.rs` 与 `hygiene_cmd_tests.rs`（使用 MockRpcBackend 与本地 Unix Socket 模拟 daemon），并同步更新 `mcp/tests.rs` 断言。

## 验收检查
- [ ] `bash scripts/check-file-lines.sh` 通过（`commands.rs` ≤ 800，全部新文件 ≤ 800 / 测试 ≤ 1000）
- [ ] `cargo clippy -p plume-cli --all-targets -- -D warnings` 零告警
- [ ] `cargo test -p plume-cli` 全部通过
- [ ] `plume_retry_outbox` 在默认只读及 `--allow-triage` 下均被拒绝，仅在 `--allow-send` 下暴露可执行
- [ ] 严格 `#![forbid(unsafe_code)]`，无生产 `.unwrap()` / `.panic!`