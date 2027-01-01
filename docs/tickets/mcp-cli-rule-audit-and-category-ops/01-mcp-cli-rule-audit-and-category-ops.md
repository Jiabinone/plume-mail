# Ticket: mcp-cli-rule-audit-and-category-ops-01 — MCP 3.7 与 CLI 规则审计日志、预演、模板及分类控制面

- **Slug**: `mcp-cli-rule-audit-and-category-ops`
- **Complexity**: `standard`
- **Touches UI**: `false`
- **Blocking edges**: none

## Owned Paths
- `crates/plume-cli/src/mcp/rule_audit_ops.rs` (new)
- `crates/plume-cli/src/mcp/rule_audit_ops_tests.rs` (new)
- `crates/plume-cli/src/mcp/automation_ops.rs` (minimal delegation hooks, currently 367 lines)
- `crates/plume-cli/src/mcp/mod.rs` (module declarations, currently 289 lines)
- `crates/plume-cli/src/mcp/tests.rs` (sync tool count assertions: 40->44, 66->68, 70->72, currently 761 lines)
- `crates/plume-cli/src/workflow_cmds/rule_audit.rs` (new)
- `crates/plume-cli/src/workflow_cmds/rule_audit_tests.rs` (new)
- `crates/plume-cli/src/workflow_cmds/mod.rs` (add 4 variants to `RulesAction` & dispatch, currently 572 lines)

## Acceptance Criteria
1. Expose 4 ReadOnly MCP tools (`plume_list_rule_audit_log`, `plume_list_rule_hit_stats`, `plume_list_templates`, `plume_preview_rule`) and 2 Triage MCP tools (`plume_clear_rule_audit_log`, `plume_set_message_category`) in `rule_audit_ops.rs`, delegated via `automation_ops.rs` without editing `tools.rs`.
2. Expose 3 read-only MCP resources (`plume://rules/audit-log`, `plume://rules/hit-stats`, `plume://templates`).
3. Implement `plume rules audit-log|stats|clear-log|preview` inside `workflow_cmds/rule_audit.rs` (attached to existing `RulesAction`, without editing `commands.rs`), supporting both `--json` and human-readable outputs, with `--yes` safety guard for `clear-log`.
4. Validate/clamp `limit` (`1..=200` for audit logs, `1..=50` for preview), validate `category` tokens strictly, and return clean errors when `rule_id` is missing.
5. Maintain `#![forbid(unsafe_code)]` and all file-size redlines (`bash scripts/check-file-lines.sh`).
6. Verify with `cargo clippy -p plume-cli --all-targets -- -D warnings`, `cargo test -p plume-cli`, and `bash scripts/check-file-lines.sh`.
