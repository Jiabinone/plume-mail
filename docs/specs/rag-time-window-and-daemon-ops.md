# Spec: Daemon-Side Scoped Local RAG Filtering (`window_hours`, `sender`, `vip_only`, `has_attachment`)

## Problem Statement

After delivering MCP & CLI 3.0 (`mcp-cli-agent-inbox-ops-01`), `plume ask` and MCP tool `plume_ask_inbox` validate and forward `window_hours` in JSON-RPC params, **but `plume-protocol`'s `AiAskInboxParams`, `plume-daemon`'s `handle_ai_ask_inbox`, and `plume-store`'s `retrieve_inbox_rag_context` do not yet accept or apply time-window or scope filters**. As a result:
1. Asking an AI agent "summarize invoices from the last 48 hours" via `plume_ask_inbox` or `plume ask --window-hours 48` still recalls stale emails from months ago (also tracked in `CLOSING_CLEANUP_QUEUE[1]`).
2. AI agents and CLI users cannot narrow local FTS5 RAG retrieval by sender (`--from`), VIP senders (`--vip`), or attachments (`--has-attachment`) at the SQLite layer, leading to noisy citations and wasted context budget.

## Solution

Push full scoped RAG filtering down into the Rust engine (`plume-protocol` → `plume-store` → `plume-daemon` → `plume-cli`/MCP) with 100% backward compatibility and `#![forbid(unsafe_code)]`:

1. **Protocol (`crates/plume-protocol/src/params.rs`)**:
   - Extend `AiAskInboxParams` with optional `#[serde(default)]` fields:
     - `window_hours: Option<u32>`
     - `sender: Option<String>`
     - `vip_only: Option<bool>`
     - `has_attachment: Option<bool>`
   - Existing callers omitting these fields deserialize identically.
2. **SQLite FTS5 Store (`crates/plume-store/src/ops/rag.rs`, `crates/plume-store/src/lib.rs`)**:
   - Introduce `RagRetrievalFilter`:
     ```rust
     #[derive(Debug, Clone, Default)]
     pub struct RagRetrievalFilter {
         pub account_id: Option<AccountId>,
         pub since_ts: Option<i64>,
         pub sender: Option<String>,
         pub vip_only: bool,
         pub has_attachment: bool,
     }
     ```
   - Push all active filter predicates directly into SQLite parameterized `WHERE` clauses (`m.date_ts >= ?`, `lower(m.from_addr) LIKE ? OR lower(m.from_name) LIKE ?` with `escape_like`, `EXISTS (SELECT 1 FROM sender_preferences sp WHERE lower(sp.sender_addr) = lower(m.from_addr) AND sp.is_vip = 1)`, `m.has_attachments = 1`) for both FTS5 keyword recall and recency fallback queries.
   - Preserve existing `retrieve_inbox_rag_context(question, account_id, limit)` as a thin wrapper calling `retrieve_inbox_rag_context_filtered(question, filter, limit)` so zero existing callers break.
3. **Daemon RPC (`crates/plume-daemon/src/rpc/ai_briefing.rs`)**:
   - In `handle_ai_ask_inbox`, validate and clamp `window_hours` to `1..=8760` (1 hour to 1 year), compute `since_ts = now_ts - (hours as i64) * 3600`, normalize trimmed non-empty `sender`, and call `state.store.retrieve_inbox_rag_context_filtered(...)`.
   - Ensure `--demo` mode honors the exact filtered candidate set (returning a clean localized empty-scope answer when zero messages match the requested window/filter).
4. **CLI & MCP Parity (`crates/plume-cli/src/agent_cmds.rs`, `crates/plume-cli/src/mcp/inbox_ops.rs`)**:
   - Add `--from <sender>`, `--vip`, and `--has-attachment` flags to `plume ask`.
   - Expose optional `sender` (string), `vip_only` (boolean), and `has_attachment` (boolean) schema properties on `plume_ask_inbox` MCP tool and forward them cleanly in the JSON-RPC payload.

## User Stories

1. As an AI agent calling `plume_ask_inbox(question="invoices", window_hours=72, has_attachment=true)`, I want the daemon's SQLite FTS5 engine to strictly exclude emails older than 72 hours or without attachments so citations are accurate and never stale.
2. As a CLI power user running `plume ask "launch status" --from alice@acme.com --vip --window-hours 168 --json`, I want exact scoped RAG answers directly from the terminal.
3. As a maintainer, I want `CLOSING_CLEANUP_QUEUE[1]` permanently resolved with deterministic Rust store, daemon RPC, and CLI/MCP tests.

## Testing Decisions

- **Store Tests (`crates/plume-store/src/ops/tests/rag_filter_tests.rs`)**: Verify `since_ts` cutoff, case-insensitive `sender` match (with LIKE wildcard escaping), `vip_only` join against `sender_preferences`, `has_attachment` filter, combined filters, and empty-result behavior across both FTS5 hit and recency fallback paths.
- **Daemon RPC Tests (`crates/plume-daemon/src/rpc/tests/ai_briefing_filter_tests.rs`)**: Verify `ai.ask_inbox` in demo mode honors `window_hours`, `sender`, `vip_only`, and `has_attachment`, clamps out-of-range `window_hours`, and preserves backward compatibility when optional fields are omitted.
- **CLI & MCP Tests (`crates/plume-cli/src/mcp/inbox_ops_tests.rs`)**: Verify `plume_ask_inbox` schema exposes `sender`, `vip_only`, `has_attachment` and forwards them alongside `window_hours`, and verify `plume ask` CLI arg parsing for `--from`, `--vip`, and `--has-attachment`.

## Out of Scope

- Changing Swift UI (`InboxBriefingSheet+AskInbox.swift` already has client-side scope chips and remains untouched).
- Adding external vector embeddings.
