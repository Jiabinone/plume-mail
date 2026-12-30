# 01: Domain Trust Policy, Tracker Shield Analytics & Privacy Control Center

**What to build:** End-to-end persistent Domain Trust Policy (`Trusted` / `Suspicious` / `Blocked`) and Tracker Shield Analytics across Rust (`plume-core`, `plume-protocol`, `plume-store` schema v10, `plume-daemon` RPC + `--demo`) and native macOS SwiftUI (Settings → Privacy Control Center + one-click Trust/Suspicious/Block controls in the Message Detail Security Shield popover), with 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths (Strict Boundary)
Only create or modify files within these paths:
- `crates/plume-core/src/security.rs`
- `crates/plume-core/src/lib.rs`
- `crates/plume-protocol/src/lib.rs`
- `crates/plume-store/src/schema.rs`
- `crates/plume-store/src/ops.rs`
- `crates/plume-daemon/src/rpc.rs`
- `crates/plume-daemon/src/demo.rs`
- `apple/Sources/PlumeModels/SecurityModels.swift`
- `apple/Sources/PlumeClient/PlumeClient+SecurityPolicy.swift`
- `apple/Sources/PlumeApp/Views/PrivacyPolicyDashboardView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Sources/PlumeApp/Resources/en.lproj/Localizable.strings`
- `apple/Sources/PlumeApp/Resources/zh-Hans.lproj/Localizable.strings`
- `apple/Tests/PlumeModelsTests/DomainTrustPolicyTests.swift`

## Acceptance Criteria

- [ ] **Rust Domain & Safety Invariants (`plume-core`)**: `DomainTrustLevel`, `DomainTrustPolicy`, `TrackerHostStat`, `PrivacyShieldStats`, `normalize_policy_domain`, and `apply_domain_trust_policy` are implemented under `#![forbid(unsafe_code)]`; `Trusted` suppresses benign Reply-To/display-name noise while **never** suppressing SPF/DKIM/DMARC `Fail`, Punycode/IDN spoofing, or deceptive link-host mismatch; `Suspicious` elevates to Warning and `Blocked` elevates to High/Danger.
- [ ] **SQLite Schema v10 & Store Ops (`plume-store`)**: Migration to schema v10 creates `domain_policies` and `message_tracker_stats` cleanly and idempotently; CRUD operations, exact-over-parent domain matching, and deterministic `PrivacyShieldStats` aggregation are covered by unit tests.
- [ ] **Daemon RPC & Demo Mode (`plume-protocol`, `plume-daemon`)**: `security.list_policies`, `security.upsert_policy`, `security.delete_policy`, and `security.privacy_stats` are wired into the RPC dispatcher; message detail security analysis applies active domain policies and records tracker stats; `--demo` seeds interactive policies and tracker telemetry.
- [ ] **Settings → Privacy Control Center (`PlumeApp`)**: `PrivacyPolicyDashboardView` renders inside Settings → Privacy (`--open-settings privacy`) with Privacy Shield KPI summary, Top Blocked Tracker Hosts bar visualization, filterable Domain Trust Policy list, inline Add Policy form with validation, and per-row edit/delete controls.
- [ ] **Message Detail Security Shield Actions (`MessageDetailView`)**: Security Shield popover shows active domain policy status and offers one-click Trust / Mark Suspicious / Block / Remove Policy actions that persist via RPC and refresh the active message security report.
- [ ] **EN/ZH Parity & Quality Gates**: All new strings exist in both `en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings` with matching placeholders; `cargo test --workspace`, `cargo clippy --workspace --all-targets -- -D warnings`, `swift test --package-path apple`, and Zero-Hijack UI QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
