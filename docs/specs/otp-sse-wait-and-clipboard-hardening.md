# OTP CLI HTTP SSE `--wait` 与 OS 剪贴板运行时加固规格

## 背景与目标
`cli-otp-wait-and-extract-01` 交付了 `plume otp` 的验证码过滤、裸码输出、剪贴板复制与 `--wait` 实时监听能力，但其运行时测试仅覆盖了 Unix socket 与 `MockClipboard`，HTTP SSE `--wait` 传输链路和 `run_clipboard_cmd` 原生子进程执行路径尚未有真实运行时测试覆盖。

本整理票在严格遵守 `#![forbid(unsafe_code)]` 与 800 行文件红线前提下，为上述两条关键运行时路径补齐确定性、零外部依赖的本地回环与子进程集成测试。

## 设计方案

### 1. `run_clipboard_cmd` 可测性暴露（最小改动）
- 在 `crates/plume-cli/src/otp_cmd.rs` 中将 `#[cfg(unix)] fn run_clipboard_cmd` 可见性调整为 `pub(crate) fn run_clipboard_cmd`（不增加额外行数，保持 `otp_cmd.rs` ≤ 760 行）。
- 保持 `SystemClipboard` 生产逻辑不变（不经过 shell，直接 `Command::new(bin)` 管道写入 stdin）。

### 2. HTTP SSE `--wait` 本地回环运行时测试（`crates/plume-cli/src/otp_cmd_tests.rs`）
使用 `tokio::net::TcpListener` 在 `127.0.0.1:0` 启动轻量异步 HTTP/1.1 Mock SSE 服务器，测试 `run_otp_with_deps` 走 `--url http://127.0.0.1:<port>` 的完整链路：
1. **正常流式命中 + Bearer Token + 分片传输**：
   - 校验请求路径为 `GET /events`、`Accept: text/event-stream` 以及 `--token-file` 注入的 `Authorization: Bearer <token>` 头；
   - 模拟 `data: {...}\n\n` 跨多次 TCP write 分片到达，先发送不匹配 `--service` 的 `otp_detected` 事件，再发送匹配的 `otp_detected` 事件；
   - 验证 `--wait --fresh-only --service github --raw --copy` 返回 `ExitCode::Ok`，stdout 仅输出裸验证码，且 `MockClipboard` 收到相同验证码。
2. **鉴权失败映射**：
   - Mock 服务器返回 `HTTP/1.1 401 Unauthorized` 与 `HTTP/1.1 403 Forbidden`，验证返回 `ExitCode::Auth`。
3. **服务端异常与提前断流映射**：
   - Mock 服务器返回 `HTTP/1.1 500 Internal Server Error` 或建立 `200 OK` 后未发送匹配事件即关闭连接（EOF），验证返回 `ExitCode::RemoteError`。
4. **超时控制**：
   - Mock 服务器保持 `200 OK` 长连接但不推送匹配事件，配合 `--timeout 1` 验证返回 `ExitCode::Timeout`。

### 3. OS 剪贴板子进程执行运行时测试（`#[cfg(unix)]`）
在 `crates/plume-cli/src/otp_cmd_tests.rs` 中直接调用 `run_clipboard_cmd`（不污染宿主机真实剪贴板）：
1. **成功管道写入**：调用 `/bin/cat`（或 `cat`），验证 stdin 写入并正常退出返回 `Ok(())`。
2. **非零退出并透传 stderr**：调用 `/bin/sh` 传 `["-c", "echo clipboard-denied >&2; exit 1"]`，验证 `Err` 包含 `clipboard-denied`。
3. **非零退出无 stderr**：调用 `/usr/bin/false`（或 `/bin/sh -c 'exit 2'`），验证 `Err` 包含退出状态信息。
4. **可执行文件缺失**：调用不存在的二进制名，验证 `Err` 包含 `failed to launch`。

## 验收标准
- `cargo clippy -p plume-cli --all-targets -- -D warnings` 通过。
- `cargo test -p plume-cli otp_cmd` 全部通过（含新增 HTTP SSE 与子进程剪贴板测试）。
- `bash scripts/check-file-lines.sh` 通过（`otp_cmd.rs` ≤ 800 行，`otp_cmd_tests.rs` ≤ 1,000 行）。
