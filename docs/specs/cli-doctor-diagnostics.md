# `plume doctor` Full-Stack Diagnostics CLI

## 1. 背景与目标
Plume Mail 拥有本地常驻 Rust 引擎、AES-256-GCM 凭据 Vault、SQLite WAL + FTS5 存储、多协议同步、离线变更队列、Docker 远程 HTTP+SSE 节点与原生 MCP 服务。目前当用户、自托管运维人员或 AI Agent 遇到连接失败、同步退避、权限过宽、SQLite WAL 膨胀或队列积压时，缺乏一条类似 `brew doctor` / `flutter doctor` 的一键自检命令。

本规格书定义 `plume doctor`（及 `plume --json doctor` / `plume doctor --strict`），完全基于纯 Rust（`#![forbid(unsafe_code)]`）并复用既有 Daemon RPC（无需改动 `plume-daemon` 或 `plume-store`），实现端到端环境与引擎健康诊断。

## 2. 命令接口
```bash
plume doctor [--strict] [--data-dir <PATH>]
plume --json doctor [--strict] [--data-dir <PATH>]
```
- `--strict`：当存在任何 `warn` 或 `fail` 检查项时返回非零退出码（`fail` 返回 `1`，`strict` 下的 `warn` 返回 `2`，全部通过返回 `0`）；默认模式仅在存在 `fail` 时返回非零退出码。
- `--data-dir <PATH>`：可选覆盖本地数据目录（默认读取 `PLUME_HOME` 或 `~/.plume`）。
- 全局参数 `--json`、`--socket`、`--url`、`--token-file` 自动复用 `CliArgs`。

## 3. 诊断项清单（结构化 `DoctorCheck`）
每项诊断输出 `{ id, category, status: "pass" | "warn" | "fail", summary, detail?, hint? }`，严禁读取或打印任何 Vault 明文密钥或 Bearer Token 内容：

1. **`env.data_dir`**（本地模式）：检查数据目录是否存在；在 Unix 上检查权限是否为 `0700`（若 group/other 可读则报 `warn` 并给出 `chmod 700` 建议）。
2. **`security.vault_permissions`**（本地模式）：若 `vault.enc` 或 `master.key` 存在，仅通过 `std::fs::metadata` 检查文件权限是否为 `0600`（若过宽则报 `fail` 并给出 `chmod 600` 修复指令；绝不打开/读取文件内容）。
3. **`daemon.connectivity`**：通过 `send_rpc` 调用 `ping` 与 `status`，验证本地 Unix Socket（并检查 socket 文件权限）或远程 HTTP 节点可达性、版本号及响应延迟（ms）。若不可达则报 `fail` 并给出启动/连接排查建议，且优雅跳过依赖 RPC 的后续检查（标记为 `warn`/`skipped` 说明）。
4. **`accounts.configured`**：调用 `accounts.list`，统计账号总数与启用数；无账号时给出 `warn` 提示可通过客户端设置或 demo 模式体验。
5. **`sync.health`**：调用 `sync.health`，汇总 `Healthy`/`Idle`/`Syncing`/`Backoff`/`Error`/`Disabled` 状态；若有账号处于 `Error` 报 `fail`，处于 `Backoff` 报 `warn`，并在 `detail` 中列出受影响账号与错误摘要。
6. **`offline_queue.backlog`**：调用 `offline_queue.list`，若存在失败或滞留待重放变更，报 `warn` 并提示可在「设置 → 连接」或同步恢复后重试。
7. **`storage.sqlite_health`**：调用 `storage.stats`，展示 DB 大小、WAL 大小、缓存附件/AI 缓存占用；若 `wal_bytes > 100 MB` 或 `wal_bytes > db_bytes` 报 `warn` 并建议执行 `VACUUM` / 清理缓存。
8. **`mcp.readiness`**：检查当前运行路径与本地/远程连接参数是否满足 `plume mcp` 接入前提，给出 `plume mcp --print-config claude` 快速配置提示。

## 4. 输出格式
- **人类可读模式（默认）**：分组图标（`[PASS]` / `[WARN]` / `[FAIL]`）+ 摘要 + 缩进修复建议 + 底部汇总行（Passed / Warnings / Failed + Overall Status）。
- **JSON 模式（`--json`）**：输出确定性 `DoctorReport` JSON（包含 `overall_status`、`mode` (`local`/`remote`)、`generated_at_ts`、`summary: { pass, warn, fail }`、`checks: Vec<DoctorCheck>`），供 AI Agent 与脚本稳定解析。

## 5. 测试与验证
- 在 `crates/plume-cli/src/doctor.rs` 与 `crates/plume-cli/src/tests.rs` 编写单元测试：
  - `DoctorReport` 汇总逻辑与 `--strict` 退出码矩阵；
  - Unix 权限检查（使用临时目录构造 `0700`/`0755` 目录与 `0600`/`0644` 模拟 vault 文件，验证零读取与精确 `pass`/`warn`/`fail` 判定）；
  - RPC 响应解析（`sync.health` 混合 Healthy/Backoff/Error、`storage.stats` WAL 膨胀告警、`offline_queue.list` 积压告警）；
  - `CliArgs::try_parse_from` 解析 `plume doctor --strict --json --data-dir /tmp/x`。
- 执行 `cargo clippy -p plume-cli --all-targets -- -D warnings` 与 `cargo test -p plume-cli`，确认无 warning 且全部通过。
