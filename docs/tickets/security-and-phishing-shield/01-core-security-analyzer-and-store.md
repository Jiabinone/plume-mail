# 01: Core Security & Phishing Analyzer, Tracker Classifier & SQLite Persistence

**What to build:** Plume Mail deterministically evaluates incoming and cached messages for SPF/DKIM/DMARC authentication status, display-name spoofing, Reply-To domain mismatch, Punycode/homograph domains, HTML link-text vs destination-domain mismatches, and remote tracking pixels, persisting lightweight auth/risk columns in SQLite and exposing a full `MessageSecurityReport` on `MessageDetail`.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core::security` provides documented `AuthCheckStatus`, `EmailAuthResults`, `SecurityRiskLevel`, `SecuritySignalKind`, `SecuritySignal`, `MismatchedLink`, `MessageSecurityReport`, `parse_authentication_results`, and `analyze_message_security` with multi-part TLD awareness (`.com.cn`, `.co.uk`, etc.).
- [x] `plume-core::sanitize::SanitizedHtml` classifies and counts blocked tracking pixels/tracker domains (`blocked_tracker_count`, `tracker_hosts`) alongside `blocked_remote_count`.
- [x] `plume-core::types::MessageDetail` includes `#[serde(default)] pub security: MessageSecurityReport`, and `FetchedMessage` / `UpsertMessageInput` accept optional `authentication_results` and `reply_to`.
- [x] `plume-store` idempotently migrates `auth_spf`, `auth_dkim`, `auth_dmarc`, `reply_to_addr`, and `security_risk_level` on `messages`, populates them during `upsert_message`, and builds the complete `MessageSecurityReport` in `get_message_detail`.
- [x] Strict TDD unit and SQLite integration tests pass (`cargo test -p plume-core -p plume-store && cargo clippy -p plume-core -p plume-store --all-targets -- -D warnings`).
