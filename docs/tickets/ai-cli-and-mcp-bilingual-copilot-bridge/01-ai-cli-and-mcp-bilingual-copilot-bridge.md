# Ticket `ai-cli-and-mcp-bilingual-copilot-bridge-01`

## Objective
Build the **Rust CLI & MCP Server AI Translation, Glossary, Classification, Batch Intelligence & Telemetry Bridge** in `crates/plume-cli`, upgrading `plume ai` with rich bilingual/glossary/batch/telemetry subcommands and human-friendly output, while exposing 8 read-only AI/translation MCP tools, the `plume://ai/telemetry` resource, and 2 bilingual MCP workflow prompts.

## Strict Fast-Dev Constraints
- **ZERO-COMPILE FAST DEV MODE**: Do **NOT** write unit tests, do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. All compilation, clippy, file-line checks, and live daemon checks run centrally in the scheduled acceptance round.
- **File size redline**: Keep every `.rs` file **≤ 800 lines**:
  - Moving `AiAction` and its RPC builder out of `crates/plume-cli/src/commands.rs` (777 lines) into `crates/plume-cli/src/ai_cmd.rs` will shrink `commands.rs` to ~725 lines!
  - Wire `mcp/ai_translate_ops.rs` via `crates/plume-cli/src/mcp/inbox_ops.rs` (433 lines) so you do **NOT** touch `crates/plume-cli/src/mcp/tools.rs` (776 lines).
- **Zero `unsafe` code** (`#![forbid(unsafe_code)]`), zero new external Cargo dependencies.
- **Preserve public API compatibility**: Keep `pub use ai_cmd::AiAction;` in `crates/plume-cli/src/lib.rs` (and re-export in `commands.rs` if referenced internally) so existing imports stay intact.
- **Never commit real API keys**.

## Owned Paths (Strictly Stay Within These Files)
- Create `crates/plume-cli/src/ai_cmd.rs`
- Create `crates/plume-cli/src/ai_format.rs`
- Edit `crates/plume-cli/src/commands.rs`
- Edit `crates/plume-cli/src/lib.rs`
- Create `crates/plume-cli/src/mcp/ai_translate_ops.rs`
- Edit `crates/plume-cli/src/mcp/inbox_ops.rs`
- Edit `crates/plume-cli/src/mcp/mod.rs`
- Edit `crates/plume-cli/src/mcp/prompts.rs`
- Spec & ticket docs (pre-populated by coordinator):
  - `docs/specs/ai-cli-and-mcp-bilingual-copilot-bridge.md`
  - `docs/tickets/ai-cli-and-mcp-bilingual-copilot-bridge/01-ai-cli-and-mcp-bilingual-copilot-bridge.md`

## Implementation Checklist
1. **CLI AI Subcommands (`crates/plume-cli/src/ai_cmd.rs`)**:
   - Move `AiAction` from `commands.rs` into `ai_cmd.rs` and expand with:
     - `Summarize { message_id: String, #[arg(long = "output-lang", short = 'o')] output_lang: Option<String> }`
     - `Translate { message_id: String, #[arg(long, default_value = "zh-Hans")] lang: String }`
     - `TranslateText { #[arg(long, default_value = "")] subject: String, #[arg(long)] body: String, #[arg(long, default_value = "zh-Hans")] lang: String, #[arg(long)] tone: Option<String>, #[arg(long = "glossary")] glossary: Vec<String> }` (parse `source=target` or `source=target:note` into `TranslationGlossaryParam`, rejecting empty source)
     - `Todos { message_id: String, #[arg(long = "output-lang", short = 'o')] output_lang: Option<String> }`
     - `Reply { message_id: String, #[arg(long)] instruction: Option<String>, #[arg(long = "output-lang", short = 'o')] output_lang: Option<String> }`
     - `Classify { message_id: String, #[arg(long = "output-lang", short = 'o')] output_lang: Option<String> }`
     - `Batch { #[arg(required = true)] message_ids: Vec<String>, #[arg(long, default_value = "executive_brief")] mode: String, #[arg(long = "output-lang", short = 'o')] output_lang: Option<String>, #[arg(long)] force_refresh: bool }` (validate mode in `["executive_brief", "compare_facts", "triage_actions"]` and clamp 1..=25 IDs)
     - `ParseSearch { query: String, #[arg(long)] locale: Option<String> }`
     - `Telemetry { #[arg(long, default_value_t = 30)] limit: usize }`
   - Implement `pub fn build_ai_rpc_request(action: &AiAction) -> Result<RpcRequest, String>` using exact existing `plume_protocol` parameter structs (`AiMessageParams`, `AiClassifyMessageParams`, `AiBatchAnalyzeParams`, `AiParseSearchParams`, `AiTelemetrySummaryParams`, `TranslationGlossaryParam`, and JSON payload for `ai.translate_text` matching `AiTranslateTextParams`: `subject`, `body`, `target_language`, `tone`, `glossary`).
   - Implement `pub async fn run_ai_command(args: &CliArgs, action: &AiAction) -> i32` that sends the RPC, outputs raw JSON when `args.json` is true, and otherwise renders clean formatted text via `ai_format.rs`.
