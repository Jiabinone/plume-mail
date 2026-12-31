# Native MCP Server (`plume mcp`) & One-Click Agent Setup (`plume-mcp-server`)

## Problem Statement
Plume Mail is engineered to be an AI-Agent-first native email client with zero credential exposure. Today, AI assistants (Claude Desktop, Cursor, Antigravity, Windsurf, Zed) integrate natively via the **Model Context Protocol (MCP)** over JSON-RPC 2.0 stdio. Without a native `plume mcp` server and an in-app setup guide, developers must manually wrap shell invocations of `plume --json` instead of plugging Plume directly into their MCP clients with declarative, tiered safety guardrails.

## Architecture & Scope

### 1. Rust MCP Stdio Server (`crates/plume-cli/src/mcp/`)
- Strictly `#![forbid(unsafe_code)]`, **zero new Cargo dependencies** (reuses existing `serde_json`, `tokio`, `clap`, and `RpcClient`).
- CLI subcommand in `crates/plume-cli/src/commands.rs` & `lib.rs`:
  - `plume mcp [--allow-triage] [--allow-send] [--max-body-chars <N>] [--print-config <claude|cursor|generic>]`
  - Inherits global `--socket`, `--url`, `--token-file` flags so it works seamlessly with both local Unix socket (`0600`) and remote Docker HTTP nodes.
- Protocol transport (`crates/plume-cli/src/mcp/mod.rs`):
  - Line-delimited JSON-RPC 2.0 over stdin/stdout (stdout reserved exclusively for MCP frames; all diagnostics go to stderr).
  - Handles `initialize` (returns server info `plume-mail`, capabilities `{ tools, resources }`, protocol version negotiation), `notifications/initialized`, `ping`, `tools/list`, `tools/call`, `resources/list`, `resources/read`.
  - Clean JSON-RPC error codes (`-32601` Method not found, `-32602` Invalid params, `-32603` Internal error) and structured tool error results (`isError: true`).
- Tiered Tool & Resource Registry (`crates/plume-cli/src/mcp/tools.rs`):
  - **Tier 0 — Read-Only (Default, always enabled)**:
    - `plume_status`: daemon status & smart folder counts
    - `plume_list_accounts`: configured accounts (metadata only, zero secrets)
    - `plume_list_folders`: folders for all or one account
    - `plume_list_messages`: list messages by `smart` view, `account`, `folder`, `unread`, `limit` (clamped `1..=50`)
    - `plume_read_message`: read a message by `message_id` with safe body truncation (`max_body_chars`, default `8000`) and remote images blocked by default
    - `plume_search_messages`: local FTS5 search (`query`, `account`, `limit`)
    - `plume_list_otps`: recently extracted verification codes
    - Resources: `plume://status`, `plume://inbox/recent`, `plume://otps/recent`
  - **Tier 1 — Triage (Opt-in `--allow-triage`)**:
    - `plume_flag_message` (read/starred)
    - `plume_move_message` (move to folder)
    - `plume_snooze_message` (set/cancel snooze)
    - `plume_followup_message` (set/dismiss follow-up)
  - **Tier 2 — Send (Opt-in `--allow-send`)**:
    - `plume_send_message`: strictly requires non-empty `idempotency_key`, non-empty `to`, and enforces minimum `undo_secs >= 5` so an agent can never bypass the undo safety window.
  - Calling a tool outside enabled tiers returns an explicit permission-denied error (`isError: true`) explaining which opt-in flag is required.
- Config Generator (`crates/plume-cli/src/mcp/config.rs`):
  - `--print-config claude|cursor|generic` prints ready-to-paste `mcpServers` JSON using the resolved executable path, active socket/URL args, and selected permission flags.
- Documentation (`skills/plume/SKILL.md`):
  - Document `plume mcp` permission tiers and `--print-config` usage.

### 2. macOS SwiftUI MCP Setup Card (`apple/Sources/`)
- Models & Self-Contained L10n (`McpConfigModels.swift`, `McpConfigL10n.swift` with 100% EN/ZH-Hans parity):
  - `McpClientTarget` (`claudeDesktop`, `cursor`, `generic`)
  - `McpPermissionProfile` (`allowTriage: Bool`, `allowSend: Bool`)
  - Deterministic JSON config builder generating valid, pretty-printed `mcpServers` JSON matching the user's current connection mode (local Unix socket vs remote HTTP URL) and selected permission flags.
- UI (`McpAgentSetupCardView.swift`, embedded cleanly in `SettingsView+AI.swift`):
  - Plume Atelier section card **"AI Agent MCP Server (Claude / Cursor / Agents)"** inside **Settings → AI**.
  - Segmented client target picker, permission tier toggles (Read-Only default badge, opt-in Triage, opt-in Send with Undo Window), security invariant badge ("Zero Credential Exposure"), monospace JSON preview, and one-click **Copy Config** button with transient copied feedback.
  - Respects `accessibilityReduceMotion`, light/dark palettes, and EN/ZH localization.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; zero new Cargo crates; Rust `#![forbid(unsafe_code)]`.
- Production files ≤ 800 lines; test files ≤ 1000 lines.
- Never expose credentials, vault contents, or raw OAuth tokens in any MCP tool or resource.
