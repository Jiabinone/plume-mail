# Ticket: Privacy & Security Audit Center (`privacy-security-audit-center-01`)

## Objective
Implement a single-pass daemon security audit RPC (`security.audit_inbox`) over cached SQLite message authentication/risk metadata and surface an interactive **Inbox Security Audit Scorecard** inside **Settings → Privacy** (`PrivacyPolicyDashboardView`).

## Owned Paths (Strict)
- `crates/plume-core/src/security/audit.rs` (new)
- `crates/plume-core/src/security/mod.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-protocol/src/params.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-store/src/ops/security_audit.rs` (new)
- `crates/plume-store/src/ops/mod.rs`
- `crates/plume-store/src/lib.rs`
- `crates/plume-store/src/ops/tests/security_audit_tests.rs` (new)
- `crates/plume-store/src/ops/tests/mod.rs`
- `crates/plume-daemon/src/rpc/storage_security.rs`
- `crates/plume-daemon/src/rpc/mod.rs`
- `apple/Sources/PlumeModels/SecurityAuditModels.swift` (new)
- `apple/Sources/PlumeModels/SecurityAuditL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+SecurityPolicy.swift`
- `apple/Sources/PlumeApp/Views/SecurityAuditCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/PrivacyPolicyDashboardView.swift`
- `apple/Tests/PlumeModelsTests/SecurityAuditTests.swift` (new)
- `docs/specs/privacy-security-audit-center.md`
- `docs/tickets/privacy-security-audit-center/01-privacy-security-audit-center.md`

## Implementation Steps
1. **Rust Core & Protocol**:
   - Add `crates/plume-core/src/security/audit.rs` with `SecurityAuditGrade`, `SecurityAuditSeverity`, `SecurityAuditFinding`, `SecurityAuditSummary`, `SecurityAuditReport`, and deterministic `compute_audit_score_and_grade`.
   - Re-export from `crates/plume-core/src/security/mod.rs` and `crates/plume-core/src/lib.rs`.
   - Add `SecurityAuditInboxParams` to `crates/plume-protocol/src/params.rs` and re-export in `crates/plume-protocol/src/lib.rs`.
2. **SQLite Single-Pass Store & Daemon RPC**:
   - Implement `crates/plume-store/src/ops/security_audit.rs` scanning `messages` (`auth_spf`, `auth_dkim`, `auth_dmarc`, `reply_to_addr`, `security_risk_level`, `from_addr`) against `domain_policies` and `privacy_stats` in a single query pass (no N+1).
   - Wire `audit_inbox_security` on `PlumeStore` (`crates/plume-store/src/lib.rs` & `ops/mod.rs`).
   - Route `"security.audit_inbox"` in `crates/plume-daemon/src/rpc/mod.rs` and handle it in `crates/plume-daemon/src/rpc/storage_security.rs`.
   - Add thorough Rust unit tests in `crates/plume-store/src/ops/tests/security_audit_tests.rs` covering clean inbox (Grade A), DMARC/SPF/DKIM failures, Punycode/homograph detection, Trusted/Suspicious/Blocked domain policies, and `limit`/`max_findings` clamping.
3. **Swift Models, Client & Settings UI**:
   - Create `SecurityAuditModels.swift` (matching snake_case JSON schema + `SecurityAuditReportFormatter.toMarkdown`) and `SecurityAuditL10n.swift` (complete EN & ZH-Hans keys).
   - Add `auditInboxSecurity(...)` to `PlumeClient+SecurityPolicy.swift`.
   - Create `SecurityAuditCardView.swift` with Grade badge, score, 4-metric strip, severity filter chips, findings list with 1-click domain policy actions (Trust / Suspicious / Block), Rescan button, and Copy Markdown Report button.
   - Integrate `SecurityAuditCardView` into `PrivacyPolicyDashboardView.swift` so policy changes refresh both the audit report and the domain policies list.
   - Add Swift unit tests in `apple/Tests/PlumeModelsTests/SecurityAuditTests.swift` covering JSON decoding, Markdown report generation, severity filtering, and EN/ZH localization parity.

## Acceptance Criteria
- [ ] `cargo test -p plume-core -p plume-protocol -p plume-store -p plume-daemon` passes with zero warnings (`#![forbid(unsafe_code)]`).
- [ ] `swift test --package-path apple --disable-xctest --filter SecurityAuditTests` passes and EN/ZH keys are 100% symmetric.
- [ ] Opening `--demo --open-settings privacy` displays the Security Audit Scorecard populated by `security.audit_inbox` with working Rescan, Copy Markdown, and inline domain remediation buttons.
- [ ] `bash scripts/check-file-lines.sh` passes (all prod files ≤ 800 lines, test files ≤ 1,000 lines).
