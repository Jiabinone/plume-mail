# Ticket: `cli-doctor-watch-hardening-01`

## 目标
消化 `CLOSING_CLEANUP_QUEUE` 中关于 `plume doctor` 模块化/远端测试及 `plume watch --exec` 并发限流的 3 项工程债，消除文件行数红线风险并加固 CLI 自动化稳定性。

## 允许修改的文件（`owned_paths`）
- `crates/plume-cli/src/doctor.rs`（拆分后删除）
- `crates/plume-cli/src/doctor/mod.rs`（新建）
- `crates/plume-cli/src/doctor/checks.rs`（新建）
- `crates/plume-cli/src/doctor/tests.rs`（新建）
- `crates/plume-cli/src/watch.rs`
- `crates/plume-cli/src/watch_tests.rs`

## 实现步骤
1. **拆分 `doctor/` 子模块**：
   - 创建 `crates/plume-cli/src/doctor/checks.rs`，迁入 `check_data_dir`、`check_vault_permissions`、`check_remote_token_permissions`、`format_bytes`、`evaluate_accounts`、`evaluate_sync_health`、`evaluate_offline_queue`、`evaluate_storage_health` 及内部 Unix mode 辅助函数。
   - 创建 `crates/plume-cli/src/doctor/mod.rs`，保留 `#![forbid(unsafe_code)]`、`pub use checks::*;`、数据结构、编排函数与 `#[cfg(test)] mod tests;`。
   - 创建 `crates/plume-cli/src/doctor/tests.rs`，迁移原有单测，并新增基于 `tokio::net::TcpListener` (`127.0.0.1:0`) 的远端 HTTP mock RPC 端到端测试，覆盖：
     - `DoctorMode::Remote` 正常全绿（校验 `Authorization: Bearer` 请求头与 0600 token 文件权限）
     - token 文件 0644 过宽权限触发 `remote.token_permissions` Warn（`#[cfg(unix)]`）
     - HTTP 401 未授权 / 连接被拒绝触发 `daemon.connectivity` Fail
   - 删除原 `crates/plume-cli/src/doctor.rs`。
2. **加固 `plume watch --exec` 并发上限**：
   - 在 `crates/plume-cli/src/watch.rs` 定义 `pub const DEFAULT_MAX_CONCURRENT_HOOKS: usize = 8;` 与 `WatchOptions.max_concurrent_hooks`（默认 8，运行时 `.max(1)` 防零死锁）。
   - 使用 `Arc<tokio::sync::Semaphore>` 限制并发运行的 `run_exec_hook` 子进程数，确保超时/取消时 permit 自动释放且不阻塞主循环读取事件流。
   - 在 `crates/plume-cli/src/watch_tests.rs` 新增测试验证 `max_concurrent_hooks = 2` 下连续 6 条匹配事件峰值并发 ≤ 2 且全部 6 个钩子正常完成。

## 验收标准
- [ ] `crates/plume-cli/src/doctor.rs` 已删除，新拆分的 3 个文件均远低于行数红线（`bash scripts/check-file-lines.sh` 通过）。
- [ ] `cargo clippy -p plume-cli --all-targets -- -D warnings` 零警告通过。
- [ ] `cargo test -p plume-cli` 全部通过（含新增远端 HTTP mock doctor 测试与 watch `--exec` 信号量并发测试）。
- [ ] 全程遵守 `#![forbid(unsafe_code)]`，未修改任何 `owned_paths` 以外的文件。
