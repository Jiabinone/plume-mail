# Ticket 01: MCP 3.3 Scheduled Outbox Control, Receipt Expense Summary & Prompts (`mcp-outbox-and-receipts-ops-01`)

## Objective
Extend Plume's local MCP server with scheduled outbox inspection/cancellation (`plume_list_outbox`, `plume_cancel_outbox`), deterministic receipt/invoice expense aggregation (`plume_expense_summary`), two MCP resources (`plume://outbox/scheduled`, `plume://attachments/receipts`), and two guided MCP prompts (`receipts_expense_digest`, `security_privacy_review`).

## Owned Paths (Strictly Scoped)
- `crates/plume-cli/src/mcp/outbox_receipts_ops.rs` (new)
- `crates/plume-cli/src/mcp/outbox_receipts_ops_tests.rs` (new)
- `crates/plume-cli/src/mcp/mod.rs` (modify)
- `crates/plume-cli/src/mcp/tools.rs` (modify — keep ≤ 800 lines)
- `crates/plume-cli/src/mcp/prompts.rs` (modify)
- `crates/plume-cli/src/mcp/tests.rs` (modify)
- `docs/specs/mcp-outbox-and-receipts-ops.md`
- `docs/tickets/mcp-outbox-and-receipts-ops/01-mcp-outbox-and-receipts-ops.md`

## Implementation Checklist
1. **Create `crates/plume-cli/src/mcp/outbox_receipts_ops.rs`** (target ≤ 500 lines):
   - Export `outbox_receipts_tool_tier`, `outbox_receipts_tools`, `call_outbox_receipts_tool`, `outbox_receipts_resources`, `read_outbox_receipts_resource`.
   - Implement `plume_list_outbox` (`ReadOnly`) dispatching `outbox.list` with `OutboxListParams { pending_only }` and clamping `limit` to `1..=50`.
   - Implement `plume_cancel_outbox` (`Triage`) validating non-empty `outbox_id` and dispatching `send.cancel` with `OutboxCancelParams { outbox_id }`.
   - Implement `plume_expense_summary` (`ReadOnly`) dispatching `attachments.list` (`category: Some("pdf_invoice")`), plus a pure Rust deterministic parser `extract_currency_amount(text: &str) -> Option<(&'static str, f64)>` (supporting `$`, `€`, `£`, `¥`, `USD`, `EUR`, `GBP`, `CNY`, `JPY` without regex bloat) and vendor/currency aggregation.
   - Implement resources `plume://outbox/scheduled` and `plume://attachments/receipts`.
2. **Extend `crates/plume-cli/src/mcp/prompts.rs`**:
   - Add `receipts_expense_digest` and `security_privacy_review` to `list_prompts()` and `get_prompt()`.
   - Support `account`, `language` (`en`/`zh`), and clamped `limit` (`1..=50`).
3. **Wire into `mod.rs`, `tools.rs`, and `tests.rs`**:
   - Declare `pub mod outbox_receipts_ops;` and `#[cfg(test)] mod outbox_receipts_ops_tests;` in `mod.rs`.
   - Hook tier lookup, tool listing, tool dispatch, resource listing, and resource reading in `tools.rs` (same pattern as `security_ops` / `inbox_ops`).
   - Update expected tool/resource/prompt counts in `crates/plume-cli/src/mcp/tests.rs`.
4. **Tests (`outbox_receipts_ops_tests.rs`)**:
   - Test tier gating (read-only hides `plume_cancel_outbox`, triage exposes it).
   - Test `plume_list_outbox`, `plume_cancel_outbox` (valid + empty ID rejection), `plume_expense_summary` (multi-currency aggregation, vendor grouping, malformed/no-amount items).
   - Test both resources (`plume://outbox/scheduled`, `plume://attachments/receipts`) and both new prompts (`receipts_expense_digest`, `security_privacy_review` in EN & ZH).
   - Run `cargo clippy -p plume-cli --all-targets -- -D warnings`, `cargo test -p plume-cli mcp`, and `bash scripts/check-file-lines.sh`.

## Acceptance Criteria
- All `plume-cli` MCP tests and clippy checks pass with zero warnings.
- No files outside `owned_paths` are modified (`commands.rs` and `lib.rs` remain untouched).
- All source files remain ≤ 800 lines and test files ≤ 1,000 lines.
