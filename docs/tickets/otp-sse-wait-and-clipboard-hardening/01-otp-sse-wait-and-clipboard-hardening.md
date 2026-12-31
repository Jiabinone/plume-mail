# Ticket 01: `otp-sse-wait-and-clipboard-hardening-01`

## 目标
消化挂账 `[cli-otp-wait-and-extract-01]`：为 `plume otp --wait` 的 HTTP SSE 传输路径和 `run_clipboard_cmd` OS 剪贴板子进程执行补齐确定性运行时集成测试。

## 涉及文件（`owned_paths`）
- `crates/plume-cli/src/otp_cmd.rs`
- `crates/plume-cli/src/otp_cmd_tests.rs`
- `docs/specs/otp-sse-wait-and-clipboard-hardening.md`
- `docs/tickets/otp-sse-wait-and-clipboard-hardening/01-otp-sse-wait-and-clipboard-hardening.md`

## 实施步骤
1. 在 `crates/plume-cli/src/otp_cmd.rs` 中将 `#[cfg(unix)] fn run_clipboard_cmd` 调整为 `pub(crate) fn run_clipboard_cmd`（保持文件 ≤ 800 行，无新增 `unsafe`）。
2. 在 `crates/plume-cli/src/otp_cmd_tests.rs` 中新增基于 `tokio::net::TcpListener` 的本地 HTTP SSE Mock 服务辅助函数，覆盖以下场景：
   - `--url` + `--token-file` + `--wait --fresh-only --service ... --raw --copy`：校验 `GET /events`、`Accept: text/event-stream`、`Authorization: Bearer ...`，跨分片 TCP 帧解析、非匹配服务跳过与匹配事件命中；
   - HTTP 401/403 -> `ExitCode::Auth`；
   - HTTP 500 与 SSE 提前 EOF -> `ExitCode::RemoteError`；
   - SSE 空闲超时（`--timeout 1`）-> `ExitCode::Timeout`。
3. 在 `crates/plume-cli/src/otp_cmd_tests.rs` 中新增 `#[cfg(unix)]` 的 `run_clipboard_cmd` 运行时子进程测试：
   - stdin 正常写入并成功退出；
   - 非零退出带 stderr 错误透传；
   - 非零退出无 stderr 时的退出码报错；
   - 不存在可执行文件时的启动失败报错。

## 验证命令
```bash
cargo clippy -p plume-cli --all-targets -- -D warnings
cargo test -p plume-cli otp_cmd
bash scripts/check-file-lines.sh
```
