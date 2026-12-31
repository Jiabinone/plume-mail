# Ticket: `cli-watch-filters-and-hooks-01`

- **Spec**: `docs/specs/cli-watch-filters-and-hooks.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **Owned Paths**:
  - `crates/plume-cli/src/watch.rs`
  - `crates/plume-cli/src/watch_tests.rs`
  - `crates/plume-cli/src/commands.rs`
  - `crates/plume-cli/src/lib.rs`
  - `crates/plume-cli/src/rpc_client.rs`

## 实施清单
1. **`crates/plume-cli/src/commands.rs`**：
   - 在 `ExitCode` 新增 `Timeout = 124`。
   - 将 `CliCommand::Watch` 扩展为结构体变体，新增参数：`event: Vec<String>`、`account: Option<String>`、`from: Option<String>`、`contains: Option<String>`、`once: bool`、`limit: Option<usize>`、`timeout_secs: Option<u64>`、`exec: Option<String>`、`exec_timeout_secs: u64`（默认 `15`）、`quiet: bool`。
   - 保持无参数 `plume watch` 向后兼容。
2. **`crates/plume-cli/src/rpc_client.rs`**：
   - 将 `default_socket_path`、`BoundedLine`、`read_bounded_line`、`MAX_UNIX_RPC_RESPONSE_BYTES` 调整为 `pub(crate)` 供 `watch.rs` 复用，保留现有 `run_unix_watch_with_limit` 兼容已有测试或平滑委托。
3. **`crates/plume-cli/src/watch.rs`（新建）**：
   - 定义 `WatchOptions` 与 `WatchMatcher`，支持逗号拆分与大小写不敏感事件类型匹配、账号匹配、发件人匹配（支持嵌套 `from.address`/`from.name` 与扁平 `sender`/`from`）、关键词匹配。
   - 提取 `EventMeta`（`event_type`、`account_id`、`message_id`、`otp_code`）供过滤与 `--exec` 环境变量注入。
   - 实现统一事件流消费管线：支持 Unix Socket (`events.subscribe`) 与远程 HTTP SSE (`GET <url>/events` + 可选 Bearer Token，`data:` 帧拼装与空行分发)。
   - 支持 `--once` / `--limit` 命中计数与整体 `--timeout-secs` 超时控制（超时返回 `ExitCode::Timeout as i32`）。
   - 实现 `run_exec_hook`：使用 `tokio::process::Command` 执行命令，写入事件 JSON 到 `stdin`，设置 `PLUME_EVENT_TYPE` / `PLUME_EVENT_ACCOUNT` / `PLUME_EVENT_MESSAGE_ID` / `PLUME_EVENT_OTP` / `PLUME_EVENT_JSON`，强制 `exec_timeout_secs` 超时并 `kill().await` 清理。
4. **`crates/plume-cli/src/lib.rs`**：
   - 声明 `pub mod watch;`（以及 `#[cfg(test)] mod watch_tests;`），将 `CliCommand::Watch { .. }` 路由至 `watch::run_watch`。
5. **`crates/plume-cli/src/watch_tests.rs`（新建）**：
   - 覆盖 `WatchMatcher` 各类事件结构与过滤组合；
   - 使用本地临时 `UnixListener` 验证 `--event`、`--once`、`--limit`、`--timeout-secs`（断言返回 `124`）以及 `--exec` 接收 `stdin` 与 `PLUME_EVENT_*` 环境变量；
   - 验证 SSE `data:` 帧解析器（单行/多行/注释行/心跳行）及非法参数（`--limit 0`）返回 `ExitCode::Usage`。

## 验证命令
```bash
cargo clippy -p plume-cli --all-targets -- -D warnings && cargo test -p plume-cli && bash scripts/check-file-lines.sh
```
