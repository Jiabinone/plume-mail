# Ticket 01: CLI `plume ask` & MCP 3.0 Ops Test Parity Hardening

- **ID**: `cli-ask-and-mcp-ops-test-parity-01`
- **Spec**: `docs/specs/cli-ask-and-mcp-ops-test-parity.md`
- **Complexity**: `standard`
- **Cleanup**: `true` (targets `CLOSING_CLEANUP_QUEUE` `#0` and `#9`)
- **Touches UI**: `false`

## Scope & Owned Paths
Only create or modify:
- `crates/plume-cli/src/mcp/tests.rs`
- `crates/plume-cli/src/agent_cmds_tests.rs`
- `docs/specs/cli-ask-and-mcp-ops-test-parity.md`
- `docs/tickets/cli-ask-and-mcp-ops-test-parity/01-cli-ask-and-mcp-ops-test-parity.md`

## Implementation Checklist
1. **Harden `crates/plume-cli/src/mcp/tests.rs`**:
   - In `tools_list_filters_strictly_by_permission_tier`, add explicit name assertions for MCP 3.0 tools:
     - Tier 0 contains `plume_ask_inbox`, `plume_list_screener_pending`, `plume_list_subscriptions`, `plume_sync_health`, `plume_inbox_insights` and excludes `plume_decide_screener`, `plume_archive_subscription`.
     - Tier 1 (`allow_triage: true`) includes `plume_decide_screener` and `plume_archive_subscription`.
   - Add `#[tokio::test] async fn mcp_inbox_ops_permission_gating_and_dispatch()`:
     - Verify calling `plume_decide_screener` and `plume_archive_subscription` with default read-only `McpServerConfig` returns an MCP tool error (`isError: true`, `--allow-triage`) and records zero backend calls.
     - Verify calling them with `allow_triage: true` dispatches `screener.decide` and `subscriptions.archive_sender` with expected parameters.
   - Add `#[tokio::test] async fn mcp_inbox_ops_resources_read_dispatch()`:
     - Call `resources/read` for `plume://screener/pending`, `plume://subscriptions`, and `plume://sync/health` against `MockRpcBackend`.
     - Assert each returns `contents[0].uri`, `contents[0].mimeType == "application/json"`, valid JSON text body, and records the expected backend RPC methods.
2. **Harden `crates/plume-cli/src/agent_cmds_tests.rs`**:
   - Add Clap parsing assertions for bare `plume ask "Any receipts?"` verifying default values (`account: None`, `window_hours: None`, `lang: None`, `from: None`, `vip: false`, `has_attachment: false`).
   - Add `#[tokio::test] async fn ask_defaults_whitespace_from_and_human_output()`:
     - Spin up the local mock Unix socket server (matching the existing pattern in `agent_cmds_tests.rs`), verify `run_ask_with_io` with `json: false` and `from: Some("   ")` returns `ExitCode::Usage` with zero RPC calls, then run `run_ask_with_io` with `json: false` and `AskOptions::default()` (`from: None`, `vip_only: false`, `has_attachment: false`).
     - Verify exit code is `ExitCode::Ok`, recorded `ai.ask_inbox` RPC params omit optional filter keys (`account_id`, `locale`, `window_hours`, `sender`, `vip_only`, `has_attachment`), and stdout contains the rendered answer and citation info (plus empty-citation edge case).

## Acceptance Criteria
- `cargo test -p plume-cli mcp::tests` passes.
- `cargo test -p plume-cli agent_cmds_tests` passes.
- `cargo clippy -p plume-cli --all-targets -- -D warnings` passes with zero warnings.
- `bash scripts/check-file-lines.sh` passes (both test files <= 1,000 lines).
- Zero edits outside `owned_paths`.
