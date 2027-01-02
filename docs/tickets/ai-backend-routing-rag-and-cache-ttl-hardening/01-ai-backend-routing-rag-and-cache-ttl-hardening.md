# Ticket: ai-backend-routing-rag-and-cache-ttl-hardening-01

## Context & Goal
Close three backend AI reliability & hygiene items from `CLOSING_CLEANUP_QUEUE` in pure Rust (`plume-store` + `plume-daemon`):
1. Wire `AiClient::for_scenario` and scenario-resolved config/cache keys across `ai_briefing.rs`, `ai_batch.rs`, `ai_parse_search.rs`, `rules.rs`, and `sync_folder.rs`.
2. Add direct SQLite `fetch_rag_candidates_by_ids` hydration and pinned citation merging for multi-turn Ask My Inbox follow-ups, extracting RAG helpers out of 785-line `ai_briefing.rs` into `ai_briefing_rag.rs`.
3. Add a periodic hourly SQLite `ai_cache` TTL sweeper (`purge_expired_ai_cache`) in `plume-store` + `plume-daemon/src/scheduler.rs` so expired `tr:nl_digest:*` and stale AI/translation KV rows are automatically pruned outside `--demo` mode.

Reference spec: `docs/specs/ai-backend-routing-rag-and-cache-ttl-hardening.md`

