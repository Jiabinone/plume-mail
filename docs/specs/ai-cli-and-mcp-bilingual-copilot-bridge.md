# Rust CLI & MCP Server AI Translation, Glossary, Classification, Batch Intelligence & Telemetry Bridge

## 1. Problem & Opportunity
Plume Mail's Rust daemon (`plume-daemon`) already exposes a rich suite of Responses API / Chat Completions / local-CLI powered AI RPC endpoints (`ai.summarize`, `ai.translate`, `ai.translate_text`, `ai.extract_todos`, `ai.draft_reply`, `ai.classify_message`, `ai.batch_analyze`, `ai.parse_search`, `ai.digest_subscriptions`, `ai.telemetry_summary`), including structured translation tone and domain glossary preservation (`TranslationGlossaryParam`).

However, both the terminal CLI (`crates/plume-cli`) and the MCP server (`plume mcp`) expose only a tiny fraction of this intelligence:
- `plume ai` currently has only 4 barebones subcommands (`summarize`, `translate`, `todos`, `reply`), lacks `--output-lang`, lacks `translate-text` (with `--tone` & `--glossary source=target`), lacks `classify`, `batch`, `parse-search`, `digest-subs`, and `telemetry`, and dumps raw JSON instead of clean bilingual terminal output when `--json` is not passed.
- `plume mcp` currently exposes only `plume_daily_briefing` and `plume_ask_inbox` for AI. External AI coding & productivity agents (Claude Desktop, Cursor, Antigravity, OpenCode) connected to Plume Mail via MCP cannot translate messages or arbitrary text with glossary preservation, summarize threads/messages in a target language, extract todos, classify priority, run multi-message cross-language batch comparison, draft cross-language replies, or inspect AI token/latency telemetry (`plume://ai/telemetry`).

## 2. Goals & Non-Goals
### Goals
1. **Rich `plume ai` CLI Subcommand Suite (`crates/plume-cli/src/ai_cmd.rs` + `ai_format.rs`)**:
   - Extract `AiAction` out of `commands.rs` (reducing `commands.rs` from 777 lines to ~720 lines, well below the 800-line redline) into `crates/plume-cli/src/ai_cmd.rs`.
   - Upgrade existing subcommands with `--output-lang` (`-o`) support:
     - `plume ai summarize <message_id> [--output-lang <lang>]`
     - `plume ai translate <message_id> [--lang <lang>]`
     - `plume ai todos <message_id> [--output-lang <lang>]`
     - `plume ai reply <message_id> [--instruction <text>] [--output-lang <lang>]`
   - Add 5 high-leverage new subcommands:
     - `plume ai translate-text [--subject <text>] --body <text> [--lang <lang>] [--tone <tone>] [--glossary <src=dst> ...]` (parses repeatable `source=target` or `source=target:note` glossary pairs into `TranslationGlossaryParam`, calling `ai.translate_text`).
     - `plume ai classify <message_id> [--output-lang <lang>]` (calls `ai.classify_message`).
     - `plume ai batch <message_id>... [--mode executive_brief|compare_facts|triage_actions] [--output-lang <lang>] [--force-refresh]` (calls `ai.batch_analyze`).
     - `plume ai parse-search <query> [--locale <lang>]` (calls `ai.parse_search`).
     - `plume ai telemetry [--limit <n>]` (calls `ai.telemetry_summary`).
   - Implement clean human-readable terminal formatting in `ai_format.rs` (structured headers, bulleted summaries, priority/category pills, comparison tables, token/latency breakdown) while preserving exact machine-readable JSON when `--json` is passed.
