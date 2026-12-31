# Ticket 01: MCP 3.2 — Security Audit, Privacy Domain Policies & TempMail Agent Tools

## Goal
Expose Plume Mail's daemon-side security audit, privacy shield statistics, domain trust policies, and disposable TempMail alias workflows over MCP (`plume mcp`) via a dedicated `security_ops` submodule with ReadOnly/Triage permission gating, strict input validation, 3 new MCP resources, and full mock-backend unit test coverage.

## Owned Paths (Strictly Scoped)
- `crates/plume-cli/src/mcp/security_ops.rs` (new)
- `crates/plume-cli/src/mcp/security_ops_tests.rs` (new)
- `crates/plume-cli/src/mcp/mod.rs` (modify — declare `mod security_ops;` and `#[cfg(test)] mod security_ops_tests;`)
- `crates/plume-cli/src/mcp/tools.rs` (modify — delegate tier lookup, tool descriptors, tool dispatch, resource listing, and resource reading to `security_ops`)
- `crates/plume-cli/src/mcp/tests.rs` (modify — update expected MCP tool and resource counts)
- `docs/specs/mcp-security-privacy-and-tempmail.md`
- `docs/tickets/mcp-security-privacy-and-tempmail/01-mcp-security-privacy-and-tempmail.md`

## Implementation Plan (TDD)
1. **Inspect existing MCP conventions**:
   - Follow the exact patterns of `crates/plume-cli/src/mcp/inbox_ops.rs` and `inbox_ops_tests.rs` (using `RpcBackend`, `McpServerConfig`, `ToolTier`, `rpc_request`, `clamp_limit`, `truncate_str_chars`).
   - Use exact daemon RPC method names verified in `crates/plume-daemon/src/rpc/storage_security.rs`:
     - `security.audit_inbox`
     - `security.privacy_stats`
     - `security.list_policies`
     - `security.upsert_policy`
     - `security.delete_policy`
     - `tempmail.list`
     - `tempmail.messages`
     - `tempmail.create`
2. **Implement `crates/plume-cli/src/mcp/security_ops.rs`**:
   - `security_ops_tool_tier(name: &str) -> Option<ToolTier>`
   - `security_ops_tools(config: &McpServerConfig) -> Vec<Value>`
   - `call_security_ops_tool(name: &str, args: &Value, config: &McpServerConfig, backend: &dyn RpcBackend) -> Option<Result<Value, String>>`
   - `security_ops_resources() -> Vec<Value>`
   - `read_security_ops_resource(uri: &str, backend: &dyn RpcBackend) -> Option<Result<Value, String>>`
   - Strict domain validator (`normalize_and_validate_domain`) and TempMail prefix/TTL validation.
3. **Wire into `mod.rs`, `tools.rs`, and `tests.rs`**:
   - Keep `tools.rs` ≤ 760 lines (strictly ≤ 800-line redline).
   - Do NOT touch `crates/plume-cli/src/commands.rs` or `crates/plume-cli/src/lib.rs`.
4. **Unit Tests (`security_ops_tests.rs`)**:
   - Cover all 6 tools, 3 resources, permission tier gating (`allow_triage = false` rejects triage tools), parameter clamping, domain/prefix validation edge cases, and body truncation.
5. **Verification**:
   - Run `bash scripts/check-file-lines.sh`.
   - Run `cargo test -p plume-cli` and `cargo clippy -p plume-cli --all-targets -- -D warnings`.

## Acceptance Criteria
- [ ] All 4 ReadOnly tools (`plume_security_audit`, `plume_privacy_stats`, `plume_list_tempmail`, `plume_read_tempmail_messages`) are visible by default.
- [ ] Both Triage tools (`plume_set_domain_policy`, `plume_create_tempmail`) are hidden and rejected unless `--allow-triage` is enabled.
- [ ] All 3 resources (`plume://security/audit`, `plume://security/policies`, `plume://tempmail/aliases`) are listed and readable.
- [ ] Invalid domains and invalid TempMail prefixes return clean `Err` messages without invoking RPC.
- [ ] Zero `unsafe` code, zero clippy warnings, zero file-line redline violations, and all `plume-cli` tests pass.
