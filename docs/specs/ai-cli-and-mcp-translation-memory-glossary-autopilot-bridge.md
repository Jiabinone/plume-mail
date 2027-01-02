# CLI & MCP Translation Memory, SQLite Glossary, Autopilot & Resilience Bridge

## Problem & Motivation
The Rust daemon (`crates/plume-daemon`) and `plume-protocol` already provide complete, battle-tested JSON-RPC endpoints for four high-value AI & translation subsystems:
1. **SQLite Translation Glossary**: `ai.glossary_list`, `ai.glossary_upsert`, `ai.glossary_delete`, `ai.glossary_match_preview`
2. **Translation Memory Cache Audit & Purge**: `ai.translation_memory_summary`, `ai.translation_memory_list`, `ai.translation_memory_delete`, `ai.translation_memory_purge`
3. **AI Autopilot & Daily Budget Guard**: `ai.autopilot_status`, `ai.autopilot_dry_run`, `ai.autopilot_run_now`, `ai.autopilot_reset_log`
4. **AI Multi-Provider Resilience & Circuit Breaker**: `ai.resilience_status`, `ai.test_fallback`, `ai.reset_circuit`

However, `crates/plume-cli` and the MCP server currently expose **none** of these RPCs. Terminal users, shell automation workflows, and external AI coding/productivity agents connected over MCP cannot inspect or update terminology rules, audit or purge stale translations, dry-run/trigger background autopilot pre-translation, or check provider fallback circuit health.

## Goals
1. **CLI Subcommand Groups (`plume ai ...`)**:
   - Extend `AiAction` in `crates/plume-cli/src/ai_cmd.rs` with 4 cleanly organized subcommand enums implemented in `crates/plume-cli/src/ai_ops_cmd.rs` and formatted in `crates/plume-cli/src/ai_ops_format.rs`:
     - `plume ai glossary <list|upsert|delete|match-preview>`
     - `plume ai memory <summary|list|delete|purge>`
     - `plume ai autopilot <status|dry-run|run-now|reset-log>`
     - `plume ai resilience <status|test-fallback|reset-circuit>`
   - Full `--json` parity plus crisp human-readable terminal rendering (aligned tables, counts, language breakdowns, budget meters, and circuit states).
2. **MCP Server Tools & Live Resources (`crates/plume-cli/src/mcp/ai_ops_bridge.rs`)**:
   - Expose 14 strictly-typed MCP tools with `additionalProperties: false` and proper `ToolTier` governance (respecting `--allow-triage` safety boundary):
     - **ReadOnly**:
       - `plume_ai_glossary_list`
       - `plume_ai_glossary_match_preview`
       - `plume_ai_translation_memory_summary`
       - `plume_ai_translation_memory_list`
       - `plume_ai_autopilot_status`
       - `plume_ai_autopilot_dry_run`
       - `plume_ai_resilience_status`
       - `plume_ai_resilience_test_fallback`
     - **Triage** (requires `--allow-triage`):
       - `plume_ai_glossary_upsert`
       - `plume_ai_glossary_delete`
       - `plume_ai_translation_memory_delete`
       - `plume_ai_translation_memory_purge`
       - `plume_ai_autopilot_run_now`
       - `plume_ai_resilience_reset_circuit`
   - Expose 3 read-only live MCP resources:
     - `plume://ai/glossary` -> calls `ai.glossary_list`
     - `plume://ai/translation-memory` -> calls `ai.translation_memory_summary`
     - `plume://ai/autopilot-status` -> calls `ai.autopilot_status`
   - Wired cleanly via `crates/plume-cli/src/mcp/mod.rs` and `crates/plume-cli/src/mcp/inbox_ops.rs` (zero edits to `crates/plume-cli/src/mcp/tools.rs`, `crates/plume-protocol`, `crates/plume-ai`, or `crates/plume-daemon`).

## Architecture & Redlines
- Strict `#![forbid(unsafe_code)]` across all new and edited files.
- Reuses existing `plume_protocol` parameter types directly (`TranslationGlossaryListParams`, `TranslationGlossaryUpsertParams`, `TranslationGlossaryUpsertItem`, `TranslationGlossaryDeleteParams`, `TranslationGlossaryMatchPreviewParams`, `TranslationMemoryListParams`, `TranslationMemoryDeleteParams`, `TranslationMemoryPurgeParams`, `AiAutopilotRunNowParams`, `AiTestFallbackParams`) so serialization stays 100% schema-locked to the daemon.
- Every new file strictly ≤ 550 lines; all edited files (`ai_cmd.rs`, `lib.rs`, `mcp/mod.rs`, `mcp/inbox_ops.rs`) remain well below 800 lines.
