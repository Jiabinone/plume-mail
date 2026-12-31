# Spec: MCP 3.1 — Agent Sender Dossier, Rules/Outbox Audit, VIP & Thread Mute Governance

## Problem Statement

Plume Mail's native MCP server (`plume mcp`) is a core differentiator for AI agents (Claude Desktop, Cursor, Antigravity, Codex), already exposing inbox listing, reading, threads, labels, attachments, screener, subscriptions, scoped RAG Q&A, sync health, and insights. However, several high-value capabilities that already exist as first-class RPCs in `plume-daemon` are still invisible to MCP agents:
1. **Sender Dossier (`senders.profile`)**: Agents preparing a reply or triaging a VIP cannot inspect a sender's correspondence history, unread count, attachment count, or VIP/trust status in one call.
2. **Scheduled Outbox Monitoring & Safety Cancel (`outbox.list`, `send.cancel`)**: Agents cannot inspect queued, scheduled, undo-window, or failed outbox items, nor cancel a pending send when authorized with `--allow-send`.
3. **Automation & Storage Visibility (`rules.list`, `saved_searches.list`, `storage.stats`)**: Agents cannot audit configured mail rules, saved smart views, or local SQLite/cache storage health.
4. **Inbox Governance Actions (`senders.set_vip`, `threads.set_muted`)**: Triage agents authorized with `--allow-triage` cannot promote/demote VIP senders or mute noisy threads.

## Solution

Add a dedicated `crates/plume-cli/src/mcp/governance.rs` module (mirroring `workflows.rs` and `inbox_ops.rs`) that wires these existing daemon RPCs into `plume mcp` under Plume's strict three-tier permission model (`ReadOnly`, `Triage`, `Send`), preserving `#![forbid(unsafe_code)]` and zero credential exposure:

1. **5 Read-Only MCP Tools (always enabled)**:
   - `plume_sender_profile`: Calls `senders.profile` with `{ sender_addr }` (validates non-empty trimmed email/address).
   - `plume_list_outbox`: Calls `outbox.list` with optional `status` filter (client-side validated filter if provided) to inspect scheduled, undo-window, queued, or failed sends.
   - `plume_list_rules`: Calls `rules.list` to audit configured smart mail rules.
   - `plume_list_saved_searches`: Calls `saved_searches.list` to list saved smart views and their structured queries.
   - `plume_storage_stats`: Calls `storage.stats` to inspect SQLite DB/WAL size, body/AI/attachment cache sizes, and per-account breakdown.
2. **2 Triage-Gated MCP Tools (require `--allow-triage`)**:
   - `plume_set_sender_vip`: Calls `senders.set_vip` with `{ sender_addr, is_vip }`.
   - `plume_mute_thread`: Calls `threads.set_muted` with `{ thread_id, muted }`.
3. **1 Send-Gated MCP Tool (requires `--allow-send`)**:
   - `plume_cancel_outbox`: Calls `send.cancel` with `{ outbox_id }` to cancel a scheduled or undo-window outbox item.
4. **3 Read-Only MCP Resources**:
   - `plume://outbox` → `outbox.list`
   - `plume://rules` → `rules.list`
   - `plume://storage/stats` → `storage.stats`
5. **1 Parameterized MCP Prompt (`crates/plume-cli/src/mcp/prompts.rs`)**:
   - `sender_briefing` (required arg `sender`, optional `window_hours`): guides the agent to combine `plume_sender_profile` and `plume_ask_inbox` to produce a concise executive dossier before replying.
6. **Clean Modular Wiring (`mod.rs`, `tools.rs`, `tests.rs`)**:
   - Keep `tools.rs` well under the 800-line ceiling by delegating tier lookup, tool schemas, dispatch, and resource reads to `governance.rs`.
   - Update `crates/plume-cli/src/mcp/tests.rs` counts and add thorough unit tests in `crates/plume-cli/src/mcp/governance_tests.rs`.

## User Stories

1. As an AI assistant drafting a reply to a key partner, I want to call `plume_sender_profile` so I immediately know whether they are VIP, how many unread messages we have, and our recent email history.
2. As an AI agent auditing inbox automation and delivery reliability, I want to read `plume://outbox`, `plume://rules`, and `plume://storage/stats` (or call `plume_list_outbox` / `plume_list_rules` / `plume_storage_stats`) in default read-only mode without touching any credentials.
3. As a user running `plume mcp --allow-triage`, I want my agent to be able to mark an important contact as VIP (`plume_set_sender_vip`) or mute a noisy CC thread (`plume_mute_thread`), while still being blocked from `plume_cancel_outbox` unless `--allow-send` is explicitly enabled.

## Testing Decisions

- **Unit Tests (`crates/plume-cli/src/mcp/governance_tests.rs`)**:
  - Verify exact tier classification (`ReadOnly` vs `Triage` vs `Send`) for all 8 new tools.
  - Verify permission denial errors when `--allow-triage` or `--allow-send` is off.
  - Verify input validation (empty `sender_addr`, empty `thread_id`, empty `outbox_id`, missing required booleans).
  - Verify exact JSON-RPC method names & params forwarded to `RpcBackend` for all 8 tools and 3 resources.
  - Verify `sender_briefing` prompt listing and rendering with and without `window_hours`.
- **Regression Gate**: `cargo clippy -p plume-cli --all-targets -- -D warnings`, `cargo test -p plume-cli mcp`, and `bash scripts/check-file-lines.sh`.

## Out of Scope

- Modifying `crates/plume-cli/src/commands.rs` or `crates/plume-cli/src/lib.rs` (owned by in-flight `cli-security-privacy-audit-01`).
- Modifying `plume-daemon` RPC handlers (all target RPCs already exist and are tested).
