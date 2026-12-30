# Domain Trust Policy, Tracker Shield Analytics & Privacy Control Center

## Problem Statement

Plume Mail already parses SPF/DKIM/DMARC headers, detects phishing heuristics (display-name spoofing, Reply-To domain mismatches, Punycode/IDN homographs, deceptive links), and strips remote tracking pixels. However, privacy-conscious and high-volume users currently lack:
1. A persistent **Domain Trust Policy** mechanism to mark legitimate partner/internal domains as `Trusted` (silencing recurring false-positive Reply-To/display-name warnings without weakening hard phishing defenses) or mark abusive/impersonation domains as `Suspicious` or `Blocked`.
2. Visibility into **cumulative tracker-blocking protection** (how many trackers were blocked across synced mail and which tracker hosts appear most frequently).
3. One-click trust/block controls directly from the message Security Shield popover and a unified **Privacy Control Center** in Settings → Privacy.

## Solution

Introduce an end-to-end **Domain Trust Policy & Privacy Control Center** spanning the Rust engine (`#![forbid(unsafe_code)]`) and native macOS SwiftUI:
- Persist normalized domain policies (`trusted`, `suspicious`, `blocked`, optional note, timestamps) in SQLite (schema v10) and record/aggregate blocked tracker telemetry per message/host.
- Apply domain policies deterministically during message security evaluation so `Trusted` domains suppress benign false-positive notices while **strictly preserving** hard phishing signals (SPF/DKIM/DMARC `fail`, Punycode/IDN spoofing, deceptive link-host mismatches), `Suspicious` elevates risk to warning, and `Blocked` elevates risk to high danger with an explicit policy reason.
- Expose JSON-RPC endpoints (`security.list_policies`, `security.upsert_policy`, `security.delete_policy`, `security.privacy_stats`) with interactive `--demo` seed data.
- Surface a Privacy Shield overview (blocked trackers, scanned messages, top tracker domains) and Domain Trust Policy manager inside **Settings → Privacy**, plus one-click **Trust / Mark Suspicious / Block Domain** actions inside the message Security Shield popover.

## User Stories

1. As a frequent email user, I want to mark a legitimate partner or internal domain as Trusted, so that benign Reply-To mismatches from that domain stop triggering noisy false-positive banners.
2. As a security-conscious user, I want marking a domain as Trusted to never suppress hard phishing checks (SPF/DKIM/DMARC failure, Punycode spoofing, or deceptive link targets), so that spoofed emails pretending to be from a trusted domain are still caught.
3. As a user receiving recurring spam or impersonation attempts from a domain, I want to mark that domain as Suspicious or Blocked, so that future messages from it immediately display an elevated security warning.
4. As a user inspecting a message's Security Shield popover, I want one-click actions to Trust, Mark Suspicious, or Block the sender's domain and immediately see the updated security verdict without leaving the message.
5. As a privacy-focused user, I want to see a Privacy Shield summary in Settings → Privacy showing total trackers blocked, messages scanned, and the top blocked tracker hosts, so that I can verify Plume's tracking protection is actively working.
6. As a user managing multiple domain rules, I want to add, filter, update, and delete domain trust policies in Settings → Privacy with clear validation for malformed domains.
7. As a user evaluating Plume Mail in `--demo` mode, I want realistic pre-seeded domain trust policies and tracker analytics in both Settings → Privacy and message detail views, so that I can test the full workflow immediately.
8. As a bilingual user, I want all Privacy Control Center labels, policy statuses, empty states, and Security Shield policy notices in both English and Simplified Chinese with 100% key and placeholder parity.

## Implementation Decisions

- **Pure Domain Logic (`plume-core`)**:
  - Add `DomainTrustLevel` (`trusted`, `suspicious`, `blocked`), `DomainTrustPolicy`, `TrackerHostStat`, and `PrivacyShieldStats` in the security module, strictly under `#![forbid(unsafe_code)]`.
  - Provide deterministic `normalize_policy_domain(raw: &str) -> Result<String, String>` that extracts the host if an email address is given, trims whitespace, lowercases ASCII, strips leading/trailing dots, rejects empty strings, spaces, path/scheme separators, wildcards (`*`), and single-label/invalid hostnames.
  - Provide `apply_domain_trust_policy(report: &mut MessageSecurityReport, policy: Option<&DomainTrustPolicy>)`:
    - Records the active `applied_policy: Option<DomainTrustLevel>` and `policy_domain: Option<String>` on the security report.
    - When `Trusted`: suppresses soft/benign signals (e.g., Reply-To mismatch or display-name similarity when no hard auth/link/IDN failure exists) and recalculates risk level, while **never** removing or downgrading `spf/dkim/dmarc == Fail`, Punycode/IDN spoofing, or deceptive link-host mismatch warnings.
    - When `Suspicious`: adds a policy indicator and elevates risk level to at least Warning.
    - When `Blocked`: adds a high-severity policy indicator and elevates risk level to High/Danger.
