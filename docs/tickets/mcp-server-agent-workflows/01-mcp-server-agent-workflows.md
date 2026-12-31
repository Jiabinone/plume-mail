# Ticket: mcp-server-agent-workflows-01 — MCP Server 2.0 Prompts & Agent Workflows

## Objective
Expand `crates/plume-cli/src/mcp/` with native MCP Prompts (`prompts/list`, `prompts/get`), 6 high-leverage Agent workflow tools (including safe `plume_save_draft` under `--allow-triage` and `plume_read_thread` / `plume_list_labels` / `plume_list_attachments` / `plume_daily_briefing` under ReadOnly), and 2 new resources (`plume://labels`, `plume://briefing/daily`) using only existing `plume-daemon` RPC methods.

## Owned Paths (Strict)
- `crates/plume-cli/src/mcp/mod.rs`
- `crates/plume-cli/src/mcp/tools.rs`
- `crates/plume-cli/src/mcp/workflows.rs` (new)
- `crates/plume-cli/src/mcp/prompts.rs` (new)
- `crates/plume-cli/src/mcp/workflows_tests.rs` (new)

## Implementation Plan
1. Inspect existing daemon RPC parameter shapes in `crates/plume-daemon/src/rpc/compose.rs` (`drafts.save`), `organization.rs` (`labels.list`, `messages.set_labels`), `attachments.rs` (`attachments.list`), `messages.rs` (`messages.thread`), and `ai_briefing.rs` (`ai.daily_briefing`) to ensure exact JSON field parity.
2. Create `crates/plume-cli/src/mcp/prompts.rs` implementing `list_prompts()` and `get_prompt(name, args)` for `morning_briefing`, `inbox_zero_triage`, `draft_reply`, and `extract_action_items`.
3. Create `crates/plume-cli/src/mcp/workflows.rs` implementing tier lookup, tool JSON schemas, RPC dispatch for the 6 new tools, and the 2 new resources (`plume://labels`, `plume://briefing/daily`).
4. Wire `prompts/list`, `prompts/get`, and `capabilities.prompts` in `crates/plume-cli/src/mcp/mod.rs`, and add concise delegation calls in `crates/plume-cli/src/mcp/tools.rs` (keeping `tools.rs` well under 800 lines).
5. Add comprehensive unit tests in `crates/plume-cli/src/mcp/workflows_tests.rs` with a mock `RpcBackend`.

## Verification
- `cargo clippy -p plume-cli --all-targets -- -D warnings`
- `cargo test -p plume-cli`
- `bash scripts/check-file-lines.sh`
