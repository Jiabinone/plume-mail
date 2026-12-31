# CLI Security, Privacy Audit & Domain Policy Control (`cli-security-privacy-audit`)

## Problem Statement

Plume Mail's Rust daemon already computes rich local privacy shield statistics (`security.privacy_stats`), stores per-domain trust/suspicious/block policies (`security.list_policies`, `security.upsert_policy`, `security.delete_policy`), and indexes message security metadata (SPF/DKIM/DMARC authentication failures, spoofing/phishing risk flags, and blocked tracker counts). However, none of these security and privacy capabilities are exposed through `plume` CLI. Power users, security-conscious operators, and automated scripts/CI pipelines cannot generate a local inbox security & tracker audit report or manage domain trust policies from the terminal.

## Solution

Add two cohesive, zero-credential-exposure CLI subcommands in `crates/plume-cli` powered entirely by existing `plume-daemon` JSON-RPC endpoints:

1. **`plume audit`**: Generates a local-only **Inbox Security & Privacy Audit Report** combining:
   - Privacy Shield stats (`security.privacy_stats`) — total blocked trackers, affected messages, and top tracking domains.
   - Domain Trust Policy inventory (`security.list_policies`) — counts of `trusted`, `suspicious`, and `blocked` domains.
   - Recent Inbox Risk Scan (`messages.list` on `unified_inbox`, bounded by `--limit` default `100`, clamped `1..=500`, optional `--account`) — summarizes messages with authentication warnings, high/medium phishing/spoof signals, and suspicious/blocked sender domains, computing an overall deterministic security grade (`A`–`F`) and actionable remediation hints.
   - Supports `--json` (machine-readable structured audit report), `--format text` (default crisp terminal summary), `--format markdown` (ready to paste into incident notes or daily digests), and `--fail-on-high` (returns non-zero exit code when high-risk findings exist, enabling cron/script alerting).

2. **`plume security <list|set|delete>`**: First-class CLI management for Domain Trust Policies:
   - `plume security list [--level trusted|suspicious|blocked]` -> calls `security.list_policies`
   - `plume security set <domain> --level <trusted|suspicious|blocked> [--note "..."]` -> normalizes/validates domain and calls `security.upsert_policy`
   - `plume security delete <domain>` -> calls `security.delete_policy`
   - Full `--json` and human-readable output parity.

## Implementation Decisions

- **Strict `#![forbid(unsafe_code)]` & Zero Daemon/Store Churn**:
  - Consumes existing daemon RPC methods (`security.privacy_stats`, `security.list_policies`, `security.upsert_policy`, `security.delete_policy`, `messages.list`) — zero changes to `plume-daemon`, `plume-store`, or `plume-protocol`.
- **Clean Modular Layout (`crates/plume-cli`)**:
  - `crates/plume-cli/src/audit.rs`: Domain validation/normalization (`normalize_policy_domain`), deterministic `build_audit_report(privacy_stats, policies, messages)` pure aggregator, `SecurityAuditReport` / `AuditFinding` / `AuditGrade` serde types, human & Markdown renderers, and async RPC runners (`run_audit`, `run_security_policy`).
  - `crates/plume-cli/src/commands.rs`: Minimal additions (`CliCommand::Audit`, `CliCommand::Security`, `AuditFormat`, `SecurityPolicyAction`, `DomainPolicyLevelArg`) keeping `commands.rs` well under 800 lines.
  - `crates/plume-cli/src/lib.rs`: Register `pub mod audit;`, `#[cfg(test)] mod audit_tests;`, and dispatch arms.

## Testing Decisions

- **Rust Unit Tests (`crates/plume-cli/src/audit_tests.rs`)**:
  - Domain normalization & validation (lowercase trimming, rejects empty/whitespace/invalid hostnames/URLs with paths).
  - Pure `build_audit_report` aggregation: tracker totals, policy counts, blocked/suspicious domain matching against recent messages, grade boundaries (`A`, `B`, `C`, `D`, `F`), and `--fail-on-high` exit code determination.
  - JSON, human text, and Markdown formatter output assertions (including empty-inbox graceful handling).
  - Clap CLI argument parsing tests for `plume audit --format markdown --limit 50 --fail-on-high` and `plume security list|set|delete`.
- Verify `cargo clippy -p plume-cli --all-targets -- -D warnings`, `cargo test -p plume-cli`, and `bash scripts/check-file-lines.sh`.

## Out of Scope

- Adding new MCP tools in `crates/plume-cli/src/mcp/inbox_ops.rs` (reserved by in-flight ticket).
- Server-side DNS/DKIM network lookups (all analysis stays strictly local against daemon data).
