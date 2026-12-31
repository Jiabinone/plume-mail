# Ticket: mcp-automation-and-offline-ops-01

## Goal
Expose Plume Mail's existing automation rules, retention auto-sweep policies, and offline mutation queue daemon RPCs through the native MCP server (`plume mcp`) with strict ReadOnly/Triage permission gating, 3 read-only resources, 1 maintenance audit prompt, and full unit test coverage.

## Owned Paths
- `crates/plume-cli/src/mcp/automation_ops.rs` (new)
- `crates/plume-cli/src/mcp/automation_ops_tests.rs` (new)
- `crates/plume-cli/src/mcp/mod.rs` (wire module + test module)
- `crates/plume-cli/src/mcp/tools.rs` (minimal wiring for tier, tool list, dispatch, resources)
- `crates/plume-cli/src/mcp/prompts.rs` (add `automation_maintenance_audit` prompt)
- `crates/plume-cli/src/mcp/tests.rs` (update expected tool/resource counts & URIs)
- `crates/plume-cli/src/mcp/workflows_tests.rs` (update expected prompt list assertion)
- `docs/specs/mcp-automation-and-offline-ops.md`
- `docs/tickets/mcp-automation-and-offline-ops/01-mcp-automation-and-offline-ops.md`

## Implementation Steps
1. **Create `crates/plume-cli/src/mcp/automation_ops.rs`** (`#![forbid(unsafe_code)]`, <= 550 lines):
   - Implement `automation_ops_tool_tier(name: &str) -> Option<ToolTier>`:
     - `ReadOnly`: `plume_list_rules`, `plume_list_retention_policies`, `plume_preview_retention_policy`, `plume_list_offline_queue`.
     - `Triage`: `plume_run_rule`, `plume_run_retention_policy`, `plume_retry_offline_queue`, `plume_discard_offline_mutation`.
   - Implement `automation_ops_tools(config: &McpServerConfig) -> Vec<Value>` with accurate JSON Schema `inputSchema` definitions.
   - Implement `call_automation_ops_tool<B: RpcBackend>(...)`:
     - Validate required non-empty trimmed IDs (`rule_id`, `policy_id`, `mutation_id`) and clamp `sample_limit` to `1..=50` (default `10`).
     - Dispatch to `rules.list`, `rules.run`, `retention.list`, `retention.preview`, `retention.run`, `offline_queue.list`, `offline_queue.retry_now`, `offline_queue.discard`.
   - Implement `automation_ops_resources() -> Vec<Value>` and `read_automation_ops_resource(...)` for:
     - `plume://automation/rules`
     - `plume://automation/retention`
     - `plume://sync/offline-queue`
2. **Wire into `mod.rs`, `tools.rs`, and `prompts.rs`**:
   - Export `pub mod automation_ops;` and `#[cfg(test)] mod automation_ops_tests;` in `mod.rs`.
   - Add minimal delegation calls in `tools.rs` (keep `tools.rs` <= 780 lines).
   - Add `automation_maintenance_audit` prompt in `prompts.rs` (supporting optional `language` argument).
3. **Add & Update Unit Tests**:
   - Write `crates/plume-cli/src/mcp/automation_ops_tests.rs` testing all 8 tools, 3 resources, permission gating, ID validation, `sample_limit` clamping, and prompt output.
   - Update exact tool/resource/prompt assertions in `tests.rs` and `workflows_tests.rs`.

## Acceptance Criteria
- [ ] `plume_list_rules`, `plume_list_retention_policies`, `plume_preview_retention_policy`, `plume_list_offline_queue` are visible in read-only mode and call exact daemon RPCs.
- [ ] `plume_run_rule`, `plume_run_retention_policy`, `plume_retry_offline_queue`, `plume_discard_offline_mutation` are hidden and rejected unless `--allow-triage` is enabled.
- [ ] All 3 resources (`plume://automation/rules`, `plume://automation/retention`, `plume://sync/offline-queue`) and prompt `automation_maintenance_audit` are listed and readable.
- [ ] `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with 0 warnings.
- [ ] `cargo test -p plume-cli mcp` passes 100%.
- [ ] `bash scripts/check-file-lines.sh` passes with all modified/new files within line limits.