2. **CLI Human-Readable Bilingual Formatter (`crates/plume-cli/src/ai_format.rs`)**:
   - Format responses for each `AiAction` cleanly: translated subject/body, summary + bullet points, numbered todo checklist with due hints, classification category/priority/rationale, reply draft body, batch headline + findings + fact comparison table + triage recommendations, parsed search chips + explanation, and AI telemetry totals (calls, protocol split Responses vs Chat vs CLI, input/output/reasoning tokens, avg & p95 latency, per-scenario breakdown).
3. **Wire `commands.rs` & `lib.rs`**:
   - In `commands.rs`: import `crate::ai_cmd::AiAction`, remove inline `enum AiAction` and `CliCommand::Ai` RPC match arm (add `CliCommand::Ai { .. }` to the handled-in-`run_cli` arm, or delegate to `ai_cmd::build_ai_rpc_request`), reducing `commands.rs` line count cleanly.
   - In `lib.rs`: declare `pub mod ai_cmd; mod ai_format;`, `pub use ai_cmd::AiAction;`, and dispatch `CliCommand::Ai { action } => return ai_cmd::run_ai_command(&args, action).await` in `run_cli`.
4. **MCP AI & Bilingual Translation Module (`crates/plume-cli/src/mcp/ai_translate_ops.rs`)**:
   - Expose `ai_translate_ops_tool_tier`, `ai_translate_ops_tools`, `call_ai_translate_ops_tool`, `ai_translate_ops_resources`, and `read_ai_translate_ops_resource`.
   - Implement 8 strictly `ToolTier::ReadOnly` MCP tools with strict parameter validation and safe bounds:
     - `plume_ai_translate_message` → `ai.translate`
     - `plume_ai_translate_text` → `ai.translate_text` (supports `subject`, `body`, `target_language`, `tone`, `glossary` array up to 64 items)
     - `plume_ai_summarize_message` → `ai.summarize`
     - `plume_ai_extract_todos` → `ai.extract_todos`
     - `plume_ai_classify_message` → `ai.classify_message`
     - `plume_ai_draft_reply` → `ai.draft_reply`
     - `plume_ai_batch_analyze` → `ai.batch_analyze` (1..=25 `message_ids`, validates `mode`)
     - `plume_ai_telemetry_summary` → `ai.telemetry_summary` (clamps `limit` 1..=100)
   - Expose resource `plume://ai/telemetry` returning `ai.telemetry_summary` JSON.
5. **Wire MCP Modules (`mcp/mod.rs`, `mcp/inbox_ops.rs`, `mcp/prompts.rs`)**:
   - Add `pub mod ai_translate_ops;` to `crates/plume-cli/src/mcp/mod.rs`.
   - Delegate in `crates/plume-cli/src/mcp/inbox_ops.rs`:
     - `inbox_ops_tool_tier`: fallback `.or_else(|| ai_translate_ops_tool_tier(name))`
     - `inbox_ops_tools`: extend with `ai_translate_ops_tools(config)`
     - `call_inbox_ops_tool`: fallback `call_ai_translate_ops_tool(name, args, config, backend).await`
     - `inbox_ops_resources`: extend with `ai_translate_ops_resources()`
     - `read_inbox_ops_resource`: fallback `read_ai_translate_ops_resource(uri, backend).await`
   - Add 2 bilingual workflow prompts in `crates/plume-cli/src/mcp/prompts.rs`:
     - `bilingual_translate_and_reply` (args: `message_id` required, `target_language` optional default `zh-Hans`, `reply_tone` optional)
     - `multilingual_batch_executive_brief` (args: `smart` optional default `needs_reply`, `output_language` optional default `zh-Hans`, `limit` optional default `10`)

## Done Definition
- All 8 Rust files compile cleanly under Rust 2024 / `#![forbid(unsafe_code)]` with zero dead code or clippy warnings, and every file is ≤ 800 lines.
- All CLI subcommands and MCP tools validate inputs cleanly and map 1:1 to existing daemon JSON-RPC schemas.