- **Persistence & Analytics (`plume-store`)**:
  - Migrate SQLite schema to version 10 adding `domain_policies(domain TEXT PRIMARY KEY, level TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', created_at_ts INTEGER NOT NULL, updated_at_ts INTEGER NOT NULL)` and `message_tracker_stats(message_id TEXT PRIMARY KEY, account_id TEXT NOT NULL, blocked_count INTEGER NOT NULL, tracker_hosts_json TEXT NOT NULL, scanned_at_ts INTEGER NOT NULL)` (or cleanly aggregating persisted tracker counts on message detail / sync).
  - Support exact-domain and parent-domain lookup (e.g., `mail.partner.com` matches exact `mail.partner.com` first, then parent `partner.com`, stopping before public single-label TLDs) with deterministic precedence (`blocked` > `suspicious` > `trusted` if matching at same specificity, exact match wins over parent match).
  - Provide store operations for listing, upserting, deleting policies, recording tracker telemetry, and computing `PrivacyShieldStats` (total scanned messages, total trackers blocked, top N tracker hosts ordered by blocked count desc then host asc, policy counts by level).
- **Protocol & Daemon RPC (`plume-protocol`, `plume-daemon`)**:
  - Add typed RPC request/response structs for `security.list_policies`, `security.upsert_policy`, `security.delete_policy`, and `security.privacy_stats`.
  - Wire policy lookup + tracker telemetry recording into message detail security evaluation so opening any message reflects the latest domain trust policy immediately.
  - Seed realistic domain policies (e.g., `stripe.com` as `trusted`, `tracking-promo.example` as `blocked`, `billing-notice.example` as `suspicious`) and tracker stats in `--demo` mode so both Settings → Privacy and Message Detail work interactively without real accounts.
- **macOS SwiftUI Client (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - Add Codable models in `SecurityModels` and a dedicated `PlumeAPIClient` extension (`PlumeClient+SecurityPolicy`) calling the new RPC methods without modifying core `AppStore` state.
  - Create `PrivacyPolicyDashboardView` embedded in Settings → Privacy (`--open-settings privacy`) displaying:
    - Compact Privacy Shield KPI bar (Trackers Blocked, Messages Scanned, Active Policies) and Top Blocked Tracker Hosts with proportional horizontal bars (zero external charting libraries).
    - Domain Trust Policies card with segmented filter (`All` / `Trusted` / `Suspicious` / `Blocked`), inline Add Policy form (domain input, level picker, optional note, inline validation error), and per-row level switcher + remove button.
  - Enhance the Security Shield popover in `MessageDetailView` with the active policy badge (if any) and compact one-click buttons (**Trust Domain** / **Mark Suspicious** / **Block Domain** / **Remove Policy**) that persist via RPC and refresh the active message detail.
  - Add all new user-facing strings to both `en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings` with 100% key and placeholder parity.

## Testing Decisions

- **Rust Unit & Integration Tests**:
  - Domain normalization edge cases: email-to-domain extraction, uppercase/whitespace/trailing dot normalization, rejection of invalid domains/wildcards/IPs/single-label TLDs.
  - Policy evaluation safety invariants: verify `Trusted` suppresses benign Reply-To mismatch, and verify `Trusted` **NEVER** suppresses SPF/DKIM/DMARC `Fail`, Punycode/IDN homograph, or deceptive link-host mismatch.
  - SQLite v10 migration idempotency, CRUD round-trip, exact vs parent domain precedence, and `PrivacyShieldStats` aggregation ordering.
  - Daemon RPC tests for `security.list_policies`, `security.upsert_policy`, `security.delete_policy`, `security.privacy_stats`, and `--demo` initialization.
- **Swift Unit Tests**:
  - JSON decoding/encoding parity for `DomainTrustPolicy`, `DomainTrustLevel`, and `PrivacyShieldStats`.
  - Domain input validation and proportional bar width calculation helpers (avoiding NaN/division by zero).
  - EN/ZH localization parity verified by the existing Swift localization test suite.
- **Visual UI QA**:
  - Zero-Hijack Peekaboo capture of `--open-settings privacy` and message detail Security Shield in Light/Dark and EN/ZH scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Cloud-synced or shared community blocklists (Plume remains strictly local-first).
- Automatic SMTP-level rejection or server-side spam folder deletion (policies affect local security verdicts and visual indicators only).
- Raw RFC 5322 source/header viewer (covered by a separate existing spec).

## Further Notes

- Ensure all Rust crates maintain `#![forbid(unsafe_code)]` and zero clippy warnings (`-D warnings`).
- Ensure zero third-party Swift dependencies are added.
