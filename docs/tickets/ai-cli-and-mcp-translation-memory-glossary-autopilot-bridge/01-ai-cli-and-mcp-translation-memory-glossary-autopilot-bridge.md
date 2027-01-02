# Ticket: `ai-cli-and-mcp-translation-memory-glossary-autopilot-bridge-01`

## Objective
Bridge Plume Mail's existing daemon RPCs for **SQLite Translation Glossary**, **Translation Memory**, **AI Autopilot & Budget Guard**, and **AI Resilience/Fallback** into `plume ai` CLI subcommands and MCP Server tools/resources without touching `plume-ai`, `plume-daemon`, `plume-protocol`, or `mcp/tools.rs`.

## Owned Paths (Strictly Scoped)
- `crates/plume-cli/src/ai_ops_cmd.rs` (new)
- `crates/plume-cli/src/ai_ops_format.rs` (new)
- `crates/plume-cli/src/ai_cmd.rs` (edit)
- `crates/plume-cli/src/lib.rs` (edit: declare new modules)
- `crates/plume-cli/src/mcp/ai_ops_bridge.rs` (new)
- `crates/plume-cli/src/mcp/mod.rs` (edit: declare `pub mod ai_ops_bridge;`)
- `crates/plume-cli/src/mcp/inbox_ops.rs` (edit: register `ai_ops_bridge` tiers, tools, call dispatch, and resources)

## Implementation Checklist
1. **CLI Subcommands & RPC Builders (`crates/plume-cli/src/ai_ops_cmd.rs`)**:
   - Inspect exact struct fields in `crates/plume-protocol/src/translation_glossary.rs`, `translation_memory.rs`, `ai_autopilot.rs`, and `ai_resilience.rs` before constructing params so every field matches 100%.
   - Define `clap::Subcommand` enums:
     - `AiGlossaryAction`: `List { enabled_only, query }`, `Upsert { id, source, target, preserve_original, note, enabled }`, `Delete { id }`, `MatchPreview { text, limit }`
     - `AiMemoryAction`: `Summary`, `List { query, kind, target_language, limit, offset }`, `Delete { cache_key }`, `Purge { kind, target_language, older_than_days }`
     - `AiAutopilotAction`: `Status`, `DryRun`, `RunNow { max_items, force }`, `ResetLog`
     - `AiResilienceAction`: `Status`, `TestFallback { prompt }`, `ResetCircuit`
   - Implement `build_glossary_rpc`, `build_memory_rpc`, `build_autopilot_rpc`, `build_resilience_rpc` with strict non-empty validation and sane bounds clamping.
2. **Human Terminal Formatting (`crates/plume-cli/src/ai_ops_format.rs`)**:
   - Implement readable human-mode printers for glossary lists/matches, translation memory summary/entries/mutations, autopilot budget/status/dry-run/run results, and resilience circuit/fallback probes while keeping `--json` outputting raw daemon JSON via `run_ai_command`.
3. **Wire CLI (`crates/plume-cli/src/ai_cmd.rs`, `crates/plume-cli/src/lib.rs`)**:
   - Add `Glossary { #[command(subcommand)] action: AiGlossaryAction }`, `Memory { #[command(subcommand)] action: AiMemoryAction }`, `Autopilot { #[command(subcommand)] action: AiAutopilotAction }`, and `Resilience { #[command(subcommand)] action: AiResilienceAction }` variants to `AiAction`.
   - Route both `build_ai_rpc_request` and `run_ai_command` (for human formatting) cleanly to `ai_ops_cmd` and `ai_ops_format`.
4. **MCP Server Bridge (`crates/plume-cli/src/mcp/ai_ops_bridge.rs`, `mod.rs`, `inbox_ops.rs`)**:
   - Implement `ai_ops_bridge_tool_tier`, `ai_ops_bridge_tools`, `call_ai_ops_bridge_tool`, `ai_ops_bridge_resources`, and `read_ai_ops_bridge_resource`.
   - Register all 14 MCP tools with strict JSON Schemas (`additionalProperties: false`) and enforce `ToolTier::ReadOnly` vs `ToolTier::Triage` accurately (read/preview/status/dry-run/test-fallback -> `ReadOnly`; upsert/delete/purge/run-now/reset-circuit -> `Triage`).
   - Register the 3 live MCP resources (`plume://ai/glossary`, `plume://ai/translation-memory`, `plume://ai/autopilot-status`).
   - Wire into `crates/plume-cli/src/mcp/inbox_ops.rs` right alongside `ai_translate_ops` without touching `tools.rs`.

## Constraints (Fast Zero-Compile Dev Mode)
- **DO NOT** write unit tests or run `cargo test`, `cargo check`, `cargo clippy`, or `scripts/check-file-lines.sh` in this non-verification round.
- Maintain `#![forbid(unsafe_code)]` and double-check all imports, lifetimes, `serde_json` types, and `plume_protocol` field names by reading the exact protocol structs so the code compiles cleanly on the verification round.
- Keep every new file ≤ 550 lines and every edited file well under 800 lines.
- Compilation and CLI/MCP verification will run in the scheduled verification round.
