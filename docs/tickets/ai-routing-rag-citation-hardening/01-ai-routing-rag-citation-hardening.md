# Ticket 01: Rust AI Scenario Routing Closure & Pinned RAG Citation Recall Hardening

- **ID**: `ai-routing-rag-citation-hardening-01`
- **Spec**: `docs/specs/ai-routing-rag-citation-hardening.md`
- **Type**: Cleanup / Backend Hardening (`is_cleanup: true`)
- **Owned Paths** (strictly confine edits to these files):
  - `crates/plume-store/src/ops/rag.rs`
  - `crates/plume-store/src/lib.rs`
  - `crates/plume-daemon/src/rpc/mod.rs`
  - `crates/plume-daemon/src/rpc/ai_briefing.rs`
  - `crates/plume-daemon/src/rpc/ai_briefing_rag.rs` *(new)*
  - `crates/plume-daemon/src/rpc/ai_batch.rs`
  - `crates/plume-daemon/src/rpc/ai_parse_search.rs`
  - `crates/plume-daemon/src/rpc/rules.rs`

## Scope & Implementation Checklist

### Part A — Direct SQLite Pinned Citation Fetch (`plume-store`)
1. In `crates/plume-store/src/ops/rag.rs`:
   - Add `pub fn fetch_rag_candidates_by_ids(conn: &mut Connection, message_ids: &[MessageId], filter: &RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>`.
   - Deduplicate non-empty trimmed IDs (cap at 8); return `Ok(Vec::new())` if empty.
   - Reuse `append_rag_filter_clauses(filter, &mut bind_vals)` and `deduped_visible_rag_messages_cte(&filter_clause)` so Trash/Draft/Junk exclusions and active scope filters (`account_id`, `since_ts`, `sender`, `vip_only`, `has_attachment`) are enforced identically to standard RAG search.
   - Append `AND id IN (?...)` placeholders, query using `map_rag_candidate`, call `attach_rag_attachment_names`, and sort the resulting `Vec<RagEmailCandidate>` to preserve the caller's requested `message_ids` order.
2. In `crates/plume-store/src/lib.rs`:
   - Add `StoreHandle::fetch_rag_candidates_by_ids(&self, message_ids: Vec<MessageId>, filter: RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>` delegating to `ops::fetch_rag_candidates_by_ids`.

### Part B — Extract `ai_briefing_rag.rs` & Wire Pinned Recall + Scenario Routing (`plume-daemon`)
3. In `crates/plume-daemon/src/rpc/mod.rs`:
   - Declare `mod ai_briefing_rag;` alongside `mod ai_briefing;`.
4. Create `crates/plume-daemon/src/rpc/ai_briefing_rag.rs`:
   - Move `CROSS_LANGUAGE_DOMAIN_PAIRS`, `is_follow_up_like_question`, and `expand_cross_language_rag_query` from `ai_briefing.rs` (keep `pub(crate) fn expand_cross_language_rag_query` re-exported or imported in `ai_briefing.rs` so existing module visibility stays intact).
   - Add `pub(super) fn count_entity_keywords(question: &str) -> usize`.
   - Add `pub(super) fn collect_pinned_cited_ids(history: &[AiAskHistoryTurn], max_ids: usize) -> Vec<MessageId>` (walks last 2 turns in reverse order, deduplicating non-empty IDs up to `max_ids`).
   - Add `pub(super) fn merge_pinned_rag_candidates(pinned: Vec<RagEmailCandidate>, retrieved: Vec<RagEmailCandidate>, prioritize_pinned: bool, max_total: usize) -> Vec<RagEmailCandidate>` (deduplicates by `message_id`, orders pinned first when `prioritize_pinned` is true, caps at `max_total`).
5. In `crates/plume-daemon/src/rpc/ai_briefing.rs`:
   - Import helpers from `super::ai_briefing_rag` (and keep `#[cfg(test)] pub(crate) use super::ai_briefing_rag::expand_cross_language_rag_query;` if any tests reference `ai_briefing::expand_cross_language_rag_query`).
   - In `handle_ai_daily_briefing`:
     - Compute `let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(AiScenario::Analysis);`
     - Resolve `output_lang` via `effective_ai.resolved_output_language(p.locale.as_deref())`.
     - Update `build_briefing_cache_key` to fingerprint `&effective_ai` and `temp_override` (e.g., `t:{:.2}` or `t:default`) so scenario route overrides invalidate stale cached briefings.
     - Construct client with `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis)`.
   - In `handle_ai_ask_inbox`:
     - Compute `let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Analysis);`
     - Resolve `output_lang` via `effective_ai.resolved_output_language(p.locale.as_deref())`.
     - Collect `pinned_ids = collect_pinned_cited_ids(&p.conversation_history, 6)`. If non-empty, fetch `pinned_candidates` via `state.store.fetch_rag_candidates_by_ids(pinned_ids, filter.clone()).await.unwrap_or_default()`.
     - Merge `pinned_candidates` and `retrieved` via `merge_pinned_rag_candidates(pinned_candidates, retrieved, is_follow_up_like_question(question, count_entity_keywords(question)), 12)`.
     - Construct client with `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis)`.

### Part C — Wire `AiClient::for_scenario` in `ai_batch.rs`, `ai_parse_search.rs`, `rules.rs`
6. In `crates/plume-daemon/src/rpc/ai_batch.rs`:
   - Determine scenario from `mode`: `let scenario = if mode == "triage" { AiScenario::Triage } else { AiScenario::Analysis };`.
   - Compute `let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario);`.
   - Resolve `output_lang` via `effective_ai.resolved_output_language(p.output_language.as_deref())`.
   - Update `build_batch_cache_key` to take `&effective_ai`, `scenario`, and `temp_override` so changing scenario routing invalidates stale batch caches.
   - Replace `AiClient::new(...)` with `AiClient::for_scenario(&settings.ai, api_key, scenario)`.
7. In `crates/plume-daemon/src/rpc/ai_parse_search.rs`:
   - Compute `let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);`.
   - Resolve `output_lang` via `effective_ai.resolved_output_language(p.locale.as_deref())`.
   - Replace `AiClient::new(...)` with `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage)`.
8. In `crates/plume-daemon/src/rpc/rules.rs`:
   - In `handle_ai_parse_rule`, compute `let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);`.
   - Resolve `output_lang` via `effective_ai.resolved_output_language(p.target_language.as_deref())`.
   - Replace `AiClient::new(...)` with `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage)`.

## Verification (High-Speed Mode — No Unit Tests)
- Do **not** write or execute unit test suites (`cargo test`).
- Verify strictly with:
  1. `bash scripts/check-file-lines.sh` (confirm every touched/new `.rs` file is `<= 800` lines)
  2. `cargo check --workspace` (zero errors, zero warnings in touched files)
