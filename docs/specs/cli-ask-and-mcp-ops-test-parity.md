# Spec: CLI `plume ask` & MCP 3.0 Ops Test Parity Hardening

- **Slug**: `cli-ask-and-mcp-ops-test-parity`
- **Type**: Cleanup & Test Hardening (`is_cleanup: true`)
- **Targets**: Closes `CLOSING_CLEANUP_QUEUE` `[0]` (MCP 3.0 tool/resource assertions in `crates/plume-cli/src/mcp/tests.rs`) and `[9]` (`plume ask` scoped filter option edge-case & output parity in `crates/plume-cli/src/agent_cmds_tests.rs`).

## 1. Background & Problem Statement
Two prior feature tickets left minimal test-wiring follow-ups in `CLOSING_CLEANUP_QUEUE`:
1. **`[0]` (`crates/plume-cli/src/mcp/tests.rs`)**: When MCP 3.0 added `plume_ask_inbox`, `plume_list_screener_pending`, `plume_decide_screener`, `plume_list_subscriptions`, `plume_archive_subscription`, `plume_sync_health`, `plume_inbox_insights`, and 3 resources (`plume://screener/pending`, `plume://subscriptions`, `plume://sync/health`), `mcp/tests.rs` only bumped the raw tool counts and `resources/list` URI list. It does not explicitly assert those tool names by permission tier, does not verify that Tier 0 read-only mode rejects write tools `plume_decide_screener` / `plume_archive_subscription`, and does not test `resources/read` dispatch for the 3 new resource URIs.
2. **`[9]` (`crates/plume-cli/src/agent_cmds_tests.rs`)**: When `plume ask` gained `--from`, `--vip`, and `--has-attachment` via minimal wiring, only the all-flags-enabled `--json` case was asserted. Missing coverage includes:
   - Default omitted flags (`from: None`, `vip_only: false`, `has_attachment: false`) must NOT inject spurious filter keys into the `ai.ask_inbox` RPC payload.
   - Whitespace-only `--from "   "` in human mode (`json: false`) must return `ExitCode::Usage` with `--from must not be empty` and zero daemon RPC calls.
   - Human-readable (non-`--json`) rendering of `plume ask` results with citations and empty-result edge cases.

## 2. Goals & Non-Goals
### Goals
1. **Expand `crates/plume-cli/src/mcp/tests.rs`** (556 -> <= 720 lines, well under 1,000-line test redline):
   - Assert MCP 3.0 read-only tools (`plume_ask_inbox`, `plume_list_screener_pending`, `plume_list_subscriptions`, `plume_sync_health`, `plume_inbox_insights`) appear in Tier 0 `tools/list`, while triage tools (`plume_decide_screener`, `plume_archive_subscription`) are absent in Tier 0 and present in Tier 1 (`allow_triage: true`).
   - Add a test verifying `tools/call` for `plume_decide_screener` and `plume_archive_subscription` returns an MCP tool error (`isError: true`, `--allow-triage`) in Tier 0 read-only mode (with zero backend RPC calls), and succeeds in Tier 1 triage mode with expected RPC methods (`screener.decide`, `subscriptions.archive_sender`).
   - Add a test verifying `resources/read` on `plume://screener/pending`, `plume://subscriptions`, and `plume://sync/health` returns `mimeType: "application/json"` and dispatches the expected daemon RPC methods (`screener.list_pending`, `subscriptions.list`, `sync.health` / `offline_queue.list`).
2. **Expand `crates/plume-cli/src/agent_cmds_tests.rs`** (588 -> <= 740 lines, well under 1,000-line test redline):
   - Add Clap parsing test for `plume ask` with minimal positional question only (verifying `from == None`, `vip == false`, `has_attachment == false`, `account == None`, `window_hours == None`, `lang == None`).
   - Add unit test verifying `run_ask_with_io` rejects `from: Some("   ")` in human mode (`json: false`) with `ExitCode::Usage` and zero RPC calls, omits optional keys (`account_id`, `locale`, `window_hours`, `sender`, `vip_only`, `has_attachment`) when `AskOptions::default()` is passed, and formats human-readable output (`json: false`) containing the answer text and citation references (plus empty-citation edge case) without panicking.

### Non-Goals
- Do **not** modify `crates/plume-cli/src/mcp/mod.rs`, `crates/plume-cli/src/mcp/security_ops.rs`, or `crates/plume-cli/tests/mcp_security_e2e.rs` (owned by in-flight `mcp-security-daemon-e2e-hardening-01`).
- Do **not** change `window_hours` clamping behavior (already handled/tracked separately).
- Do **not** introduce any `unsafe` code (`#![forbid(unsafe_code)]`).

## 3. Verification Plan
1. `cargo test -p plume-cli mcp::tests`
2. `cargo test -p plume-cli agent_cmds_tests`
3. `cargo clippy -p plume-cli --all-targets -- -D warnings`
4. `bash scripts/check-file-lines.sh`
