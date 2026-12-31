# MCP & CLI 3.0: Agent Inbox Operations (RAG Q&A, Screener, Subscriptions & Sync Health)

## Problem Statement

`plume-daemon` already exposes rich local-first RPC endpoints for scoped FTS5 RAG Q&A (`ai.ask_inbox`), First-Time Sender Screener (`screener.list_pending`, `screener.list_decisions`, `screener.decide`), Subscription Hub (`subscriptions.list`, `subscriptions.archive_sender`), Inbox Insights (`inbox.insights`), and Sync Health / Offline Queue (`sync.health`, `offline_queue.list`). However, AI Agents connecting over `plume mcp` and terminal/automation users running `plume` CLI cannot access any of these capabilities yet, forcing agents to fall back to coarse message listing instead of structured inbox governance and local RAG answers.

## Solution

Extend `crates/plume-cli` with two cohesive, modular additions that reuse existing `plume-daemon` RPCs without modifying daemon or protocol schemas:
1. **MCP Inbox Operations (`crates/plume-cli/src/mcp/inbox_ops.rs`)**:
   - **Read-Only Tools (default)**:
     - `plume_ask_inbox`: Query the local FTS5 RAG engine (`ai.ask_inbox`) with `question`, optional `account_id`, optional `window_hours` (clamped `1..=720`), and optional `output_language`.
     - `plume_list_screener_pending`: List pending first-time senders awaiting screening (`screener.list_pending`, bounded `limit` `1..=50`).
     - `plume_list_subscriptions`: List aggregated newsletter/promotional senders with message/read stats (`subscriptions.list`, optional `limit` `1..=50`).
     - `plume_sync_health`: Inspect per-account sync status and pending offline mutation queue (`sync.health` + `offline_queue.list`).
     - `plume_inbox_insights`: Retrieve local SQLite inbox analytics (`inbox.insights`, `days` clamped `7..=90`, optional `account_id`).
   - **Triage Tools (requires `--allow-triage`)**:
     - `plume_decide_screener`: Approve (`inbox`), route to feed (`feed`), or block (`block`) a pending first-time sender (`screener.decide`).
     - `plume_archive_subscription`: Archive all existing inbox messages from a subscription sender (`subscriptions.archive_sender`).
   - **Read-Only MCP Resources**:
     - `plume://screener/pending`
     - `plume://subscriptions`
     - `plume://sync/health`
2. **First-Class CLI Subcommands (`crates/plume-cli/src/agent_cmds.rs`)**:
   - `plume ask <question> [--account <id>] [--window-hours <n>] [--lang <code>]`
   - `plume screener pending [--limit <n>]` / `plume screener decide <sender_addr> --decision <inbox|feed|block>`
   - `plume subscriptions list [--limit <n>]` / `plume subscriptions archive <sender_addr>`
   - `plume health` (combined sync health + offline queue summary, supporting `--json` and concise human table output)

## User Stories

1. As an AI Agent user in Claude Desktop / Cursor / Antigravity, I want `plume mcp` to expose `plume_ask_inbox`, `plume_list_screener_pending`, `plume_list_subscriptions`, `plume_sync_health`, and `plume_inbox_insights` in default read-only mode so my agent can answer questions with citations and inspect inbox health safely.
2. As an AI Agent user who explicitly opts into `--allow-triage`, I want my agent to screen first-time senders (`plume_decide_screener`) and archive noisy subscription senders (`plume_archive_subscription`) while keeping destructive deletes and unapproved sends strictly blocked.
3. As a CLI power user, I want `plume ask`, `plume screener`, `plume subscriptions`, and `plume health` with full `--json` parity so I can script inbox Q&A, sender screening, and health checks from the shell.

## Implementation Decisions

- **Strict Tier Enforcement**: Every new MCP tool must register in `inbox_ops_tool_tier(name)` and be wired into `tools::tool_tier`, `tools::list_tools`, `tools::call_tool`, `tools::list_resources`, and `tools::read_resource` so unauthorized calls under default read-only mode are rejected with clear permission errors.
- **Input Validation & Bounds**:
  - Reject empty `question` or `sender_addr` with `-32602` / invalid params error.
  - Validate `decision` strictly against `inbox | feed | block`.
  - Clamp `limit` to `1..=50`, `window_hours` to `1..=720`, and `days` to `7..=90`.
- **File Size Hygiene**: Keep all new MCP logic in `crates/plume-cli/src/mcp/inbox_ops.rs` and all new CLI logic in `crates/plume-cli/src/agent_cmds.rs`, keeping `commands.rs` (694 lines) and `mcp/tools.rs` (708 lines) well below the 800-line redline.
- **Zero Unsafe Code**: Adhere strictly to workspace `#![forbid(unsafe_code)]`.

## Testing Decisions

- **MCP Unit Tests (`crates/plume-cli/src/mcp/inbox_ops_tests.rs`)**:
  - Verify `tools/list` exposes all 5 read-only tools by default and hides the 2 triage tools until `allow_triage = true`.
  - Verify calling `plume_decide_screener` / `plume_archive_subscription` when `allow_triage = false` is rejected before hitting the RPC backend.
  - Verify mock RPC dispatch & parameter clamping for `plume_ask_inbox`, `plume_list_screener_pending`, `plume_list_subscriptions`, `plume_sync_health`, `plume_inbox_insights`, `plume_decide_screener`, `plume_archive_subscription`, and all 3 new resources (`plume://screener/pending`, `plume://subscriptions`, `plume://sync/health`).
- **CLI Unit Tests (`crates/plume-cli/src/agent_cmds_tests.rs`)**:
  - Verify Clap parsing for `plume ask`, `plume screener pending|decide`, `plume subscriptions list|archive`, and `plume health` (with `--json`).
  - Verify human-readable formatters handle empty lists, citations, and error states gracefully.

## Out of Scope

- Adding new RPC methods to `plume-daemon` or modifying SQLite schema.
- Exposing remote RFC-8058 HTTP unsubscribe POST in MCP (kept out of MCP triage tier to avoid unintended external HTTP side effects).
