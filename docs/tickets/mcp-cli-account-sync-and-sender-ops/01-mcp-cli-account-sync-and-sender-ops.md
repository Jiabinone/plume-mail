# Ticket: mcp-cli-account-sync-and-sender-ops-01

## Goal
Expose 7 existing `plume-daemon` RPCs in `plume mcp` (MCP 3.8) via a new `ops_control.rs` module delegated from `automation_ops.rs`, following the exact `rule_audit_ops.rs` convention.

## Owned Files
- `crates/plume-cli/src/mcp/mod.rs` (register `pub mod ops_control;` and `#[cfg(test)] mod ops_control_tests;`)
- `crates/plume-cli/src/mcp/automation_ops.rs` (delegate tier/tools/call/resources to `ops_control`)
- `crates/plume-cli/src/mcp/ops_control.rs` (new)
- `crates/plume-cli/src/mcp/ops_control_tests.rs` (new)
- `crates/plume-cli/src/mcp/tests.rs` (update exact tool count assertions: `44→45`, `72→78`, `76→83`)

## Implementation Requirements
1. **Verify exact `plume-protocol` parameter structs** (`AccountIdParams`, `RuleUpsertParams`, `RuleDeleteParams`, `ScreenerListParams`, `ScreenerResetParams`, `SenderPrefAddrParams`, `SubscriptionUnsubscribeParams`) and reuse them directly without modifying `plume-protocol`.
2. **Tools in `ops_control.rs`**:
   - ReadOnly: `plume_list_screener_decisions` (`limit` optional integer clamped `1..=100`, default `50`) → `screener.list_decisions`.
   - Triage (`config.allow_triage`):
     - `plume_sync_account` (`account_id` required non-empty string) → `accounts.sync_now`.
     - `plume_upsert_rule` (`rule` required JSON object deserializable as `plume_core::MailRule`) → `rules.upsert`.
     - `plume_delete_rule` (`rule_id` required non-empty string, `confirm` required boolean must be `true`) → `rules.delete`.
     - `plume_reset_screener` (`sender_address` required non-empty string) → `screener.reset`.
     - `plume_reset_sender_prefs` (`sender_addr` required non-empty string) → `sender_prefs.delete`.
   - Send (`config.allow_send`):
     - `plume_unsubscribe_sender` (`sender_addr` required non-empty string, `account_id` optional string if supported by `SubscriptionUnsubscribeParams`, `confirm` required boolean must be `true`) → `subscriptions.unsubscribe`.
3. **Resource in `ops_control.rs`**:
   - `plume://screener/decisions` (`application/json`) → `screener.list_decisions` with default limit `50`.
4. **Safety & Error Handling**:
   - Missing/false `confirm` returns explicit `Err("... requires confirm: true")` before calling `backend.call`.
   - Empty/whitespace IDs/emails rejected before RPC dispatch.
   - Zero `.unwrap()` / `panic!` in production code.
5. **Delegate cleanly from `automation_ops.rs`**:
   - Match the exact style used for `rule_audit_ops` so `mcp/tools.rs` (776 lines) remains completely untouched.
6. **Update `mcp/tests.rs`**:
   - Update global tool count assertions: ReadOnly `44 → 45`, Triage `72 → 78`, Full `76 → 83`.

## Acceptance Criteria & Tests
- `ops_control_tests.rs` using `MockRpcBackend`:
  - Permission tier visibility (`ReadOnly`, `allow_triage`, `allow_send`, `allow_triage + allow_send`).
  - `plume_list_screener_decisions` limit clamping (`0→1`, `500→100`, default `50`) and `plume://screener/decisions` resource read.
  - `plume_sync_account`, `plume_upsert_rule` (valid & invalid `MailRule`), `plume_delete_rule` (rejects missing/`false` confirm, accepts `true`), `plume_reset_screener`, `plume_reset_sender_prefs` exact RPC method + payload assertions.
  - `plume_unsubscribe_sender` strictly denied without `allow_send`, rejects missing/`false` confirm, sends exact payload when confirmed.
- File size redlines pass (`bash scripts/check-file-lines.sh`).
- `cargo clippy -p plume-cli --all-targets -- -D warnings && cargo test -p plume-cli mcp::` passes.
