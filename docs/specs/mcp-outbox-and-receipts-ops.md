# MCP 3.3: Scheduled Outbox Control, Receipt Expense Summary & Audit Prompts (`mcp-outbox-and-receipts-ops`)

## Problem & Product Motivation
Plume Mail's local MCP server already exposes core mail read/search/triage, RAG Q&A, screener, subscriptions, and security/TempMail tools. However, AI Agents (Claude Desktop, Cursor, Antigravity) still lack two high-value operational capabilities backed by existing daemon RPCs:
1. **Scheduled Outbox Control**: Agents cannot inspect pending scheduled sends (`outbox.list`) or cancel a scheduled/undo-window send (`send.cancel`) when a user asks to hold or abort an outgoing email.
2. **Deterministic Receipt & Invoice Expense Summary**: While `plume_list_attachments` returns raw attachment rows, agents must manually scan and sum amounts/currencies across dozens of receipts. A deterministic Rust aggregation tool (`plume_expense_summary`) over `attachments.list` (`category = "pdf_invoice"`) eliminates LLM arithmetic hallucinations and gives agents structured vendor/currency totals in one call.
3. **Guided Workflow Prompts**: `prompts.rs` currently exposes 4 prompts; adding `receipts_expense_digest` and `security_privacy_review` unlocks one-click copilot workflows for monthly expense audits and security/privacy reviews.

## Goals
1. **New MCP Module (`crates/plume-cli/src/mcp/outbox_receipts_ops.rs`)**:
   - **Tools** (strictly following existing 3-tier permission gating):
     - `plume_list_outbox` (`ToolTier::ReadOnly`):
       - Params: optional `pending_only: bool` (default `true`), optional `limit: usize` (clamped `1..=50`, default `20`).
       - Calls daemon RPC `outbox.list` with `OutboxListParams { pending_only }` and returns bounded JSON summary (`total`, `items`).
     - `plume_cancel_outbox` (`ToolTier::Triage`):
       - Params: required `outbox_id: string` (non-empty, trimmed).
       - Calls daemon RPC `send.cancel` with `OutboxCancelParams { outbox_id }` (safe triage-tier operation — cancels a pending send, never dispatches email).
     - `plume_expense_summary` (`ToolTier::ReadOnly`):
       - Params: optional `account_id: string`, optional `query: string`, optional `limit: usize` (clamped `1..=200`, default `50`).
       - Calls daemon RPC `attachments.list` with `category: Some("pdf_invoice")`.
       - Deterministically aggregates in Rust:
         - `receipt_count`, `total_size_bytes`
         - `by_currency`: map of detected ISO currency (`USD`, `EUR`, `GBP`, `CNY`, `JPY`) to `{ count, total_amount }` parsed safely from subject/filename patterns (e.g. `$42.50`, `USD 120.00`, `¥199`, `€89.99`, `£15.00`, `CNY 300`).
         - `by_vendor`: top vendors grouped by sender name/domain with count and total size.
         - `items`: compact list of matched receipt metadata (`message_id`, `filename`, `from_addr`, `subject`, `date_ts`, `size_bytes`, optional `detected_currency`, optional `detected_amount`).
   - **Resources**:
     - `plume://outbox/scheduled` → calls `outbox.list` (`pending_only: true`) and returns JSON.
     - `plume://attachments/receipts` → calls `attachments.list` (`category: Some("pdf_invoice")`, `limit: 50`) and returns structured receipt summary JSON.
2. **New MCP Prompts (`crates/plume-cli/src/mcp/prompts.rs`)**:
   - `receipts_expense_digest` (optional args: `account`, `language` `"en"|"zh"`, `limit` `1..=50`): instructs the agent to call `plume_expense_summary` and `plume_list_attachments` and produce a clean expense report grouped by vendor and currency.
   - `security_privacy_review` (optional args: `account`, `language` `"en"|"zh"`, `limit` `1..=50`): instructs the agent to call `plume_security_audit` and `plume_privacy_stats` and present prioritized findings with safe remediation options.
3. **Wiring & Regression Tests**:
   - Wire `outbox_receipts_ops` into `crates/plume-cli/src/mcp/mod.rs` and `crates/plume-cli/src/mcp/tools.rs` (keeping `tools.rs` ≤ 800 lines).
   - Update existing tool/resource/prompt count assertions in `crates/plume-cli/src/mcp/tests.rs`.
   - Add thorough unit tests in `crates/plume-cli/src/mcp/outbox_receipts_ops_tests.rs`.

## Technical Redlines
- `#![forbid(unsafe_code)]`, zero new crate dependencies.
- Do NOT touch `crates/plume-cli/src/commands.rs` or `lib.rs` (owned by in-flight ticket).
- Keep all source files ≤ 800 lines and test files ≤ 1,000 lines.

## Verification Plan
- `cargo clippy -p plume-cli --all-targets -- -D warnings`
- `cargo test -p plume-cli mcp`
- `bash scripts/check-file-lines.sh`
