# Spec: `plume watch` 实时事件筛选、等待模式与本地命令钩子（Watch Filters & Hooks）

## 1. 背景与痛点
当前 `plume watch` 仅将 `events.subscribe` 推送的全部 NDJSON 事件原样打印到 `stdout`，存在三处明显短板：
1. **缺少过滤能力**：AI Agent、CI 脚本与开发者在监听验证码（OTP）或特定账单/告警邮件时，必须自行编写 `jq`/脚本解析海量无关事件；
2. **缺少等待退出原语**：无法通过单条命令阻塞等待首条命中事件并在超时后返回确定退出码（如 `plume watch --event otp_detected --once --timeout-secs 60 --json`）；
3. **缺少本地自动化触发与远程 SSE 实现**：`rpc_client.rs` 中远程 `--url` 模式的 `run_watch` 目前仍是打印 `curl` 提示的占位逻辑，且缺少事件命中后触发本地命令（`--exec`）的安全钩子机制。

## 2. 目标与范围
在 `crates/plume-cli/` 内完成端到端升级（严格遵守 `#![forbid(unsafe_code)]` 与零凭据暴露不变量）：
1. **CLI 参数扩展（`CliCommand::Watch`）**：
   - `--event <TYPE>`（可重复或逗号分隔）：按事件类型过滤（匹配 JSON 事件中的 `event` / `type` / `kind` 字段或顶层 enum key，大小写不敏感，如 `new_message`、`otp_detected`、`sync_status`、`outbox_updated`）；
   - `--account <ACCOUNT_ID>`：仅匹配指定 `account_id` 的事件；
   - `--from <SUBSTR>`：大小写不敏感匹配发件人地址/显示名（兼容 `from`、`sender`、`from_addr` 等嵌套/扁平字段）；
   - `--contains <TEXT>`：大小写不敏感匹配事件主题、摘要、验证码或序列化载荷文本；
   - `--once`：命中 1 条事件并完成输出/钩子后立即以退出码 `0` 退出（等价 `--limit 1`）；
   - `--limit <N>`：命中 `N` 条匹配事件后退出（`0` 视为用法错误 `ExitCode::Usage`）；
   - `--timeout-secs <SECS>`：在指定秒数内未凑满目标事件数则优雅退出，返回 `ExitCode::Timeout`（`124`）；
   - `--exec <COMMAND>`：每命中一条事件时通过 `sh -c <COMMAND>`（Unix）执行本地钩子，将原始 JSON 事件写入子进程 `stdin`，并注入只读非敏感环境变量 `PLUME_EVENT_TYPE`、`PLUME_EVENT_ACCOUNT`、`PLUME_EVENT_MESSAGE_ID`、`PLUME_EVENT_OTP`、`PLUME_EVENT_JSON`；
   - `--exec-timeout-secs <SECS>`（默认 `15`）：限制单次钩子执行时长，超时终止子进程并向 `stderr` 记录错误，不阻塞主事件循环；
   - `--quiet`：抑制 `stdout` 事件打印（常与 `--exec` 搭配使用）。
2. **统一本地 Unix Socket 与远程 HTTP SSE 事件流**：
   - 本地模式继续使用 `UnixStream` + `events.subscribe` + 有界行读取（`MAX_UNIX_RPC_RESPONSE_BYTES`）；
   - 远程 `--url`（含可选 `--token-file` Bearer 鉴权）真正消费 `<url>/events` SSE 流，解析 `data:` 帧并复用同一套过滤、计数、超时与 `--exec` 管线。
3. **安全与健壮性红线**：
   - 严禁读取或向子进程环境变量暴露任何邮箱密码、OAuth Token、Vault 密钥或 Bearer Token；
   - 子进程超时后主动 `kill().await` 并回收状态，防止僵尸进程；
   - 无法解析为 JSON 的异常帧安全跳过并在 `stderr` 提示，不崩溃。

## 3. 模块设计与文件红线
- 新增 `crates/plume-cli/src/watch.rs`（≤ 550 行）：封装 `WatchOptions`、`WatchMatcher`、`ExtractedEventMeta`、事件提取与过滤逻辑、Unix Socket / HTTP SSE 读取循环、`--exec` 有界超时执行器；
- 新增 `crates/plume-cli/src/watch_tests.rs`（≤ 450 行）：单元测试 + 本地模拟 Unix Socket 服务端与本地模拟 HTTP SSE 端到端测试；
- 最小修改 `crates/plume-cli/src/commands.rs`、`crates/plume-cli/src/lib.rs`、`crates/plume-cli/src/rpc_client.rs`，确保所有文件远低于 800 行红线。

## 4. 验收标准
- `cargo clippy -p plume-cli --all-targets -- -D warnings` 零警告；
- `cargo test -p plume-cli` 全部通过，覆盖：事件类型/账号/发件人/关键词过滤、`--once`/`--limit` 提前退出、`--timeout-secs` 返回退出码 `124`、`--exec` 收到完整 `stdin` JSON 与 `PLUME_EVENT_*` 环境变量及超时保护、远程 SSE `data:` 帧解析与 Bearer 鉴权；
- `bash scripts/check-file-lines.sh` 通过。
