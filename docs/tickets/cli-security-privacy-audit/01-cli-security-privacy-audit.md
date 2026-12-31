# Ticket 01: CLI Security, Privacy Audit & Domain Policy Control (`cli-security-privacy-audit-01`)

## Goal
Implement `plume audit` (local inbox security, phishing & tracker privacy audit report with text/markdown/JSON output and `--fail-on-high` exit gating) and `plume security list|set|delete` (domain trust policy CLI) in `crates/plume-cli`.

## Owned Paths
- `crates/plume-cli/src/audit.rs` (new)
- `crates/plume-cli/src/audit_tests.rs` (new)
- `crates/plume-cli/src/commands.rs` (modify — add `Audit` & `Security` subcommands)
- `crates/plume-cli/src/lib.rs` (modify — register module & dispatch)
- `docs/specs/cli-security-privacy-audit.md`
- `docs/tickets/cli-security-privacy-audit/01-cli-security-privacy-audit.md`

## Implementation Checklist
1. **Pure Audit & Policy Module (`crates/plume-cli/src/audit.rs`)**:
   - Define `AuditFormat` (`text`, `markdown`), `SecurityPolicyAction` (`List`, `Set`, `Delete`), `SecurityAuditReport`, `AuditFinding`, `AuditSeverity`, and `AuditGrade`.
   - Implement `normalize_policy_domain(raw: &str) -> Result<String, String>` rejecting empty strings, whitespace, protocols (`http://`), paths, or malformed hostnames.
   - Implement pure `build_audit_report(privacy_stats: &Value, policies: &Value, messages: &Value) -> SecurityAuditReport` that aggregates blocked trackers, top tracking domains, domain policy counts, messages from suspicious/blocked domains, auth/phishing risk flags present in message summaries, overall grade (`A`–`F`), and remediation recommendations.
   - Implement `render_audit_text(&SecurityAuditReport) -> String` and `render_audit_markdown(&SecurityAuditReport) -> String`.
   - Implement async `run_audit(...)` and `run_security_policy(...)` calling existing RPCs (`security.privacy_stats`, `security.list_policies`, `security.upsert_policy`, `security.delete_policy`, `messages.list`) via `send_rpc`. Respect `--json` and `--fail-on-high`.
2. **CLI Wiring (`crates/plume-cli/src/commands.rs`, `crates/plume-cli/src/lib.rs`)**:
   - Add `CliCommand::Audit { account, limit, top_trackers, format, fail_on_high }` and `CliCommand::Security { action }` cleanly while keeping `commands.rs` ≤ 800 lines.
   - Wire both commands in `run_cli` in `lib.rs`.
3. **Unit Tests (`crates/plume-cli/src/audit_tests.rs`)**:
   - Test domain normalization/validation (valid domains, uppercase/trailing-dot normalization, invalid URLs/spaces).
   - Test `build_audit_report` across clean inbox (`Grade A`), tracker-heavy inbox, suspicious/blocked domain hits, and high-risk findings (`--fail-on-high` non-zero exit).
   - Test text, Markdown, and JSON serialization outputs.
   - Test Clap parsing for `plume audit` and `plume security list|set|delete`.
4. **Verification**:
   - `bash scripts/check-file-lines.sh`
   - `cargo clippy -p plume-cli --all-targets -- -D warnings`
   - `cargo test -p plume-cli`
