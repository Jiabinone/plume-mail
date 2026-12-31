# Ticket: MCP & CLI 3.0 — Agent Inbox Operations (`ask`, `screener`, `subscriptions`, `health`)

## Goal
Expose Plume Mail's existing daemon RPCs (`ai.ask_inbox`, `screener.*`, `subscriptions.*`, `sync.health`, `offline_queue.list`, `inbox.insights`) as tiered `plume mcp` tools/resources and first-class `plume` CLI subcommands with full `--json` parity.

## Scope & Owned Files
- New: `crates/plume-cli/src/mcp/inbox_ops.rs`
- New: `crates/plume-cli/src/mcp/inbox_ops_tests.rs`
- New: `crates/plume-cli/src/agent_cmds.rs`
- New: `crates/plume-cli/src/agent_cmds_tests.rs`
- Edit (minimal wiring only, keep < 800 lines):
  - `crates/plume-cli/src/commands.rs`
  - `crates/plume-cli/src/lib.rs`
  - `crates/plume-cli/src/mcp/mod.rs`
  - `crates/plume-cli/src/mcp/tools.rs`

## Acceptance Criteria
1. **MCP Tools & Tiering**:
   - Read-only mode exposes `plume_ask_inbox`, `plume_list_screener_pending`, `plume_list_subscriptions`, `plume_sync_health`, and `plume_inbox_insights`.
   - `--allow-triage` additionally exposes `plume_decide_screener` (`inbox|feed|block`) and `plume_archive_subscription`.
   - Calling triage tools without `--allow-triage` is rejected with a clear permission error without calling the backend.
2. **MCP Resources**:
   - `resources/list` and `resources/read` support `plume://screener/pending`, `plume://subscriptions`, and `plume://sync/health`.
3. **CLI Subcommands**:
   - `plume ask <question> [--account <id>] [--window-hours <n>] [--lang <code>]`
   - `plume screener pending [--limit <n>]` and `plume screener decide <sender_addr> --decision <inbox|feed|block>`
   - `plume subscriptions list [--limit <n>]` and `plume subscriptions archive <sender_addr>`
   - `plume health`
   - All subcommands support both `--json` and clean human-readable output.
4. **Quality & Verification**:
   - `cargo clippy -p plume-cli --all-targets -- -D warnings` passes cleanly.
   - `cargo test -p plume-cli` passes including all new `inbox_ops_tests` and `agent_cmds_tests`.
   - `bash scripts/check-file-lines.sh` passes with zero redline violations.
