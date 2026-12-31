# `plume` CLI 草稿管理、安全批量分拣与自然语言稍后提醒

## 1. 背景与痛点
`plume` CLI 已具备 `doctor`、`watch`、`thread`/`labels`/`rules`/`insights`、`export`/`backup` 与 `mcp`，但在日常终端操作与 AI Agent 脚本化工作流中仍存在三个明显缺口：
1. **缺少 `plume drafts` 子命令**：虽然引擎已提供 `drafts.save` RPC 且 MCP 2.0 支持 `plume_save_draft`，但 CLI 用户无法从终端查看草稿箱或安全起草/更新草稿（不直接触发发信）；
2. **缺少安全可预览的 `plume batch` 批量分拣**：要批量归档通知、标记某发件人全部已读或给搜索命中的邮件统一打标，用户不得不手写易错的 `jq | xargs` 管道，既无 `--dry-run` 预览也无误删防护；
3. **`snooze` / `followup` 强制原始 Unix 时间戳**：当前 `plume snooze --until-ts` 与 `plume followup --at-ts` 必须手工换算秒级 Unix 时间戳，极度反人类。

## 2. 目标与非目标
### 目标
- **新增 `plume drafts` 子命令**：
  - `plume drafts list [--account <id>] [--limit N]`：查询草稿箱（复用现有 `messages.list` + `SmartFolder::Drafts`）；
  - `plume drafts save --account <id> [--to <addr>...] [--cc <addr>...] [--subject <str>] [--body <str>] [--in-reply-to <msg_id>] [--replace-uid <u32>]`：调用现有 `drafts.save` RPC 安全保存草稿，绝不调用 `send.enqueue`。
- **新增 `plume batch` 安全批量分拣子命令**：
  - 目标选择（三选一，互斥校验）：`--query <Q>`（调用 `messages.search`）、`--smart <SMART_FOLDER>`（调用 `messages.list`）、或 `--ids <ID1,ID2,...>`；
  - 支持动作：`archive`、`mark-read`、`mark-unread`、`star`、`unstar`、`delete`、`move --to <FOLDER>`、`label --label-id <ID>`；
  - 安全护栏：默认上限 `--limit 50`（硬上限 `200`，防失控批处理）；支持 `--dry-run` 仅输出命中清单与计划动作；`delete` 动作在非 `--dry-run` 时**必须显式传入 `--yes`**，否则返回 `ExitCode::Usage` 并给出明确提示；
  - 结构化 `--json` 输出：`{ action, dry_run, matched, succeeded, failed, targets: [...] }`，人类模式输出简洁汇总与单条失败明细。
- **为 `plume snooze` 与 `plume followup` 增加自然语言 / 相对时长解析**：
  - 新增纯确定性解析器 `parse_time_spec(raw: &str, now_ts: i64) -> Result<i64, String>`，支持：
    - 相对时长：`30m`、`2h`、`1h30m`、`3d`、`1w`（不区分大小写，拒绝 `0` 或负数）；
    - ISO-8601 / RFC 3339 时间戳（如 `2026-05-01T09:00:00Z` 或带偏移 `+08:00`）；
    - 常用自然表达：`tonight`、`tomorrow`、`tomorrow 9am`、`next week`、`今晚`、`明天`、`下周`。
  - 在 `plume snooze` 上新增 `--in <SPEC>` / `--until <SPEC>`，在 `plume followup` 上新增 `--in <SPEC>` / `--at <SPEC>`，同时 **100% 向后兼容**既有 `--until-ts` 与 `--at-ts` 参数（若同时传入冲突参数则报 `ExitCode::Usage`）。

### 非目标
- 不修改 `crates/plume-daemon`、`crates/plume-protocol` 或 `crates/plume-store`（完全复用现有稳定 JSON-RPC 协议）。
- 不触碰 `crates/plume-cli/src/mcp/`（避让排队中的 MCP 加固票）。
- 严格遵守 `#![forbid(unsafe_code)]`，不新增任何第三方 Rust 依赖。

## 3. 核心设计
- `crates/plume-cli/src/batch_and_drafts.rs`（新模块，≤ 550 行）：
  - 定义 `DraftsAction`、`BatchAction`、`BatchCommandArgs` 与执行函数 `run_drafts`、`run_batch`；
  - 定义 `parse_time_spec` 与 `resolve_target_timestamp(ts: Option<i64>, rel: Option<&str>, until: Option<&str>, now_ts: i64)`；
  - `archive` 动作解析目标账号的 Archive 文件夹（调用 `folders.list` 匹配 `SpecialUse::Archive` 或回退 `"Archive"`）后调用 `messages.move`；`label` 调用 `labels.apply`；其余动作复用 `messages.update_flags` / `messages.move` / `messages.delete`。
- `crates/plume-cli/src/commands.rs`（当前 647 行 → ~720 行，安全低于 800 行）：仅添加 `Drafts`、`Batch` 枚举变体以及 `Snooze`/`Followup` 的可选参数，具体执行逻辑委托给 `batch_and_drafts.rs`。
- `crates/plume-cli/src/lib.rs`（当前 255 行 → ~290 行）：注册 `mod batch_and_drafts;` 与分发路由。
- `crates/plume-cli/src/batch_and_drafts_tests.rs`（新测试模块，≤ 500 行）：全面覆盖 `parse_time_spec`（相对时长、组合时长、RFC3339、自然语言、非法/过去时间拒绝）、`drafts list/save`、`batch --dry-run`、`batch delete` 缺 `--yes` 拦截、`batch` 超过上限拦截与 mock HTTP JSON-RPC 端到端分发测试。

## 4. 验收标准
1. `bash scripts/check-file-lines.sh` 全量通过。
2. `cargo clippy --workspace --all-targets -- -D warnings` 零告警通过。
3. `cargo test -p plume-cli` 全部通过（含新增 `batch_and_drafts_tests`）。
4. 现有 `plume snooze --until-ts` 与 `plume followup --at-ts` 行为 100% 向后兼容。
