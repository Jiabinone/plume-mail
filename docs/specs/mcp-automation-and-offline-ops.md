# MCP 3.4: Automation Rules, Retention Policies & Offline Queue Operations

## Problem Statement

Plume Mail's local daemon already exposes complete JSON-RPC endpoints for Smart Mail Rules (`rules.list`, `rules.run`), Retention & Auto-Sweep Policies (`retention.list`, `retention.preview`, `retention.run`), and the Offline Mutation Queue (`offline_queue.list`, `offline_queue.retry_now`, `offline_queue.discard`). However, AI agents connected over Plume's native MCP server (`plume mcp`) currently cannot inspect active automation rules, dry-run retention sweeps, execute targeted rules/retention policies, or diagnose and retry stuck offline mutations. As a result, users asking Claude Desktop, Cursor, or Codex to audit inbox automation or recover failed sync mutations still have to switch back to the GUI.

## Solution

Add a dedicated, `#![forbid(unsafe_code)]` MCP operations module (`crates/plume-cli/src/mcp/automation_ops.rs`) that bridges these existing daemon RPCs into Plume's MCP server with strict permission tiering, deterministic input validation, read-only resources, and an operational maintenance prompt:

1. **Read-Only Tools (enabled by default in read-only mode)**:
   - `plume_list_rules`: Calls `rules.list` and returns configured mail rules along with concise enabled/total counts.
   - `plume_list_retention_policies`: Calls `retention.list` and returns configured retention/auto-sweep policies.
   - `plume_preview_retention_policy`: Calls `retention.preview` for a required non-empty `policy_id` and clamped `sample_limit` (`1..=50`, default `10`) to perform a safe dry-run showing matched counts and sample messages before any destructive sweep.
   - `plume_list_offline_queue`: Calls `offline_queue.list` and returns pending/retrying/failed offline mutations.
2. **Triage-Tier Tools (gated behind `--allow-triage`)**:
   - `plume_run_rule`: Calls `rules.run` for a required non-empty `rule_id` to retroactively apply an existing mail rule.
   - `plume_run_retention_policy`: Calls `retention.run` for a required non-empty `policy_id` to execute an archive/cleanup sweep.
   - `plume_retry_offline_queue`: Calls `offline_queue.retry_now` with optional `mutation_id` (omit to retry all queued/failed mutations).
   - `plume_discard_offline_mutation`: Calls `offline_queue.discard` with required non-empty `mutation_id` to drop an unrecoverable mutation.
3. **Read-Only MCP Resources (3 new URIs)**:
   - `plume://automation/rules` -> `rules.list`
   - `plume://automation/retention` -> `retention.list`
   - `plume://sync/offline-queue` -> `offline_queue.list`
4. **MCP Prompt (1 new workflow prompt in `prompts.rs`)**:
   - `automation_maintenance_audit`: Guides an AI agent to inspect enabled rules, dry-run retention policies via `plume_preview_retention_policy`, inspect `plume_list_offline_queue`, and propose or execute safe remediation steps (with optional `language` argument).

## Implementation Decisions

- **Zero Daemon / Protocol Churn**: All 8 daemon RPCs (`rules.list`, `rules.run`, `retention.list`, `retention.preview`, `retention.run`, `offline_queue.list`, `offline_queue.retry_now`, `offline_queue.discard`) and their typed param structs in `plume-protocol` already exist. No changes to `plume-daemon`, `plume-protocol`, `plume-cli/src/commands.rs`, or `plume-cli/src/lib.rs` are required.
- **Modular File Budget**: Place all new tool descriptors, tier lookup, dispatchers, and resource handlers in `crates/plume-cli/src/mcp/automation_ops.rs` (keeping `tools.rs` well under the 800-line redline by adding only minimal wiring imports and match fallbacks).
- **Strict Permission Gate**: `automation_ops_tool_tier` returns `ToolTier::ReadOnly` for the 4 read-only tools and `ToolTier::Triage` for the 4 mutating tools. Attempting to call a Triage tool without `--allow-triage` must be rejected by `call_tool` before any daemon RPC is issued.
- **Input Validation**: Trim string IDs (`rule_id`, `policy_id`, `mutation_id`); reject empty/whitespace-only IDs with MCP tool `isError: true` and a clear error message without calling the backend. Clamp `sample_limit` in `plume_preview_retention_policy` to `1..=50`.
- **Test Parity**: Add comprehensive unit tests in `crates/plume-cli/src/mcp/automation_ops_tests.rs` using a mock `RpcBackend`, and update tool/resource/prompt count assertions in `crates/plume-cli/src/mcp/tests.rs` and `crates/plume-cli/src/mcp/workflows_tests.rs`.

## Testing Decisions

- Unit tests in `automation_ops_tests.rs` covering:
  - Tool visibility across read-only, `--allow-triage`, and `--allow-send` configs.
  - Permission enforcement blocking `plume_run_rule`, `plume_run_retention_policy`, `plume_retry_offline_queue`, and `plume_discard_offline_mutation` when `allow_triage == false`.
  - Exact JSON-RPC method names and serialized params sent to `RpcBackend` for all 8 tools and 3 resources.
  - Validation errors on empty `rule_id`, `policy_id`, `mutation_id`, and `sample_limit` clamping (`0 -> 1`, `999 -> 50`).
  - `automation_maintenance_audit` prompt listing and message generation in EN/ZH.
- Run `cargo clippy -p plume-cli --all-targets -- -D warnings && cargo test -p plume-cli mcp` and `bash scripts/check-file-lines.sh`.

## Out of Scope

- Creating or editing arbitrary rule/retention definitions via MCP (covered by GUI editor; MCP focuses on safe inspection, dry-run preview, execution, and offline queue recovery).
- Modifying `plume-daemon`, `plume-protocol`, or `plume-cli/src/commands.rs`.
