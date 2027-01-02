# Spec: Rust AI Scenario Routing Closure & Pinned RAG Citation Recall Hardening

## Background & Goals
Following the delivery of `ai-routing-and-observability-studio-01` and `ask-inbox-conversational-rag-and-bilingual-citations-01`, two high-leverage backend gaps remain in `CLOSING_CLEANUP_QUEUE`:

1. **Incomplete multi-scenario AI routing & telemetry attribution**: Four daemon RPC handlers (`ai_briefing.rs`, `ai_batch.rs`, `ai_parse_search.rs`, and `rules.rs`) still instantiate `AiClient::new(settings.ai.clone(), api_key)`, bypassing the user's configured per-scenario overrides (model, reasoning effort, temperature, output language) and recording telemetry under `AiScenario::General` instead of `AiScenario::Analysis` or `AiScenario::Triage`.
2. **Deictic multi-turn Ask My Inbox recall gap**: When a user asks a short follow-up question in Ask My Inbox (e.g., *"What is the exact payment deadline in that contract?"* or *"那封邮件里的具体付款截止日期是多少？"*), anchor keyword fusion alone can miss previously cited emails whose wording does not overlap with the follow-up. Directly fetching prior-turn `cited_message_ids` from SQLite under the active `RagRetrievalFilter` guarantees continuity.
3. **File-size headroom hygiene**: `crates/plume-daemon/src/rpc/ai_briefing.rs` is currently 785 lines (near the 800-line ceiling). Extracting its RAG query expansion and pinned-citation merging helpers into a sibling module `ai_briefing_rag.rs` prevents redline pressure while keeping the daemon cleanly modular.

## Functional Design

### 1. Complete `AiClient::for_scenario` Wiring Across Daemon RPC Handlers
Every AI RPC endpoint below must resolve its scenario config via `let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario)` and construct `AiClient::for_scenario(&settings.ai, api_key, scenario)`:

| RPC Handler | File | `AiScenario` | Additional Requirements |
| --- | --- | --- | --- |
| `handle_ai_daily_briefing` | `crates/plume-daemon/src/rpc/ai_briefing.rs` | `AiScenario::Analysis` | Resolve output language via `effective_ai.resolved_output_language(p.locale.as_deref())`; include `effective_ai` + `temp_override` in `build_briefing_cache_key` so changing the `Analysis` route invalidates stale cached briefings. |
| `handle_ai_ask_inbox` | `crates/plume-daemon/src/rpc/ai_briefing.rs` | `AiScenario::Analysis` | Resolve output language via `effective_ai.resolved_output_language(p.locale.as_deref())`. |
| `handle_ai_batch_analyze` | `crates/plume-daemon/src/rpc/ai_batch.rs` | `AiScenario::Triage` when `mode == "triage"`, else `AiScenario::Analysis` (`"brief"` / `"compare"`) | Resolve output language via `effective_ai.resolved_output_language(p.output_language.as_deref())`; include `effective_ai`, `scenario`, and `temp_override` in `build_batch_cache_key`. |
| `handle_ai_parse_search` | `crates/plume-daemon/src/rpc/ai_parse_search.rs` | `AiScenario::Triage` | Resolve output language via `effective_ai.resolved_output_language(p.locale.as_deref())`. |
| `handle_ai_parse_rule` | `crates/plume-daemon/src/rpc/rules.rs` | `AiScenario::Triage` | Resolve output language via `effective_ai.resolved_output_language(p.target_language.as_deref())`. |

All existing `--demo` fallback paths remain intact and deterministic when `!settings.ai.is_configured() && state.config.demo_mode`.

### 2. Direct SQLite Pinned `cited_message_ids` Hydration for Multi-Turn Ask My Inbox
1. **`plume-store` (`crates/plume-store/src/ops/rag.rs` & `crates/plume-store/src/lib.rs`)**:
   - Add `pub fn fetch_rag_candidates_by_ids(conn: &mut Connection, message_ids: &[MessageId], filter: &RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>` in `crates/plume-store/src/ops/rag.rs`:
     - Deduplicates and trims non-empty `message_ids`, capped at 8 IDs.
     - Returns `Ok(Vec::new())` immediately if empty.
     - Queries using the exact same `deduped_visible_rag_messages_cte(&filter_clause)` (which enforces `VISIBLE_RAG_MESSAGE_WHERE` — excluding Trash/Draft/Junk — plus active `account_id`, `since_ts`, `sender`, `vip_only`, and `has_attachment` predicates) filtered by `WHERE rn = 1 AND id IN (?...)`.
     - Hydrates `attachment_names` via `attach_rag_attachment_names`.
     - Preserves the caller's requested ID priority order (newest cited turn first).
   - Expose `pub async fn fetch_rag_candidates_by_ids(&self, message_ids: Vec<MessageId>, filter: RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>` on `StoreHandle` in `crates/plume-store/src/lib.rs`.
2. **`plume-daemon` (`crates/plume-daemon/src/rpc/ai_briefing_rag.rs` & `ai_briefing.rs`)**:
   - Move `CROSS_LANGUAGE_DOMAIN_PAIRS`, `is_follow_up_like_question`, and `expand_cross_language_rag_query` out of `ai_briefing.rs` into new sibling module `crates/plume-daemon/src/rpc/ai_briefing_rag.rs` (registered via `mod ai_briefing_rag;` in `crates/plume-daemon/src/rpc/mod.rs`).
   - Add `collect_pinned_cited_ids(history: &[AiAskHistoryTurn], max_ids: usize) -> Vec<MessageId>`: walks the last 2 turns in reverse order (`history.iter().rev().take(2)`), deduplicating non-empty `cited_message_ids` up to `max_ids` (default `6`).
   - Add `merge_pinned_rag_candidates(pinned: Vec<RagEmailCandidate>, retrieved: Vec<RagEmailCandidate>, prioritize_pinned: bool, max_total: usize) -> Vec<RagEmailCandidate>`:
     - Deduplicates by `message_id`.
     - When `prioritize_pinned` is `true` (follow-up question detected), places pinned candidates ahead of newly retrieved ones so the LLM and `--demo` builder always see the referenced emails first; otherwise places newly retrieved candidates first and appends unrepresented pinned candidates, capped at `max_total` (`12`).
   - In `handle_ai_ask_inbox`:
     - Extract `pinned_ids = collect_pinned_cited_ids(&p.conversation_history, 6)`.
     - Fetch `pinned_candidates` via `state.store.fetch_rag_candidates_by_ids(pinned_ids, filter.clone()).await` when non-empty (falling back to empty Vec on non-fatal fetch miss rather than failing the request).
     - Merge with `retrieve_inbox_rag_context_filtered(...)` using `prioritize_pinned = is_follow_up_like_question(question, current_entity_count)`.

## Non-Goals & Redlines
- Strictly preserve `#![forbid(unsafe_code)]` across all Rust crates.
- Do not modify existing JSON-RPC wire schemas or break any existing Swift client decoders.
- Keep every modified and newly created `.rs` file strictly `<= 800` lines.
- High-speed delivery mode: do not add or run unit test suites; verify via `bash scripts/check-file-lines.sh` and `cargo check --workspace`.
