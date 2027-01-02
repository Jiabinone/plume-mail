# Spec: Rust AI Scenario Routing Closure, Pinned RAG Citation Recall & AI KV Cache TTL Sweeper

## Background & Goals
Three high-leverage backend cleanup items remain in `CLOSING_CLEANUP_QUEUE` across Plume Mail's Rust engine (`plume-store` and `plume-daemon`):

1. **Incomplete multi-scenario AI routing & telemetry attribution**: Five daemon AI call sites (`ai_briefing.rs`, `ai_batch.rs`, `ai_parse_search.rs`, `rules.rs`, and the gray-zone OTP fallback in `sync_folder.rs`) still instantiate `AiClient::new(...)`, bypassing per-scenario overrides (model, reasoning effort, temperature, output language) configured in Settings -> AI and misattributing telemetry to `AiScenario::General`.
2. **Deictic multi-turn Ask My Inbox recall gap & `ai_briefing.rs` line-count headroom**: Short follow-up questions in Ask My Inbox (e.g. *"What is the exact payment deadline in that contract?"* / *"那封邮件里的具体付款截止日期是多少？"*) can miss previously cited emails when keywords do not overlap. Directly fetching prior-turn `cited_message_ids` from SQLite under the active `RagRetrievalFilter` preserves multi-turn grounding. Simultaneously extracting RAG query/pinning helpers out of 785-line `ai_briefing.rs` into `ai_briefing_rag.rs` eliminates line-limit pressure.
3. **Unbounded `ai_cache` SQLite growth**: Multiple AI studios (`NewsletterCrossIssueDigestSheetView`, `AttachmentAiStudioSheetView`, inbox inline translation, daily briefing, batch analysis) share the SQLite `ai_cache` table (`cache_key`, `kind`, `content_json`, `created_at_ts`). Without periodic TTL sweeping in `plume-daemon`, expired `tr:nl_digest:*`, `tr:att_*`, and stale cache entries accumulate indefinitely.

## Functional Design

### 1. Complete `AiClient::for_scenario` Wiring Across Daemon RPC & Sync Handlers
Every remaining backend AI call site must resolve scenario settings via `let (effective_ai, temp_override) = settings.ai.resolved_for_scenario(scenario)` and build `AiClient::for_scenario(&settings.ai, api_key, scenario)`:

| Call Site | File | `AiScenario` | Additional Requirements |
| --- | --- | --- | --- |
| `handle_ai_daily_briefing` | `crates/plume-daemon/src/rpc/ai_briefing.rs` | `AiScenario::Analysis` | Resolve output language via `effective_ai.resolved_output_language(p.locale.as_deref())`; include `effective_ai` + `temp_override` in `build_briefing_cache_key` so changing the `Analysis` route invalidates stale cached briefings. |
| `handle_ai_ask_inbox` | `crates/plume-daemon/src/rpc/ai_briefing.rs` | `AiScenario::Analysis` | Resolve output language via `effective_ai.resolved_output_language(p.locale.as_deref())`. |
| `handle_ai_batch_analyze` | `crates/plume-daemon/src/rpc/ai_batch.rs` | `AiScenario::Triage` when `mode == "triage"`, else `AiScenario::Analysis` (`"brief"` / `"compare"`) | Resolve output language via `effective_ai.resolved_output_language(p.output_language.as_deref())`; include `effective_ai`, `scenario`, and `temp_override` in `build_batch_cache_key`. Preserve existing `--demo` `ui_locale` cascade when `!settings.ai.is_configured()`. |
| `handle_ai_parse_search` | `crates/plume-daemon/src/rpc/ai_parse_search.rs` | `AiScenario::Triage` | Resolve output language via `effective_ai.resolved_output_language(p.locale.as_deref())`. |
| `handle_ai_parse_rule` | `crates/plume-daemon/src/rpc/rules.rs` | `AiScenario::Triage` | Resolve output language via `effective_ai.resolved_output_language(p.target_language.as_deref())`. |
| Gray-zone AI OTP fallback | `crates/plume-daemon/src/rpc/sync_folder.rs` | `AiScenario::Triage` | Construct `AiClient::for_scenario(&ai_cfg, api_key, AiScenario::Triage)`. |

All existing `--demo` deterministic fallbacks stay intact when `!settings.ai.is_configured() && state.config.demo_mode`.

