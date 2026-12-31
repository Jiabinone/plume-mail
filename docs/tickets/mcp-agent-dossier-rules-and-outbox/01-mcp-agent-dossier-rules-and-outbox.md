# Ticket: mcp-agent-dossier-rules-and-outbox-01

## Goal
Expose Plume daemon's existing Sender Dossier, Scheduled Outbox, Mail Rules, Saved Searches, Storage Stats, VIP, and Thread Mute RPCs through `plume mcp` under strict `ReadOnly` / `Triage` / `Send` safety tiers.

## Owned Paths (Exclusive)
- `crates/plume-cli/src/mcp/governance.rs` (new)
- `crates/plume-cli/src/mcp/governance_tests.rs` (new)
- `crates/plume-cli/src/mcp/mod.rs` (edit)
- `crates/plume-cli/src/mcp/tools.rs` (edit)
- `crates/plume-cli/src/mcp/prompts.rs` (edit)
- `crates/plume-cli/src/mcp/tests.rs` (edit)
- `docs/specs/mcp-agent-dossier-rules-and-outbox.md`
- `docs/tickets/mcp-agent-dossier-rules-and-outbox/01-mcp-agent-dossier-rules-and-outbox.md`

## Implementation Checklist
1. **New Governance Module (`crates/plume-cli/src/mcp/governance.rs`)**:
   - Implement `governance_tool_tier(name) -> Option<ToolTier>`:
     - `ReadOnly`: `plume_sender_profile`, `plume_list_outbox`, `plume_list_rules`, `plume_list_saved_searches`, `plume_storage_stats`.
     - `Triage`: `plume_set_sender_vip`, `plume_mute_thread`.
     - `Send`: `plume_cancel_outbox`.
   - Implement `governance_tools(config)`, `call_governance_tool(name, args, config, backend)`, `governance_resources()`, and `read_governance_resource(uri, backend)` for `plume://outbox`, `plume://rules`, and `plume://storage/stats`.
   - Validate all required string/bool arguments cleanly before invoking `backend.call(...)`.
   - Verify exact daemon RPC parameter field names against `crates/plume-protocol` (`SenderProfileParams`, `SenderVipSetParams`, `ThreadMuteParams`, `SendCancelParams`, etc.) so serialization matches 100%.
2. **Router & Prompt Wiring (`mod.rs`, `tools.rs`, `prompts.rs`)**:
   - Register `pub mod governance;` and `#[cfg(test)] mod governance_tests;` in `mod.rs`.
   - Delegate `governance_*` functions in `tools.rs` (keep `tools.rs` strictly ≤ 800 lines).
   - Add `sender_briefing` parameterized prompt (`sender`, optional `window_hours`) in `prompts.rs`.
3. **Tests (`governance_tests.rs`, `tests.rs`)**:
   - Add unit tests in `governance_tests.rs` covering schemas, tier enforcement, argument validation, RPC forwarding, and resource reads.
   - Update expected tool/resource/prompt counts in `crates/plume-cli/src/mcp/tests.rs`.

## Acceptance & Verification
- `bash scripts/check-file-lines.sh` passes (every file strictly ≤ 800 lines, tests ≤ 1,000 lines).
- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with zero warnings.
- `cargo test -p plume-cli mcp` passes all existing and new MCP tests.