## Owned Paths (Strict)
- `crates/plume-store/src/ops/rag.rs`
- `crates/plume-store/src/ops/temp_mail_and_settings.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-store/src/store_productivity.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `crates/plume-daemon/src/rpc/ai_briefing_rag.rs` *(new)*
- `crates/plume-daemon/src/rpc/ai_briefing.rs`
- `crates/plume-daemon/src/rpc/ai_batch.rs`
- `crates/plume-daemon/src/rpc/ai_parse_search.rs`
- `crates/plume-daemon/src/rpc/rules.rs`
- `crates/plume-daemon/src/rpc/sync_folder.rs`
- `crates/plume-daemon/src/scheduler.rs`

## Implementation Checklist

### Part 1: Complete `AiClient::for_scenario` Scenario Routing
1. **`crates/plume-daemon/src/rpc/ai_briefing.rs`**:
   - Import `AiScenario` from `plume_core`.
   - Update `build_briefing_cache_key` to accept `effective_ai: &plume_core::AiConfig` and `temp_override: Option<f32>` (including temperature fingerprint in the key) instead of raw `settings.ai`.
   - In `handle_ai_daily_briefing`: resolve `let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(AiScenario::Analysis);`, compute `output_lang` from `effective_ai.resolved_output_language(p.locale.as_deref())`, pass `(&effective_ai, temp_override)` to `build_briefing_cache_key`, and construct `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis)`.
   - In `handle_ai_ask_inbox`: resolve `let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Analysis);`, compute `output_lang` from `effective_ai.resolved_output_language(p.locale.as_deref())`, and construct `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Analysis)`.
2. **`crates/plume-daemon/src/rpc/ai_batch.rs`**:
   - Import `AiScenario` from `plume_core`.
   - Choose `let scenario = if mode == "triage" { AiScenario::Triage } else { AiScenario::Analysis };`.
   - Resolve `let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario);`, compute `output_lang` from `effective_ai.resolved_output_language(p.output_language.as_deref())`, update `build_batch_cache_key` to include `effective_ai`, `scenario`, and `temp_override`, and construct `AiClient::for_scenario(&settings.ai, api_key, scenario)`.
   - Keep existing `--demo` `ui_locale` fallback untouched when `!settings.ai.is_configured()`.
3. **`crates/plume-daemon/src/rpc/ai_parse_search.rs`**:
   - Import `AiScenario` from `plume_core`.
   - Resolve `let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);`, compute `output_lang` from `effective_ai.resolved_output_language(p.locale.as_deref())`, and construct `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage)`.
4. **`crates/plume-daemon/src/rpc/rules.rs`**:
   - Import `AiScenario` from `plume_core`.
   - Resolve `let (effective_ai, _) = settings.ai.resolved_for_scenario(AiScenario::Triage);`, compute `output_lang` from `effective_ai.resolved_output_language(p.target_language.as_deref())`, and construct `AiClient::for_scenario(&settings.ai, api_key, AiScenario::Triage)`.
5. **`crates/plume-daemon/src/rpc/sync_folder.rs`**:
   - In the gray-zone AI OTP fallback task (~line 508), replace `AiClient::new(ai_cfg, api_key)` with `AiClient::for_scenario(&ai_cfg, api_key, plume_core::AiScenario::Triage)`.

### Part 2: Pinned `cited_message_ids` RAG Recall & `ai_briefing_rag.rs` Extraction
1. **`crates/plume-store/src/ops/rag.rs`**:
   - Implement `pub fn fetch_rag_candidates_by_ids(conn: &mut Connection, message_ids: &[MessageId], filter: &RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>`:
     - Trim & deduplicate `message_ids`, keep at most `8`; return `Ok(Vec::new())` if empty.
     - Build `bind_vals`, `filter_clause = append_rag_filter_clauses(filter, &mut bind_vals)`, and parameterized `id IN (?...)` placeholders.
     - Query using `deduped_visible_rag_messages_cte(&filter_clause)` + `WHERE rn = 1 AND id IN (...)` mapped through `map_rag_candidate`, then hydrate attachment names via `attach_rag_attachment_names`.
     - Preserve the caller's requested ID order (newest cited turn first).
2. **`crates/plume-store/src/lib.rs`**:
   - Add `StoreHandle::fetch_rag_candidates_by_ids(&self, message_ids: Vec<MessageId>, filter: RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>` delegating to `ops::fetch_rag_candidates_by_ids`.
3. **`crates/plume-daemon/src/rpc/mod.rs` & `crates/plume-daemon/src/rpc/ai_briefing_rag.rs` (new)**:
   - Declare `mod ai_briefing_rag;` in `crates/plume-daemon/src/rpc/mod.rs`.
   - Move `CROSS_LANGUAGE_DOMAIN_PAIRS`, `is_follow_up_like_question`, and `expand_cross_language_rag_query` (plus any private helpers they exclusively use) from `ai_briefing.rs` into `ai_briefing_rag.rs` with `#![forbid(unsafe_code)]`.
   - Add `collect_pinned_cited_ids(history: &[AiAskHistoryTurn], max_ids: usize) -> Vec<MessageId>` and `merge_pinned_rag_candidates(pinned: Vec<RagEmailCandidate>, retrieved: Vec<RagEmailCandidate>, prioritize_pinned: bool, max_total: usize) -> Vec<RagEmailCandidate>` in `ai_briefing_rag.rs`.
   - Wire both into `handle_ai_ask_inbox` in `crates/plume-daemon/src/rpc/ai_briefing.rs` so deictic follow-ups prioritize pinned cited messages and non-follow-ups append unrepresented pinned context up to 12 total candidates.

### Part 3: Periodic SQLite `ai_cache` TTL Sweeper
1. **`crates/plume-store/src/ops/temp_mail_and_settings.rs`**:
   - Add `pub fn purge_expired_ai_cache(conn: &mut Connection, now_ts: i64, short_ttl_secs: i64, default_ttl_secs: i64) -> StoreResult<usize>` deleting:
     - short-TTL rows (`cache_key LIKE 'tr:nl_digest:%' OR kind IN ('ai.daily_briefing', 'ai.batch_analyze')`) where `created_at_ts <= now_ts.saturating_sub(short_ttl_secs)`
     - general rows where `created_at_ts <= now_ts.saturating_sub(default_ttl_secs)`
2. **`crates/plume-store/src/store_productivity.rs`**:
   - Add `pub async fn purge_expired_ai_cache(&self, now_ts: i64, short_ttl_secs: i64, default_ttl_secs: i64) -> StoreResult<usize>`.
3. **`crates/plume-daemon/src/scheduler.rs`**:
   - Add `static LAST_AI_CACHE_SWEEP_TS: std::sync::atomic::AtomicI64 = AtomicI64::new(0);` and a helper `maybe_purge_expired_ai_cache(state: &Arc<DaemonState>, now: i64)` invoked from `process_scheduler_tick`.
   - Skip when `state.config.demo_mode` is `true` or when `now.saturating_sub(last) < 3600`; otherwise atomically update timestamp and invoke `state.store.purge_expired_ai_cache(now, 24 * 3600, 14 * 24 * 3600).await`.

## Constraints & Delivery Rules (Zero-Compile Fast-Dev Mode)
- Strictly preserve `#![forbid(unsafe_code)]` in every Rust file.
- Keep EVERY modified and newly created `.rs` file strictly `<= 800` lines (verify with `wc -l` only; do NOT run `scripts/check-file-lines.sh`).
- **STRICT ZERO-COMPILE / ZERO-TEST RULE**: Do NOT write unit tests, do NOT run `cargo test`, `cargo clippy`, `cargo check`, or `scripts/check-file-lines.sh`. Carefully self-audit all imports, borrow-checker lifetimes, types, and function signatures before committing and exporting the bundle.
