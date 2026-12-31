# Privacy & Security Audit Center (`security.audit_inbox` RPC + Settings Scorecard)

## 1. Problem & Product Goal
Plume Mail already parses RFC 8601 `Authentication-Results` (`auth_spf`, `auth_dkim`, `auth_dmarc`), `reply_to_addr`, and `security_risk_level` on the `messages` table, manages local `domain_policies`, and tracks blocked pixels in `privacy_stats`. However:
1. There is no single-RPC daemon-side batch security audit over cached inbox messages — clients had to either miss SPF/DKIM/DMARC fields or make N+1 `messages.read` calls.
2. In **Settings → Privacy** (`PrivacyPolicyDashboardView`), users can see aggregate tracker counts and edit domain policies, but cannot see **which actual inbox messages/domains have auth failures, Punycode/homograph spoofing, or active high-risk flags**, nor remediate them inline.

This feature delivers a complete, local-first **Inbox Security Audit Center**:
- A single-pass SQLite batch audit engine & `security.audit_inbox` JSON-RPC endpoint in `plume-core` / `plume-store` / `plume-daemon`.
- A native **Security Audit Scorecard** inside **Settings → Privacy** (`--open-settings privacy`) displaying Grade (`A`–`F`), risk breakdown, actionable findings with 1-click domain trust remediation (`Trust` / `Suspicious` / `Block`), and 1-click Markdown audit report copy.

## 2. Backend Design (Rust — `#![forbid(unsafe_code)]`)

### 2.1 Core Types (`crates/plume-core/src/security/audit.rs`)
Define deterministic, serde-serializable audit types re-exported from `plume-core::security` and `plume-core`:
- `SecurityAuditGrade`: `A`, `B`, `C`, `D`, `F` (`#[serde(rename_all = "UPPERCASE")]` or explicit string `"A"`..`"F"`).
- `SecurityAuditSeverity`: `High`, `Medium`, `Low` (`#[serde(rename_all = "snake_case")]`).
- `SecurityAuditFinding`:
  - `severity: SecurityAuditSeverity`
  - `category: String` (e.g. `"dmarc_fail"`, `"spf_fail"`, `"dkim_fail"`, `"punycode_homograph"`, `"reply_to_mismatch"`, `"domain_blocked"`, `"domain_suspicious"`, `"high_risk_message"`)
  - `message_id: Option<String>`
  - `subject: Option<String>`
  - `sender_addr: String`
  - `domain: Option<String>`
  - `detail: String`
  - `date_ts: i64`
- `SecurityAuditSummary`:
  - `scanned_messages: u64`
  - `high_risk_count: u64`
  - `caution_count: u64`
  - `auth_failure_count: u64`
  - `punycode_count: u64`
  - `blocked_domain_hits: u64`
  - `suspicious_domain_hits: u64`
  - `trackers_blocked: u64`
- `SecurityAuditReport`:
  - `grade: SecurityAuditGrade`
  - `score: u8` (`0..=100`, deterministic deduction: `-15` per high-severity finding capped at 60, `-5` per medium finding capped at 30, `-2` per low finding capped at 10; `>=90 => A`, `>=75 => B`, `>=60 => C`, `>=40 => D`, else `F`)
  - `generated_at_ts: i64`
  - `summary: SecurityAuditSummary`
  - `findings: Vec<SecurityAuditFinding>` (sorted by severity desc, then `date_ts` desc, capped to `max_findings`, default 30)

### 2.2 Protocol (`crates/plume-protocol/src/params.rs` & `lib.rs`)
Add `SecurityAuditInboxParams`:
- `account_id: Option<String>`
- `limit: Option<usize>` (clamped to `1..=500`, default `200`)
- `max_findings: Option<usize>` (clamped to `1..=100`, default `30`)