2. **MCP Server AI & Bilingual Translation Copilot Tools (`crates/plume-cli/src/mcp/ai_translate_ops.rs`)**:
   - Wire cleanly via `crates/plume-cli/src/mcp/inbox_ops.rs` (433 lines) so `mcp/tools.rs` (776 lines) does not need to grow at all.
   - Expose **8 new read-only MCP tools** (safe by default with zero send/mutate side effects, bounded inputs, strict validation):
     1. `plume_ai_translate_message` → `ai.translate` (`message_id`, `target_language`)
     2. `plume_ai_translate_text` → `ai.translate_text` (`subject`, `body`, `target_language`, optional `tone`, optional `glossary: [{source, target, note}]` capped to 64 entries)
     3. `plume_ai_summarize_message` → `ai.summarize` (`message_id`, optional `output_language`)
     4. `plume_ai_extract_todos` → `ai.extract_todos` (`message_id`, optional `output_language`)
     5. `plume_ai_classify_message` → `ai.classify_message` (`message_id`, optional `output_language`)
     6. `plume_ai_draft_reply` → `ai.draft_reply` (`message_id`, optional `instruction`, optional `output_language`) — returns draft text only, never sends!
     7. `plume_ai_batch_analyze` → `ai.batch_analyze` (`message_ids` clamped 1..=25, `mode`: `executive_brief` | `compare_facts` | `triage_actions`, optional `output_language`, optional `force_refresh`)
     8. `plume_ai_telemetry_summary` → `ai.telemetry_summary` (optional `limit` clamped 1..=100)
   - Expose **1 new MCP Resource**:
     - `plume://ai/telemetry` → returns live AI protocol/scenario/token/p95 latency telemetry JSON from `ai.telemetry_summary`.
   - Expose **2 new Bilingual MCP Workflow Prompts** in `crates/plume-cli/src/mcp/prompts.rs`:
     - `bilingual_translate_and_reply`: Guides an external agent to read a foreign message, translate it with domain glossary preservation via `plume_ai_translate_message`, extract commitments via `plume_ai_extract_todos`, draft a native-language reply via `plume_ai_draft_reply`, verify via back-translation (`plume_ai_translate_text`), and optionally save a draft (never auto-sending).
     - `multilingual_batch_executive_brief`: Guides an external agent to fetch recent unread/needs-reply messages, run `plume_ai_batch_analyze` in `compare_facts` / `triage_actions` mode, and synthesize a unified bilingual action briefing.

### Non-Goals
- Modifying daemon RPC handlers (`crates/plume-daemon`) or protocol definitions (`crates/plume-protocol`) — all target RPC endpoints already exist and are production-tested.
- Adding auto-send capabilities to MCP AI tools (drafting remains strictly read-only text generation).

## 3. Architecture & File Hygiene
- Preserve `#![forbid(unsafe_code)]` across `crates/plume-cli`.
- Every modified and newly created `.rs` file must stay **≤ 800 lines**:
  - `crates/plume-cli/src/ai_cmd.rs` (new, ~240 lines)
  - `crates/plume-cli/src/ai_format.rs` (new, ~220 lines)
  - `crates/plume-cli/src/commands.rs` (shrinks from 777 → ~725 lines)
  - `crates/plume-cli/src/lib.rs` (386 → ~405 lines; keeps `pub use ai_cmd::AiAction;` re-export so no downstream callers break!)
  - `crates/plume-cli/src/mcp/ai_translate_ops.rs` (new, ~420 lines)
  - `crates/plume-cli/src/mcp/inbox_ops.rs` (433 → ~460 lines; delegates tool tier, tool list, call dispatch, and resource reads to `ai_translate_ops`)
  - `crates/plume-cli/src/mcp/mod.rs` (301 → ~303 lines; adds `pub mod ai_translate_ops;`)
  - `crates/plume-cli/src/mcp/prompts.rs` (468 → ~545 lines; adds 2 bilingual workflow prompts)

## 4. Verification Plan (Deferred to Acceptance Round)
- Verify `cargo clippy --workspace --all-targets -- -D warnings` and `cargo test --workspace` in the scheduled acceptance round.
- Live daemon smoke check against `--demo` daemon: `plume ai translate-text`, `plume ai batch`, `plume ai telemetry`, and MCP `tools/list` + `tools/call` (`plume_ai_translate_text`, `plume_ai_batch_analyze`, `plume://ai/telemetry`).
