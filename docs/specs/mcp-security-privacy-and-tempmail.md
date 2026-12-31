# MCP 3.2: Security Audit, Privacy Domain Policies & TempMail Agent Tools

## Problem Statement

Plume Mail's Rust daemon already exposes rich local security, privacy shield, domain trust policy, and disposable TempMail RPCs (`security.audit_inbox`, `security.privacy_stats`, `security.list_policies`, `security.upsert_policy`, `security.delete_policy`, `tempmail.list`, `tempmail.messages`, `tempmail.create`). However, external AI agents connected via `plume mcp` (Claude Desktop, Cursor, OpenClaw, Codex) currently have zero visibility into inbox phishing/security audits, blocked tracker statistics, sender domain policies, or disposable TempMail aliases—forcing agents either to shell out or skip security/TempMail workflows entirely.

## Solution

Add a dedicated, modular `security_ops` MCP submodule (`crates/plume-cli/src/mcp/security_ops.rs`) that exposes these daemon capabilities to MCP clients with strict permission tiering (`ReadOnly` vs. `--allow-triage`), strict input validation, zero credential exposure, and bounded payloads:

### New MCP Tools (6 tools)

1. **`plume_security_audit`** (`ToolTier::ReadOnly`):
   - Calls daemon `security.audit_inbox` with optional `account_id`, `limit` (clamped `1..=500`, default `200`), and `max_findings` (clamped `1..=50`, default `20`).
   - Returns the structured inbox security audit report (grade, SPF/DKIM/DMARC/phishing findings, risky messages) in a single RPC call without N+1 reads.
2. **`plume_privacy_stats`** (`ToolTier::ReadOnly`):
   - Calls daemon `security.privacy_stats` (with optional `top_limit`, clamped `1..=25`, default `8`) and `security.list_policies` (optional `level` filter: `trusted` | `blocked` | `default`), returning a combined privacy & policy snapshot.
3. **`plume_set_domain_policy`** (`ToolTier::Triage` — requires `--allow-triage`):
   - Validates and normalizes `domain` (lowercase, trimmed, must contain `.`, no whitespace, no `@`, no `://`, no path `/`, length `3..=253`).
   - When `action` is `"set"` (or `level` is `"trusted"` / `"blocked"`): calls `security.upsert_policy` with optional `note`.
   - When `action` is `"delete"` (or `level` is `"default"` / `"clear"`): calls `security.delete_policy`.
4. **`plume_list_tempmail`** (`ToolTier::ReadOnly`):
   - Calls daemon `tempmail.list` to list active disposable email aliases (address, domain, expiry, note, message count).
5. **`plume_read_tempmail_messages`** (`ToolTier::ReadOnly`):
   - Calls daemon `tempmail.messages` for a required `alias_id`, clamping returned items to `limit` (`1..=50`, default `20`) and truncating message bodies to `max_body_chars` for safe agent consumption.
6. **`plume_create_tempmail`** (`ToolTier::Triage` — requires `--allow-triage`):
   - Calls daemon `tempmail.create` with optional `prefix` (validated alphanumeric/hyphen/underscore, max 32 chars), optional `domain`, optional `note`, and `ttl_secs` (clamped `300..=86400`, default `3600`).

### New MCP Resources (3 read-only resources)

- `plume://security/audit` — Live local inbox security audit summary (`security.audit_inbox`, `limit: 200`, `max_findings: 20`).
- `plume://security/policies` — Configured sender domain trust & privacy policies (`security.list_policies`).
- `plume://tempmail/aliases` — Active disposable TempMail aliases (`tempmail.list`).

## Architecture & Constraints

- **Strictly `#![forbid(unsafe_code)]`** in Rust.
- **Zero changes to `crates/plume-cli/src/commands.rs` or `crates/plume-cli/src/lib.rs`** (keeping this ticket 100% orthogonal to queued CLI tickets).
- **Minimal wiring** in `crates/plume-cli/src/mcp/mod.rs`, `tools.rs` (stays ≤ 760 lines), and `tests.rs` (updates expected tool/resource counts cleanly).
- **Zero network I/O in tests**: all unit tests in `security_ops_tests.rs` use a mock `RpcBackend` asserting exact JSON-RPC method names, clamped params, domain validation rejection, permission gating (`--allow-triage` disabled vs enabled), body truncation, and resource URIs.

## Testing Decisions

- **`security_ops_tests.rs`**:
  - Verify `tool_tier` classification for all 6 tools and visibility gating under `allow_triage = false` vs `true`.
  - Verify `plume_security_audit` parameter clamping (`limit`, `max_findings`) and RPC forwarding.
  - Verify `plume_privacy_stats` combines `security.privacy_stats` + `security.list_policies`.
  - Verify `plume_set_domain_policy` normalizes domains, rejects invalid domains (`user@example.com`, `https://evil.com`, `localhost`, empty), and routes `upsert_policy` vs `delete_policy`.
  - Verify `plume_list_tempmail`, `plume_read_tempmail_messages` (limit + body truncation), and `plume_create_tempmail` (TTL clamping + prefix validation).
  - Verify all 3 MCP resources (`plume://security/audit`, `plume://security/policies`, `plume://tempmail/aliases`).
- Update tool/resource count assertions in `crates/plume-cli/src/mcp/tests.rs` so full `cargo test -p plume-cli` and `cargo clippy -p plume-cli --all-targets -- -D warnings` pass cleanly.
