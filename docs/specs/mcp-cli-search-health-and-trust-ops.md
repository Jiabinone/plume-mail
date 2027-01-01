# MCP 3.9: FTS5 Search Index Health, Trusted Senders & Sender Preferences Control Plane

## Problem Statement

While `plume-daemon` already implements JSON-RPC handlers for FTS5 search index diagnostics & maintenance (`search.index_health`, `search.maintain_index`), privacy trusted-sender management (`privacy.list_trusted`, `privacy.trust_sender`, `privacy.untrust_sender`), and per-sender preference governance (`sender_prefs.list`, `sender_prefs.get`, `sender_prefs.upsert`), none of these 8 endpoints are exposed in `plume mcp`. AI agents and automated hygiene workflows therefore cannot inspect or rebuild degraded FTS5 search indexes, audit or toggle remote-image trust allowlists, or manage per-sender display/translation/VIP/category preferences over MCP.

## Solution

Expose a focused, `#![forbid(unsafe_code)]` **MCP 3.9** submodule (`crates/plume-cli/src/mcp/search_trust_ops.rs`) chained from `automation_ops.rs` (matching the exact MCP 3.8 pattern in `ops_control.rs` — **zero edits to `tools.rs` at 776 lines or `commands.rs` at 777 lines**, and **zero edits to `plume-core`, `plume-protocol`, or `plume-daemon`**):

### New MCP Tools (+4 ReadOnly, +4 Triage, +0 Send)
- **ReadOnly tier** (visible by default; `45 -> 49`):
  1. `plume_search_index_health` → `search.index_health` (`run_integrity_check: Option<bool>`, defaults `false`)
  2. `plume_list_trusted_senders` → `privacy.list_trusted`
  3. `plume_list_sender_prefs` → `sender_prefs.list`
  4. `plume_get_sender_pref` → `sender_prefs.get` (`sender_addr: String`, required non-empty)
- **Triage tier** (requires `--allow-triage`; Triage total `78 -> 86`, Full total `83 -> 91`):
  5. `plume_maintain_search_index` → `search.maintain_index` (`action`: `"integrity_check" | "rebuild" | "optimize"`; **requires `confirm: true` when `action == "rebuild"`**)
  6. `plume_trust_sender` → `privacy.trust_sender` (`sender_address: String`, required non-empty)
  7. `plume_untrust_sender` → `privacy.untrust_sender` (`sender_address: String`, required non-empty)
  8. `plume_upsert_sender_pref` → `sender_prefs.upsert` (`preference`: JSON object with required non-empty `sender_addr`; passes the JSON object directly so `plume-daemon`'s partial-update key-presence semantics in `rpc/organization.rs` are preserved verbatim)

### New Read-Only MCP Resources (+2)
- `plume://search/index-health` → `search.index_health` with `{ "run_integrity_check": false }`
- `plume://privacy/trusted-senders` → `privacy.list_trusted`

## User Stories

1. As an AI maintenance agent running with read-only permissions, I want to check FTS5 search index health and trusted-sender / sender-preference lists without gaining write access.
2. As an operator running Plume MCP with `--allow-triage`, I want to trigger `integrity_check` or `optimize` immediately, and require an explicit `confirm: true` safety gate before running a heavy `rebuild`.
3. As an agent configuring sender preferences, I want partial JSON updates (e.g. toggling only `is_vip` or `force_light_paper` for a `sender_addr`) to preserve all other existing fields on that sender.
4. As a maintainer, I want `tools.rs` (776 lines) and `commands.rs` (777 lines) untouched and all new code strictly `#![forbid(unsafe_code)]` with zero edits to `plume-core`, `plume-protocol`, or `plume-daemon`.

## Implementation Decisions

- Reuse existing protocol parameter structs where exact matches exist:
  - `plume_protocol::SearchIndexHealthParams` (`run_integrity_check: Option<bool>`)
  - `plume_protocol::SearchMaintainIndexParams` (`action: SearchIndexAction`)
  - `plume_protocol::TrustSenderParams` (`sender_address: String`)
  - `plume_protocol::SenderPrefAddrParams` (`sender_addr: String`)
- For `sender_prefs.upsert`: validate `args["preference"]` is a JSON object containing a non-empty string `"sender_addr"`, then send `RpcRequest::new("sender_prefs.upsert", json!({ "preference": pref_obj }))` directly so `rpc/organization.rs` preserves omitted keys instead of overwriting them with struct defaults.
- Enforce `confirm: true` exclusively when `action == SearchIndexAction::Rebuild`; `integrity_check` and `optimize` execute directly under `--allow-triage`.
- Chain `search_trust_ops` from `automation_ops.rs` (394 lines) and register module + tests in `mcp/mod.rs` (295 lines).
- Update exact tool count assertions in `crates/plume-cli/src/mcp/tests.rs` (currently `45 / 78 / 83` → `49 / 86 / 91`) and resource assertions if applicable.

## Testing Decisions

- `crates/plume-cli/src/mcp/search_trust_ops_tests.rs`:
  - Tier gating: ReadOnly mode exposes the 4 read-only tools and blocks all 4 triage tools without calling the backend.
  - `plume_search_index_health` default (`false`) and explicit (`true`) `run_integrity_check` forwarding.
  - `plume_maintain_search_index`: valid `integrity_check`, `optimize`, `rebuild` with `confirm: true`, rejection of `rebuild` without `confirm: true`, and invalid `action` string rejection.
  - `plume_trust_sender` / `plume_untrust_sender` / `plume_list_trusted_senders` exact RPC method & param names (`sender_address`).
  - `plume_list_sender_prefs` / `plume_get_sender_pref` (`sender_addr`).
  - `plume_upsert_sender_pref`: verifies partial JSON object passthrough (only provided keys sent, omitted keys NOT synthesized) and rejects missing/empty `sender_addr` or non-object `preference`.
  - Both new MCP resources (`plume://search/index-health`, `plume://privacy/trusted-senders`) via `resources/list` and `resources/read`.
- Updated `crates/plume-cli/src/mcp/tests.rs`: verifies `49 / 86 / 91` tool counts with zero duplicate tool names.

## Out of Scope

- Modifying `plume-daemon`, `plume-core`, or `plume-protocol` (all 8 RPC handlers already exist).
- Modifying `crates/plume-cli/src/mcp/tools.rs` or `crates/plume-cli/src/commands.rs`.
- Exposing AI generation endpoints (`ai.classify_message`, `ai.extract_todos`, etc.) in this ticket.
