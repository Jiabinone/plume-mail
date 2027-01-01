# MCP 3.8: Account Sync, Rules CRUD, Screener & Sender Governance Control Plane

## Problem Statement

While `plume-daemon` already exposes and serves `accounts.sync_now`, `rules.upsert`, `rules.delete`, `screener.list_decisions`, `screener.reset`, `sender_prefs.delete`, and `subscriptions.unsubscribe`, AI Agents connected via `plume mcp` still cannot trigger account synchronization, create/update/delete smart mail rules, inspect or reset screener decisions, reset sender preferences, or invoke RFC 8058 one-click unsubscribe.

## Solution

Add a focused `crates/plume-cli/src/mcp/ops_control.rs` module (delegated from `automation_ops.rs`, matching the exact `rule_audit_ops.rs` pattern without touching `tools.rs`, `plume-core`, `plume-protocol`, `plume-daemon`, or `plume-store`) exposing these 7 existing daemon RPCs with strict permission tiering and explicit `confirm: true` safety guards for destructive/outbound actions:

- **ReadOnly (+1 tool, +1 resource)**:
  - `plume_list_screener_decisions` → `screener.list_decisions` (`limit` clamped `1..=100`, default `50`)
  - Resource `plume://screener/decisions` → `screener.list_decisions`
- **Triage (+5 tools, requires `--allow-triage`)**:
  - `plume_sync_account` → `accounts.sync_now` (`account_id`)
  - `plume_upsert_rule` → `rules.upsert` (`rule` validated/deserialized as `plume_core::MailRule`)
  - `plume_delete_rule` → `rules.delete` (`rule_id`, requires `confirm: true`)
  - `plume_reset_screener` → `screener.reset` (`sender_address`)
  - `plume_reset_sender_prefs` → `sender_prefs.delete` (`sender_addr`)
- **Send (+1 tool, requires `--allow-send`, because RFC 8058 issues an outbound HTTP POST)**:
  - `plume_unsubscribe_sender` → `subscriptions.unsubscribe` (`sender_addr`, optional `account_id`, requires `confirm: true`)

Global MCP tool counts update deterministically:
- ReadOnly: `44 → 45`
- `allow_triage`: `72 → 78` (`+1` ReadOnly, `+5` Triage)
- `allow_send + allow_triage`: `76 → 83` (`+1` ReadOnly, `+5` Triage, `+1` Send)

## Architecture & Security Invariants

- Zero credential exposure (all operations go strictly through daemon JSON-RPC).
- Zero `#![forbid(unsafe_code)]` violations and zero production `.unwrap()`/`panic!`.
- Zero edits to locked crates/files (`plume-core`, `plume-protocol`, `plume-daemon`, `plume-store`, `mcp/tools.rs`).
- Destructive rule deletion (`plume_delete_rule`) and outbound RFC 8058 unsubscribe (`plume_unsubscribe_sender`) strictly require explicit `confirm: true` before dispatching the RPC.
- `plume_unsubscribe_sender` is gated under `ToolTier::Send` rather than `ToolTier::Triage` because it performs an outbound network POST to a third-party unsubscribe endpoint.

## Out of Scope

- New daemon RPC methods or SQLite schema changes.
- `messages.empty_trash` exposure in MCP (intentionally kept out of agent tool surface).
- SwiftUI changes (no UI touched).