### 2. Direct SQLite Pinned `cited_message_ids` Hydration for Multi-Turn Ask My Inbox
1. **`crates/plume-store/src/ops/rag.rs` & `crates/plume-store/src/lib.rs`**:
   - Add `pub fn fetch_rag_candidates_by_ids(conn: &mut Connection, message_ids: &[MessageId], filter: &RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>` in `crates/plume-store/src/ops/rag.rs`:
     - Deduplicate and trim non-empty `message_ids`, capped at `8`.
     - Return `Ok(Vec::new())` immediately if empty.
     - Query via the exact same `deduped_visible_rag_messages_cte(&filter_clause)` (enforcing `VISIBLE_RAG_MESSAGE_WHERE` — excluding Trash/Draft/Junk — plus active `account_id`, `since_ts`, `sender`, `vip_only`, and `has_attachment` predicates) filtered by `WHERE rn = 1 AND id IN (?...)`.
     - Hydrate `attachment_names` via `attach_rag_attachment_names`.
     - Re-order returned rows to match the caller's requested ID priority order (most recent cited turn first).
   - Expose `pub async fn fetch_rag_candidates_by_ids(&self, message_ids: Vec<MessageId>, filter: RagRetrievalFilter) -> StoreResult<Vec<RagEmailCandidate>>` on `StoreHandle` in `crates/plume-store/src/lib.rs`.
2. **`crates/plume-daemon/src/rpc/ai_briefing_rag.rs` (new) & `crates/plume-daemon/src/rpc/ai_briefing.rs`**:
   - Register `mod ai_briefing_rag;` in `crates/plume-daemon/src/rpc/mod.rs`.
   - Move `CROSS_LANGUAGE_DOMAIN_PAIRS`, `is_follow_up_like_question`, and `expand_cross_language_rag_query` out of `ai_briefing.rs` into `ai_briefing_rag.rs`.
   - Add `pub(super) fn collect_pinned_cited_ids(history: &[AiAskHistoryTurn], max_ids: usize) -> Vec<MessageId>`: walks the last 2 turns in reverse (`history.iter().rev().take(2)`), deduplicating trimmed non-empty `cited_message_ids` up to `max_ids` (default `6`).
   - Add `pub(super) fn merge_pinned_rag_candidates(pinned: Vec<RagEmailCandidate>, retrieved: Vec<RagEmailCandidate>, prioritize_pinned: bool, max_total: usize) -> Vec<RagEmailCandidate>`:
     - Deduplicates by `message_id`.
     - When `prioritize_pinned` is `true`, places pinned candidates ahead of newly retrieved ones; otherwise places newly retrieved candidates first and appends unrepresented pinned candidates, capped at `max_total` (`12`).
   - In `handle_ai_ask_inbox`:
     - Extract `pinned_ids = collect_pinned_cited_ids(&p.conversation_history, 6)`.
     - When `!pinned_ids.is_empty()`, call `state.store.fetch_rag_candidates_by_ids(pinned_ids, filter.clone()).await.unwrap_or_default()`.
     - Compute `prioritize_pinned = is_follow_up_like_question(question, current_entity_count)` and merge with `retrieve_inbox_rag_context_filtered(...)` via `merge_pinned_rag_candidates(..., 12)`.

### 3. Periodic SQLite `ai_cache` TTL Sweeper
1. **`crates/plume-store/src/ops/temp_mail_and_settings.rs` & `crates/plume-store/src/store_productivity.rs`**:
   - Add `pub fn purge_expired_ai_cache(conn: &mut Connection, now_ts: i64, short_ttl_secs: i64, default_ttl_secs: i64) -> StoreResult<usize>` in `crates/plume-store/src/ops/temp_mail_and_settings.rs`:
     - Short-lived digest/studio KV rows (`cache_key LIKE 'tr:nl_digest:%' OR kind IN ('ai.daily_briefing', 'ai.batch_analyze')`): delete when `created_at_ts <= now_ts - short_ttl_secs` (default `24 * 3600` = 24 hours).
     - General AI / translation KV rows (including `tr:att_brief:%`, `tr:att_tr:%`, `email_translation`, `ai.summarize`, `ai.translate_stream`, etc.): delete when `created_at_ts <= now_ts - default_ttl_secs` (default `14 * 24 * 3600` = 14 days).
     - Return total deleted row count.
   - Expose `pub async fn purge_expired_ai_cache(&self, now_ts: i64, short_ttl_secs: i64, default_ttl_secs: i64) -> StoreResult<usize>` on `StoreHandle` in `crates/plume-store/src/store_productivity.rs`.
2. **`crates/plume-daemon/src/scheduler.rs`**:
   - Add a lightweight hourly gate using `std::sync::atomic::AtomicI64` (`LAST_AI_CACHE_SWEEP_TS`, interval `3600` seconds) inside `process_scheduler_tick` (skipping when `state.config.demo_mode` is `true` so `--demo` fixtures are never pruned).
   - When due, call `state.store.purge_expired_ai_cache(now, 24 * 3600, 14 * 24 * 3600).await` and log via `tracing::debug!` when `purged > 0`.

## Non-Goals & Redlines
- Strictly preserve `#![forbid(unsafe_code)]` across all Rust crates.
- Zero JSON-RPC wire schema breaking changes.
- Keep every modified and new `.rs` file strictly `<= 800` lines.
- Zero-compile fast-dev mode: do not write unit tests or run `cargo test` / `cargo check` / `scripts/check-file-lines.sh`; all compilation and testing are deferred to the consolidated verification round.
