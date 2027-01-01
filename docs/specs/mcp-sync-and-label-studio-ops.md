# MCP 4.0 同步活动日志与自定义标签整理控制面（Sync Activity & Label Consolidation Control Plane）

## 1. 背景与痛点
近期已交付的 `sync-activity-log-studio-01`（`2233410`）与 `label-manager-and-health-studio-01`（`025188a`）为 `plume-daemon` 提供了 6 个核心 JSON-RPC 能力：
- `sync.activity_log`
- `sync.clear_activity_log`
- `labels.upsert`
- `labels.delete`
- `labels.merge`
- `labels.reorder`

然而这 6 个接口尚未接入 `plume mcp`，导致 AI Agent 无法在无 GUI 状态下排查多协议同步故障/延迟，也无法批量维护、合并重复标签（如将 `Receipt` 合并进 `Receipts`）或重排标签顺序。

同时注意 `crates/plume-cli/src/mcp/tools.rs`（776 行）、`crates/plume-cli/src/commands.rs`（777 行）与 `crates/plume-cli/src/mcp/tests.rs`（791 行）均接近 800 行红线。因此本票严格沿用上一期 `mcp-cli-search-health-and-trust-ops-01`（`b22377a`）的链式委托模式：从 `search_trust_ops.rs`（339 行）委托至独立新模块 `sync_label_ops.rs`，**完全不碰 `tools.rs` 与 `commands.rs`**，且 `tests.rs` 仅原地更新数字常量与资源 URI 断言（保持 ≤ 800 行）。

## 2. 目标与非目标
### 目标
新增 **6 个 MCP 4.0 工具**与 **1 个只读 MCP 资源**：
- **ReadOnly（+1）**：
  1. `plume_list_sync_activity` → `sync.activity_log`（可选 `account_id`、`level`: `info`/`warn`/`error`、`limit` 夹紧 `1..=250`，默认 100），严格使用 `plume_protocol::SyncActivityLogParams`。
- **Triage（+5，仅 `--allow-triage` 可见及可调用）**：
  2. `plume_clear_sync_activity` → `sync.clear_activity_log`（可选 `account_id`，强校验 `confirm: true` 防止误清全局诊断历史）。
  3. `plume_upsert_label` → `labels.upsert`（校验 `label` 符合 `plume_core::MailLabel` 且 `id`/`name` 非空、`color` 合法）。
  4. `plume_delete_label` → `labels.delete`（必填非空 `id`）。
  5. `plume_merge_labels` → `labels.merge`（必填非空 `source_label_ids: string[]`、非空 `target_label_id`，可选 `delete_sources` 默认 `true`；前置拒绝 `source_label_ids` 仅含 `target_label_id` 或空数组）。
  6. `plume_reorder_labels` → `labels.reorder`（必填非空 `label_ids: string[]`，且元素均非空）。
- **Resource（+1）**：
  - `plume://sync/activity` → `sync.activity_log`（默认参数，返回脱敏同步活动报告 JSON）。

### 工具总数精确变化（对照 `crates/plume-cli/src/mcp/tests.rs`）
- ReadOnly：`49` → **`50`**
- Triage（含 ReadOnly）：`86` → **`92`**
- Full（Triage + Send）：`91` → **`97`**

### 非目标
- 不修改 `tools.rs`、`commands.rs`、`plume-protocol`、`plume-store`、`plume-daemon` 或任何 Swift 文件。
- CLI 子命令待后续对 `commands.rs`（777 行）拆分后再独立接入，本票聚焦零风险 MCP 4.0 闭环。

## 3. 架构设计
1. `crates/plume-cli/src/mcp/sync_label_ops.rs`
   - 导出：`sync_label_ops_tool_tier`、`sync_label_ops_tools`、`call_sync_label_ops_tool`、`sync_label_ops_resources`、`read_sync_label_ops_resource`。
   - 复用 `plume_protocol::{SyncActivityLevel, SyncActivityLogParams, SyncClearActivityLogParams, LabelUpsertParams, LabelDeleteParams, LabelMergeParams, LabelReorderParams}` 与 `plume_core::{AccountId, MailLabel}` 做严格类型校验。
   - 全部错误路径返回清晰可读的参数错误信息，绝不 panic 或 unwrap 外部输入。
2. `crates/plume-cli/src/mcp/search_trust_ops.rs`
   - 最小链式委托（`tool_tier` / `tools` / `call_tool` / `resources` / `read_resource`），仅增加约 20–25 行（339 行 → ~364 行）。
3. `crates/plume-cli/src/mcp/mod.rs`
   - 注册 `pub mod sync_label_ops;` 与 `#[cfg(test)] mod sync_label_ops_tests;`（298 行 → ~301 行）。
4. `crates/plume-cli/src/mcp/tests.rs`
   - 原地更新工具数量断言（`49→50`、`86→92`、`91→97`）与资源列表断言（追加 `"plume://sync/activity"`），保持总行数 ≤ 800 行。
5. `crates/plume-cli/src/mcp/sync_label_ops_tests.rs`
   - 覆盖全部 6 个工具与 1 个资源的权限分级、ReadOnly 下拒绝 Triage 工具、合法/非法参数校验（含 `confirm: false`、`limit` 夹紧、空 `source_label_ids`、非空 `color`/`name`）、RPC 方法与载荷精确转发及守护进程错误透传。

## 4. 验收标准与测试
- `bash scripts/check-file-lines.sh` 通过（`mcp/tests.rs` ≤ 1000 行且不超红线；全部生产 `.rs` 文件 ≤ 800 行）。
- `cargo clippy -p plume-cli --all-targets -- -D warnings` 与 `cargo test -p plume-cli mcp::` 全绿。
- 严格满足 `#![forbid(unsafe_code)]`。
