# Ticket 01: Daemon-Side Scoped Local RAG Filtering (`window_hours`, `sender`, `vip_only`, `has_attachment`)

- **ID**: `rag-time-window-and-daemon-ops-01`
- **Spec**: `docs/specs/rag-time-window-and-daemon-ops.md`
- **Complexity**: `standard`
- **Touches UI**: `false`

## Scope & Owned Files

- Edit `crates/plume-protocol/src/params.rs` (keep ≤ 540 lines)
- Edit `crates/plume-store/src/ops/rag.rs` (keep ≤ 750 lines)
- Edit `crates/plume-store/src/lib.rs` (keep ≤ 710 lines)
- Edit `crates/plume-store/src/ops/tests/mod.rs`
- Create `crates/plume-store/src/ops/tests/rag_filter_tests.rs`
- Edit `crates/plume-daemon/src/rpc/ai_briefing.rs` (keep ≤ 610 lines)
- Edit `crates/plume-daemon/src/rpc/tests/mod.rs`
- Create `crates/plume-daemon/src/rpc/tests/ai_briefing_filter_tests.rs`
- Edit `crates/plume-cli/src/agent_cmds.rs` (keep ≤ 640 lines)
- Edit `crates/plume-cli/src/mcp/inbox_ops.rs` (keep ≤ 450 lines)
- Edit `crates/plume-cli/src/mcp/inbox_ops_tests.rs` (keep ≤ 560 lines)

## Implementation Checklist

1. **Protocol (`crates/plume-protocol/src/params.rs`)**:
   - Extend `AiAskInboxParams` with `#[serde(default)] pub window_hours: Option<u32>`, `#[serde(default)] pub sender: Option<String>`, `#[serde(default)] pub vip_only: Option<bool>`, and `#[serde(default)] pub has_attachment: Option<bool>`.
2. **Store SQLite FTS5 Filtering (`crates/plume-store/src/ops/rag.rs` & `crates/plume-store/src/lib.rs`)**:
   - Add `pub struct RagRetrievalFilter { pub account_id: Option<AccountId>, pub since_ts: Option<i64>, pub sender: Option<String>, pub vip_only: bool, pub has_attachment: bool }`.
   - Build parameterized SQL `WHERE` clauses inside the deduped CTE / query builder for `since_ts`, `sender` (matching `from_addr` or `from_name` case-insensitively with `escape_like`), `vip_only` (`EXISTS` on `sender_preferences` where `is_vip = 1`), and `has_attachment` (`m.has_attachments = 1`).
   - Expose `retrieve_inbox_rag_context_filtered` on `StoreHandle` in `crates/plume-store/src/lib.rs`, delegating existing `retrieve_inbox_rag_context` to it for 100% compatibility.
   - Add `crates/plume-store/src/ops/tests/rag_filter_tests.rs` and register in `crates/plume-store/src/ops/tests/mod.rs`.
3. **Daemon RPC (`crates/plume-daemon/src/rpc/ai_briefing.rs`)**:
   - In `handle_ai_ask_inbox`, clamp `window_hours` to `1..=8760`, compute `since_ts = Utc::now().timestamp() - i64::from(hours) * 3600`, construct `RagRetrievalFilter`, and call `state.store.retrieve_inbox_rag_context_filtered(...)`.
   - Add `crates/plume-daemon/src/rpc/tests/ai_briefing_filter_tests.rs` and register in `crates/plume-daemon/src/rpc/tests/mod.rs`.
4. **CLI & MCP (`crates/plume-cli/src/agent_cmds.rs`, `crates/plume-cli/src/mcp/inbox_ops.rs`, `inbox_ops_tests.rs`)**:
   - Add `--from <sender>`, `--vip`, and `--has-attachment` options to `plume ask` in `agent_cmds.rs` and forward them in the RPC params.
   - Add optional `sender`, `vip_only`, and `has_attachment` properties to `plume_ask_inbox` tool schema and handler in `mcp/inbox_ops.rs`.
   - Add unit tests in `mcp/inbox_ops_tests.rs` verifying the new schema fields, parameter forwarding, and clamping.

## Verification

- Run `bash scripts/check-file-lines.sh`
- Run `cargo clippy -p plume-protocol -p plume-store -p plume-daemon -p plume-cli --all-targets -- -D warnings`
- Run `cargo test -p plume-protocol -p plume-store -p plume-daemon -p plume-cli rag_filter ai_briefing_filter inbox_ops`
