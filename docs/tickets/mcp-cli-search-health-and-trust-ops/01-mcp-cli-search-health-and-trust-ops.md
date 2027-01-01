# [mcp-cli-search-health-and-trust-ops-01] MCP 3.9: FTS5 Search Health, Trusted Senders & Sender Prefs

- **Spec**: [mcp-cli-search-health-and-trust-ops.md](../../specs/mcp-cli-search-health-and-trust-ops.md)
- **Complexity**: `standard`
- **Touches UI**: `false`
- **Blocking / Dependencies**: None (fully disjoint from `sync-activity-log-studio-01`, `image-exif-metadata-inspector-01`, `ai-custom-prompts-library-01`, and sibling Swift tickets)

## Owned Paths
- `crates/plume-cli/src/mcp/search_trust_ops.rs` (new)
- `crates/plume-cli/src/mcp/search_trust_ops_tests.rs` (new)
- `crates/plume-cli/src/mcp/automation_ops.rs` (minimal chaining ≤ 15 lines)
- `crates/plume-cli/src/mcp/mod.rs` (register module & test module, +3 lines)
- `crates/plume-cli/src/mcp/tests.rs` (update exact tool count assertions `45/78/83` -> `49/86/91`)

## Acceptance Criteria
1. Implements 4 ReadOnly tools (`plume_search_index_health`, `plume_list_trusted_senders`, `plume_list_sender_prefs`, `plume_get_sender_pref`), 4 Triage tools (`plume_maintain_search_index`, `plume_trust_sender`, `plume_untrust_sender`, `plume_upsert_sender_pref`), and 2 read-only resources (`plume://search/index-health`, `plume://privacy/trusted-senders`).
2. `plume_maintain_search_index` requires `confirm: true` when `action == "rebuild"` and rejects unknown actions clearly.
3. `plume_upsert_sender_pref` validates `preference.sender_addr` and passes the raw partial JSON object through to preserve `rpc/organization.rs` partial-update semantics.
4. Zero edits to `tools.rs`, `commands.rs`, `plume-core`, `plume-protocol`, or `plume-daemon`; maintains `#![forbid(unsafe_code)]`.
5. `mcp/tests.rs` passes with updated exact counts `49 / 86 / 91` and zero duplicate tool names; all `search_trust_ops_tests` pass via `cargo test -p plume-cli --lib mcp`.
6. Passes `bash scripts/check-file-lines.sh`.
