# Spec: MCP 3.6 与 CLI 邮箱卫生、重复清理、缓存维护及发件箱恢复控制面 (`mcp-cli-hygiene-and-outbox-ops`)

## 1. 背景与产品价值
`plume-daemon` 已上线并完整实现 10 个高价值运维与恢复 JSON-RPC 接口，但当前 `plume-cli` 与 `plume mcp` 对其覆盖为 **0**：
- 存储与去重：`storage.space_hogs`、`storage.evict_message_cache`、`storage.scan_duplicates`、`storage.cleanup_duplicates`、`storage.prune_cache`、`storage.vacuum`
- 静音会话治理：`threads.list_muted`
- 失败发件箱诊断与恢复：`outbox.get_request`、`outbox.retry`、`outbox.discard`

本工单遵循近期 `ebe0811`（`scheduling_ops.rs` + `scheduling_cmd.rs`）的模块化架构，一次性打通这 10 个存量 RPC 的 MCP 3.6 分级工具、2 个新只读资源以及 `plume storage` / `plume outbox` / `plume muted` CLI 子命令，让 AI Agent 与脚本运维具备完整的邮箱瘦身、安全去重与失败发件箱恢复闭环。

## 2. 安全分级与接口矩阵
### 2.1 MCP 3.6 新增 10 工具（通过 `automation_ops.rs` 委托 `hygiene_ops.rs`，零改动 776 行的 `mcp/tools.rs`）
| MCP Tool | 权限等级 (`ToolTier`) | 对应 Daemon RPC | 关键护栏 |
| --- | --- | --- | --- |
| `plume_storage_space_hogs` | `ReadOnly` | `storage.space_hogs` | `limit` 钳制 `1..=100` |
| `plume_scan_duplicates` | `ReadOnly` | `storage.scan_duplicates` | `limit` 钳制 `1..=200` |
| `plume_list_muted_threads` | `ReadOnly` | `threads.list_muted` | 零参数只读 |
| `plume_get_outbox_request` | `ReadOnly` | `outbox.get_request` | 必须传入非空 `outbox_id`，仅返回元数据/请求结构（零凭据） |
| `plume_evict_message_cache` | `Triage` (`--allow-triage`) | `storage.evict_message_cache` | 强制非空 `message_ids`（保留元数据） |
| `plume_cleanup_duplicates` | `Triage` (`--allow-triage`) | `storage.cleanup_duplicates` | 强制非空 `message_ids` |
| `plume_prune_cache` | `Triage` (`--allow-triage`) | `storage.prune_cache` | 透传 `older_than_days` 与 `prune_attachments` |
| `plume_vacuum_storage` | `Triage` (`--allow-triage`) | `storage.vacuum` | 执行 SQLite `VACUUM` |
| `plume_discard_outbox` | `Triage` (`--allow-triage`) | `outbox.discard` | 丢弃失败/取消项，必须非空 `outbox_id` |
| `plume_retry_outbox` | **`Send` (`--allow-send`)** | `outbox.retry` | **会触发真实发信投递，严格归入 `Send` 最高权限级！** |

### 2.2 MCP 新增 2 只读资源
- `plume://storage/duplicates` → 调用 `storage.scan_duplicates`
- `plume://threads/muted` → 调用 `threads.list_muted`

### 2.3 CLI 子命令（`hygiene_cmd.rs`）
- `plume storage hogs [--account <id>] [--limit <n>]`
- `plume storage evict <message_ids...> --yes`（缺少 `--yes` 返回错误提示安全防护，支持 `--dry-run` 预览）
- `plume storage duplicates scan [--account <id>] [--limit <n>]`
- `plume storage duplicates cleanup <message_ids...> [--dry-run] [--yes]`
- `plume storage prune [--older-than-days <d>] [--no-attachments]`
- `plume storage vacuum`
- `plume outbox inspect <outbox_id>`
- `plume outbox retry <outbox_id>`
- `plume outbox discard <outbox_id> --yes`
- `plume muted`
- 全部完整支持 `--json` 机器可读输出与清晰人类可读表格/摘要。

## 3. 行数红线与架构约束
- 严格遵守 `#![forbid(unsafe_code)]` 与零生产 `.unwrap()` / `.panic!`。
- `crates/plume-cli/src/commands.rs` 当前 778 行：仅追加 3 个轻量 `CliCommand` 枚举变体（`Storage(StorageCommandArgs)`、`Outbox(OutboxCommandArgs)`、`Muted`）与 `unreachable!()` 分支匹配（总行数 ≤ 795 行）。
- `crates/plume-cli/src/mcp/tools.rs`（776 行）**完全不修改**，全部通过 `automation_ops.rs`（355 行）复用 `scheduling_ops.rs` 同款委托模式接入。
- 同步最小更新 `crates/plume-cli/src/mcp/tests.rs` 全局工具数量断言：`ReadOnly 36 -> 40`、`Triage 57 -> 66`、`Send 60 -> 61`（注：Wait — `triage` 包含 ReadOnly+Triage = `40 + 26 = 66`；`full` 包含全部 = `66 + 4` = `70`，实际以 `ro + 4 = 40`, `triage + 9 = 66`, `full + 10 = 70` 为准）。

## 4. 验证标准
- `hygiene_ops_tests.rs`：覆盖 10 个工具的 `ToolTier` 精确权限门禁（验证默认只读拒绝 `Triage`/`Send`，`--allow-triage` 仍拒绝 `plume_retry_outbox`）、参数校验、MockRpcBackend 路由与 2 个新资源读取。
- `hygiene_cmd_tests.rs`：覆盖 clap 解析、本地 Unix Socket 模拟服务端全链路 RPC、JSON 与人类可读输出格式、`--dry-run` / `--yes` 安全防护。
- `cargo clippy -p plume-cli --all-targets -- -D warnings && cargo test -p plume-cli` 与 `bash scripts/check-file-lines.sh` 全绿。