### 2.3 Store Single-Pass Query (`crates/plume-store/src/ops/security_audit.rs`)
Implement `audit_inbox_security(conn, account_id, limit, max_findings, now_ts) -> StoreResult<SecurityAuditReport>`:
1. Load all `domain_policies` into an in-memory map once.
2. Fetch `privacy_stats` aggregate (`total_trackers_blocked`).
3. Run a single SQL query over `messages` (filtering optional `account_id`, excluding Trash/Spam/Drafts or scanning recent non-draft inbox messages ordered by `date_ts DESC LIMIT ?`), selecting `id, subject, from_addr, reply_to_addr, date_ts, auth_spf, auth_dkim, auth_dmarc, security_risk_level`.
4. For each row, evaluate deterministically:
   - Domain trust policy resolution via `domain_lookup_candidates` (`Blocked` => High, `Suspicious` => Medium; `Trusted` suppresses benign `reply_to_mismatch` but NEVER suppresses DMARC/SPF/DKIM fail or Punycode).
   - Punycode / homograph check on sender domain via `is_punycode_or_homograph_host` => High.
   - `auth_dmarc` fail/softfail => High; `auth_spf` fail => Medium; `auth_dkim` fail => Medium.
   - `reply_to_addr` registrable domain mismatch (when not `Trusted`) => Low/Medium.
   - Stored `security_risk_level == "high"` without an already-emitted high finding => High.
5. Aggregate `SecurityAuditSummary`, compute deterministic `score` & `grade`, sort & truncate `findings`, and return `SecurityAuditReport`.
Expose `pub async fn audit_inbox_security(...)` on `PlumeStore` in `crates/plume-store/src/lib.rs`.

### 2.4 Daemon RPC (`crates/plume-daemon/src/rpc/storage_security.rs` & `mod.rs`)
Route `"security.audit_inbox"` in `rpc/mod.rs` to `storage_security::dispatch`. Parse `SecurityAuditInboxParams`, clamp bounds, call `state.store.audit_inbox_security(...)`, and return `SecurityAuditReport`.

## 3. Native macOS UI (`Settings → Privacy`)

### 3.1 Swift Models & Localization
- `apple/Sources/PlumeModels/SecurityAuditModels.swift`: `Codable`, `Sendable` mirrors of `SecurityAuditGrade`, `SecurityAuditSeverity`, `SecurityAuditFinding`, `SecurityAuditSummary`, `SecurityAuditReport`, plus a pure-Swift Markdown report formatter `SecurityAuditReportFormatter.toMarkdown(_:localeCode:)`.
- `apple/Sources/PlumeModels/SecurityAuditL10n.swift`: Full EN & ZH-Hans dictionary with parity test coverage.
- `apple/Sources/PlumeClient/PlumeClient+SecurityPolicy.swift`: Add `auditInboxSecurity(accountId:limit:maxFindings:) async throws -> SecurityAuditReport`.

### 3.2 SwiftUI Scorecard (`SecurityAuditCardView.swift` + `PrivacyPolicyDashboardView.swift`)
Embed `SecurityAuditCardView` at the top of `PrivacyPolicyDashboardView` (visible directly in `--open-settings privacy`):
- **Header & Grade Badge**: Large Atelier grade badge (`A`–`F`) with semantic color (`accentSuccess` for A/B, `accentWarning` for C, `accentDanger` for D/F), numeric score (`88/100`), scanned message count, **Rescan** button, and **Copy Markdown Report** button (with checkmark confirmation).
- **Compact Metric Strip**: Auth Failures · Spoof/IDN Alerts · Blocked/Suspicious Domains · Trackers Blocked.
- **Actionable Findings List** (with severity filter pills: *All / High / Medium / Low*):
  - Each row shows severity pill, category label, sender/domain, subject preview, and 1-click inline remediation menu/buttons: **Trust Domain**, **Mark Suspicious**, **Block Domain** — calling `upsertDomainTrustPolicy` and immediately refreshing both the audit scorecard and the policies list below.
  - Clean empty state when Grade A with zero findings.
- Works seamlessly in `--demo` mode against the demo daemon's seeded phishing/auth-failure/tracker messages.

## 4. Non-Goals & Constraints
- Do not modify `crates/plume-cli/src/audit.rs` (already near 800-line ceiling).
- Do not introduce any third-party Swift packages or `unsafe` Rust code.
- Keep every modified and new file strictly under the 800-line production / 1,000-line test redline.
