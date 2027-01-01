# Spec: MCP 3.7 与 CLI 规则执行审计日志、预演、模板与分类控制面 (`mcp-cli-rule-audit-and-category-ops`)

## 1. 背景与痛点
`rule-hit-audit-log-studio-01` 已在 `plume-daemon` 完整落地 `rules.audit_log`、`rules.hit_stats` 与 `rules.clear_audit_log`（SQLite v14），且守护进程早已提供 `rules.preview`、`templates.list` 与 `messages.set_category`；但由于此前并发避让，**AI Agent（`plume mcp`）与命令行用户（`plume rules`）均无法访问这些高价值自动化治理与排障能力**。

本票在不触碰已接近 800 行的 `tools.rs`（776 行）和 `commands.rs`（777 行）的前提下，通过独立 sibling 模块补齐 **MCP 3.7**（+6 个工具、+3 个只读资源）与 **`plume rules` 4 个新子命令**。

## 2. 后端设计（纯 Rust `#![forbid(unsafe_code)]`，复用既有 RPC 与 Protocol）
### 2.1 MCP 3.7 控制面（`crates/plume-cli/src/mcp/rule_audit_ops.rs`）
严格遵循既有 `hygiene_ops.rs` / `scheduling_ops.rs` 分层模式，在 `automation_ops.rs`（当前 367 行）委托调用：
- **ReadOnly 工具（4 个，40 → 44）**：
  1. `plume_list_rule_audit_log` → `rules.audit_log`（参数：可选 `rule_id`, `account_id`, `limit` 钳制 `1..=200` 默认 `50`）
  2. `plume_list_rule_hit_stats` → `rules.hit_stats`（无必填参数，返回每条规则的命中次数与最近命中时间）
  3. `plume_list_templates` → `templates.list`（无必填参数，返回保存的回复模板清单）
  4. `plume_preview_rule` → 先按 `rule_id` 通过 `rules.list` 查找目标 `MailRule`（找不到返回清晰错误），再调用 `rules.preview`（`RulePreviewParams { rule, limit }`，`limit` 钳制 `1..=50` 默认 `20`），避免要求 Agent 手写完整规则结构体
- **Triage 工具（2 个，66 → 68；Full/Send 70 → 72）**：
  5. `plume_clear_rule_audit_log` → `rules.clear_audit_log`（参数：可选 `rule_id`, `older_than_days`；`RuleAuditLogClearParams`）
  6. `plume_set_message_category` → `messages.set_category`（参数：必填 `message_id`, `category` (`primary|promotions|newsletters|updates`), 可选 `apply_to_sender: bool` 默认 `false`；使用 `MessageSetCategoryParams`）
- **新增只读 MCP Resources（3 个）**：
  - `plume://rules/audit-log` → `rules.audit_log`（`limit: 50`）
  - `plume://rules/hit-stats` → `rules.hit_stats`
  - `plume://templates` → `templates.list`

### 2.2 CLI 子命令（`crates/plume-cli/src/workflow_cmds/rule_audit.rs`）
挂在现有 `RulesAction` 枚举（`workflow_cmds/mod.rs`，当前 572 行），**无需改动 `commands.rs`（777 行）**：
1. `plume rules audit-log [--rule-id <ID>] [--account <ID>] [--limit <N>]`（调用 `rules.audit_log`，`limit` 钳制 `1..=200`）
2. `plume rules stats`（调用 `rules.hit_stats`）
3. `plume rules clear-log [--rule-id <ID>] [--older-than-days <D>] [--yes]`（无 `--yes` 且无 `--json` 时需安全护栏提示或拒绝误清空全量日志；加 `--yes` 后调用 `rules.clear_audit_log`）
4. `plume rules preview <rule_id> [--limit <N>]`（先 `rules.list` 查找并调用 `rules.preview`）

全部子命令均同时支持人类可读表格/摘要与 `--json` 机器输出。

### 2.3 最小接线（保持文件行数远低于红线）
- `crates/plume-cli/src/mcp/mod.rs`（289 行）：新增 `pub mod rule_audit_ops;` 与 `#[cfg(test)] mod rule_audit_ops_tests;`。
- `crates/plume-cli/src/mcp/automation_ops.rs`（367 行）：在 tier / tools / call / resources / read 5 个分发点委托给 `rule_audit_ops`。
- `crates/plume-cli/src/mcp/tests.rs`（761 行）：仅同步更新 3 处数量断言（`40 -> 44`、`66 -> 68`、`70 -> 72`）及新增资源断言。
- `crates/plume-cli/src/workflow_cmds/mod.rs`（572 行）：在 `RulesAction` 新增 4 个变体并转发给 `rule_audit.rs`。

## 3. 非目标（Non-Goals）
- 不修改 `crates/plume-cli/src/mcp/tools.rs`（776 行）或 `crates/plume-cli/src/commands.rs`（777 行）；
- 不修改 `crates/plume-daemon`、`crates/plume-store` 或任何 SwiftUI 文件；
- 不新增第三方依赖，不放宽 `#![forbid(unsafe_code)]`。

## 4. 验证标准
- `crates/plume-cli/src/mcp/rule_audit_ops_tests.rs` 覆盖：6 个工具的权限分级、参数校验/钳制、`plume_preview_rule` 通过 `rules.list` 查找命中与未找到错误分支、`plume_set_message_category` 分类枚举校验与 `apply_to_sender` 透传、3 个新只读资源读取。
- `crates/plume-cli/src/workflow_cmds/rule_audit_tests.rs` 覆盖：4 个 CLI 子命令的 `--json` 与人类可读输出、`clear-log` 防误清空护栏、`preview` 找不到 rule_id 返回错误退出码。
- `cargo clippy -p plume-cli --all-targets -- -D warnings`、`cargo test -p plume-cli` 与 `bash scripts/check-file-lines.sh` 全绿。
