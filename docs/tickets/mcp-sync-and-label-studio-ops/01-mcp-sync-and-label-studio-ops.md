# Ticket 01: MCP 4.0 同步活动日志与自定义标签整理控制面

- **ID**: `mcp-sync-and-label-studio-ops-01`
- **Spec**: `docs/specs/mcp-sync-and-label-studio-ops.md`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **UI QA Views**: `[]`
- **Owned Paths**:
  - `crates/plume-cli/src/mcp/sync_label_ops.rs`
  - `crates/plume-cli/src/mcp/sync_label_ops_tests.rs`
  - `crates/plume-cli/src/mcp/search_trust_ops.rs`
  - `crates/plume-cli/src/mcp/mod.rs`
  - `crates/plume-cli/src/mcp/tests.rs`

## 实现步骤
1. 新建 `crates/plume-cli/src/mcp/sync_label_ops.rs`，实现 6 个 MCP 4.0 工具（`plume_list_sync_activity` ReadOnly；`plume_clear_sync_activity`、`plume_upsert_label`、`plume_delete_label`、`plume_merge_labels`、`plume_reorder_labels` Triage）与 1 个资源（`plume://sync/activity`），严格校验参数并直接复用 `plume_protocol` / `plume_core` 类型。
   - `plume_clear_sync_activity` 强制要求 `confirm: true`。
   - `plume_list_sync_activity` 将 `limit` 夹紧到 `1..=250`（默认 100），校验 `level` 为 `info`/`warn`/`error`。
   - `plume_merge_labels` 校验 `source_label_ids` 与 `target_label_id` 非空，默认 `delete_sources: true`。
2. 在 `crates/plume-cli/src/mcp/search_trust_ops.rs` 中链式委托至 `sync_label_ops::*`（沿用 commit `b22377a` 既有模式，不碰 `tools.rs`）。
3. 在 `crates/plume-cli/src/mcp/mod.rs` 声明模块与测试模块。
4. 在 `crates/plume-cli/src/mcp/tests.rs` 原地更新工具数量断言（`49→50`、`86→92`、`91→97`）与资源列表断言（追加 `"plume://sync/activity"`），确保 `tests.rs` 不超过文件行数红线。
5. 新建 `crates/plume-cli/src/mcp/sync_label_ops_tests.rs`，完整覆盖权限分级、参数边界校验、RPC 转发与错误透传。

## 验收与红线
- 严禁修改 `owned_paths` 以外的文件（严禁修改 `tools.rs`、`commands.rs` 或任何 Swift 文件）。
- 严格遵守 `#![forbid(unsafe_code)]` 与文件行数红线（生产 ≤ 800 行，测试 ≤ 1000 行）。
- 执行 `bash scripts/check-file-lines.sh`、`cargo clippy -p plume-cli --all-targets -- -D warnings` 与 `cargo test -p plume-cli mcp::` 全绿。
