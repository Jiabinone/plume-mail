# CLI 诊断模块化与 Watch 钩子并发限流加固（`cli-doctor-watch-hardening`）

## 1. 背景与目标
在近期交付 `cli-doctor-diagnostics-01` 与 `cli-watch-filters-and-hooks-01` 后，遗留了 3 项高优先级工程债：
1. `crates/plume-cli/src/doctor.rs` 已达 **788 / 800 行**，紧贴仓库文件行数红线，后续难以扩展任何诊断项。
2. `plume doctor` 的远端 HTTP 模式（`--url` + `--token-file`）及 `check_remote_token_permissions` 尚未有端到端 mock HTTP RPC 服务器测试覆盖。
3. `plume watch --exec` 在未设置 `--once` / `--limit` 且遭遇高频邮件事件突发时，对 `hook_tasks.spawn` 没有并发上限，存在子进程风暴风险。

本规格在不改变任何现有 CLI 外部接口与输出格式的前提下，完成模块化拆分、远端模式端到端测试补齐与有界并发限流加固。

## 2. 技术设计

### 2.1 `doctor/` 子模块拆分
将 `crates/plume-cli/src/doctor.rs` 拆分为目录模块 `crates/plume-cli/src/doctor/`（并删除原单文件 `doctor.rs`），保持 `crate::doctor` 所有 `pub` 类型、函数签名与序列化字段 100% 向后兼容：
- `crates/plume-cli/src/doctor/mod.rs`（目标 ≤ 350 行）：
  - 核心数据结构与汇总：`CheckStatus`, `DoctorMode`, `DoctorCheck`, `DoctorSummary`, `DoctorReport`。
  - 编排与输出：`diagnose`, `run_doctor`, `print_doctor_human`, `check_daemon_connectivity`, `check_mcp_readiness`, `call_rpc_typed`, `unwrap_rpc_check`, `resolve_data_dir`。
  - `pub use checks::*;` 对外透传所有公开检查函数。
  - `#[cfg(test)] mod tests;`
- `crates/plume-cli/src/doctor/checks.rs`（目标 ≤ 380 行）：
  - 文件系统与权限检查：`check_data_dir`, `check_vault_permissions`, `check_remote_token_permissions`, `format_bytes`, Unix mode helpers。
  - 纯函数 RPC 评估器：`evaluate_accounts`, `evaluate_sync_health`, `evaluate_offline_queue`, `evaluate_storage_health`。
- `crates/plume-cli/src/doctor/tests.rs`（目标 ≤ 500 行）：
  - 迁移原有单元测试；
  - 新增基于 `tokio::net::TcpListener` (`127.0.0.1:0`) 的本地 mock HTTP RPC 服务器端到端测试，真实走完 `diagnose()` 的 `DoctorMode::Remote` 路径（`--url http://127.0.0.1:<port>` + `--token-file <tmp>`）：
    1. **正常远端全绿路径**：校验 `Authorization: Bearer <token>`、0600 token 文件权限与 5 个 RPC 方法（`daemon.status`、`accounts.list`、`sync.health`、`offline_queue.list`、`storage.stats`），断言 `overall_status == CheckStatus::Pass` 且 `mode == DoctorMode::Remote`。
    2. **过宽权限告警路径**：Unix 下将 token 文件设为 `0644`，断言 `remote.token_permissions` 返回 `CheckStatus::Warn` 且 `overall_status == CheckStatus::Warn`。
    3. **认证失败 / 远端不可达路径**：mock 返回 HTTP 401 或关闭监听端口，断言 `daemon.connectivity` 返回 `CheckStatus::Fail` 且不崩溃。

### 2.2 `plume watch --exec` 并发信号量限流
在 `crates/plume-cli/src/watch.rs` 中：
- 新增常量 `pub const DEFAULT_MAX_CONCURRENT_HOOKS: usize = 8;`。
- 在 `WatchOptions` 中新增字段 `pub max_concurrent_hooks: usize`（`Default` 实现设为 `DEFAULT_MAX_CONCURRENT_HOOKS`）。
- 在 `watch_loop` 初始化 `let hook_semaphore = Arc::new(tokio::sync::Semaphore::new(opts.max_concurrent_hooks.max(1)));`。
- `process_frame` 在 `opts.exec` 触发 spawn 时，先克隆 `Arc<Semaphore>` 传入异步任务，在执行 `run_exec_hook` 前 `let _permit = hook_semaphore.acquire_owned().await`；若获取失败（信号量关闭）则安静返回，执行完毕/超时/panic 时 `_permit` 自动释放。
- 保持事件读取主循环非阻塞：事件继续按顺序输出到 stdout（除非 `--quiet`），钩子按信号量上限平稳并发执行，退出前 `hook_tasks.join_next().await` 仍完整等待所有已入队钩子收尾（超时退出时 `abort_all()` 立即释放所有 permit）。
- 在 `crates/plume-cli/src/watch_tests.rs` 新增并发限流集成测试：构造 `max_concurrent_hooks = 2`、连续发送 6 条匹配事件，通过临时目录中的计数器文件或原子追踪脚本/测试钩子验证：
  - 任意时刻同时运行的 `--exec` 子进程数 ≤ 2；
  - 全部 6 个钩子均成功完成且退出码为 `ExitCode::Ok`。

## 3. 非目标
- 不新增 CLI 子命令或破坏性 flag 改动；
- 不修改 `crates/plume-daemon` 或 Swift 客户端代码；
- 严格遵守 `#![forbid(unsafe_code)]` 与 800/1000 行文件红线。
