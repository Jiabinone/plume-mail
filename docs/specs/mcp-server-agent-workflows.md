# MCP Server 2.0: Prompts, Safe Drafts & Thread/Briefing Agent Workflows

## Problem Statement
`plume mcp` currently exposes basic single-message CRUD tools (`plume_list_messages`, `plume_read_message`, `plume_send_message`, etc.) and 3 resources, but lacks the high-leverage primitives AI Agents (Claude Desktop, Cursor, Antigravity, Codex) need for real daily email copilot workflows:
1. **No safe draft creation**: Users rarely want to grant `--allow-send`, yet Agents cannot save a reply draft for human review.
2. **No thread-level reading**: Reading a single message misses prior conversation context when drafting replies or summarizing discussions.
3. **No MCP Prompts protocol (`prompts/list`, `prompts/get`)**: Clients cannot discover reusable, structured email copilot workflows (morning briefing, inbox-zero triage, draft reply, action-item extraction).
4. **No label, attachment-hub, or daily-briefing tools**: Agents cannot inspect Plume's color labels, cross-account receipts/attachments, or local FTS5 daily briefing.

## Goals & Non-Goals
- **Goals**:
  - Implement MCP `prompts/list` and `prompts/get` in `plume mcp` and advertise `"prompts": { "listChanged": false }` in `initialize` capabilities.
  - Add 4 built-in parameterized MCP prompts: `morning_briefing`, `inbox_zero_triage`, `draft_reply`, `extract_action_items`.
  - Add 6 new tools backed exclusively by existing `plume-daemon` RPC methods (zero changes to `plume-daemon` or `plume-protocol`):
    - **ReadOnly tier**: `plume_read_thread` (`messages.thread`), `plume_list_labels` (`labels.list`), `plume_list_attachments` (`attachments.list`), `plume_daily_briefing` (`ai.daily_briefing`).
    - **Triage tier (`--allow-triage`)**: `plume_apply_label` (`messages.set_labels`), `plume_save_draft` (`drafts.save`).
  - Add 2 new read-only MCP resources: `plume://labels` and `plume://briefing/daily`.
  - Enforce existing safety invariants: zero credential exposure, strict permission-tier gating (`ReadOnly` vs `Triage` vs `Send`), bounded text truncation (`max_body_chars`), and `#![forbid(unsafe_code)]`.
- **Non-Goals**:
  - Modifying `plume-daemon` RPC handlers, `plume-protocol`, or `plume-store`.
  - Weakening `--allow-send` guardrails (`idempotency_key` and `undo_secs >= 5`).

## Architecture & File Layout
To keep `crates/plume-cli/src/mcp/tools.rs` (currently 692 lines) comfortably below the 800-line redline:
1. `crates/plume-cli/src/mcp/prompts.rs` *(new)*:
   - `list_prompts() -> Vec<Value>` and `get_prompt(name: &str, args: &Value) -> Result<Value, (i32, String)>`.
   - Prompts:
     - `morning_briefing` (optional `language`: `"en"` | `"zh"`, optional `limit`: integer)
     - `inbox_zero_triage` (optional `account`: string, optional `max_messages`: integer)
     - `draft_reply` (required `message_id`: string, optional `tone`: `"concise"` | `"warm"` | `"formal"`, optional `instructions`: string)
     - `extract_action_items` (optional `query`: string, optional `limit`: integer)
2. `crates/plume-cli/src/mcp/workflows.rs` *(new)*:
   - `workflow_tool_tier(name: &str) -> Option<ToolTier>`
   - `workflow_tools(config: &McpServerConfig) -> Vec<Value>`
   - `call_workflow_tool<B: RpcBackend>(name: &str, args: &Value, config: &McpServerConfig, backend: &B) -> Option<Result<Value, String>>`
   - `workflow_resources() -> Vec<Value>` and `read_workflow_resource<B: RpcBackend>(uri: &str, backend: &B) -> Option<Result<Value, (i32, String)>>`
   - Tool details:
     - `plume_read_thread`: calls `messages.thread` with `{ "message_id": id }`, clamps returned items (default 20, max 50) and truncates any long snippet/body fields cleanly.
     - `plume_list_labels`: calls `labels.list` with `{}`.
     - `plume_list_attachments`: calls `attachments.list` with optional `category`, `account_id`, `query`, `limit` (clamped 1..=50).
     - `plume_daily_briefing`: calls `ai.daily_briefing` with optional `output_language` / `force_refresh`.
     - `plume_apply_label` (Triage): calls `messages.set_labels` with `{ "message_id": id, "label_ids": [...] }` (validates non-empty `message_id` and array of string `label_ids`).
     - `plume_save_draft` (Triage): calls `drafts.save` with `account_id`, `to`, optional `cc`, `subject`, `text_body`, optional `in_reply_to`, `draft_uid` — never sends mail!
3. `crates/plume-cli/src/mcp/mod.rs`:
   - Declare `pub mod prompts; pub mod workflows;` and `#[cfg(test)] mod workflows_tests;`.
   - Advertise `"prompts": { "listChanged": false }` in `initialize`.
   - Route `"prompts/list"` and `"prompts/get"` in `handle_line`.
4. `crates/plume-cli/src/mcp/tools.rs`:
   - Minimal delegation hooks (~20 lines) into `workflows::workflow_tool_tier`, `workflows::workflow_tools`, `workflows::call_workflow_tool`, `workflows::workflow_resources`, and `workflows::read_workflow_resource`.
5. `crates/plume-cli/src/mcp/workflows_tests.rs` *(new)*:
   - Mock `RpcBackend` tests covering `initialize` capabilities, `prompts/list`, `prompts/get` (valid + missing required arg + unknown prompt), all 6 workflow tools, permission-tier gating (`plume_save_draft` & `plume_apply_label` rejected when `allow_triage == false` and allowed when `allow_triage == true`), and new resources (`plume://labels`, `plume://briefing/daily`).

## Acceptance Criteria
1. `initialize` response includes `capabilities.prompts.listChanged == false`.
2. `prompts/list` returns all 4 prompts with valid MCP schema; `prompts/get` returns structured `messages` array and returns JSON-RPC `-32602` for unknown prompt or missing required `message_id`.
3. Default read-only `plume mcp` exposes `plume_read_thread`, `plume_list_labels`, `plume_list_attachments`, `plume_daily_briefing` and blocks `plume_apply_label` / `plume_save_draft` with clear permission errors.
4. `plume mcp --allow-triage` exposes and executes `plume_apply_label` and `plume_save_draft` (mapping to `messages.set_labels` and `drafts.save` without ever calling `send.enqueue`).
5. `resources/list` and `resources/read` support `plume://labels` and `plume://briefing/daily`.
6. `cargo clippy -p plume-cli --all-targets -- -D warnings`, `cargo test -p plume-cli`, and `bash scripts/check-file-lines.sh` all pass.
