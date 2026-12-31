# Auto-Expiry & Inbox Retention Policies (`inbox-retention-and-auto-sweep`)

## Problem Statement
Heavy email users accumulate hundreds of expired 2FA/OTP verification codes, read promotions, newsletters, and automated notifications every week. Even with Split Inbox and First-Time Sender Screener, stale messages linger in the inbox indefinitely, cluttering search results and bloating local storage. Users need native, local-first, guardrail-protected **time-based retention & auto-sweep policies** with dry-run previews and background execution.

## Architecture & Scope

### 1. Rust Core (`crates/plume-core/src/retention.rs`)
- Strictly `#![forbid(unsafe_code)]`; no non-test `unwrap()`/`panic!()`.
- Domain types (all `Serialize`/`Deserialize` with `snake_case`):
  - `RetentionScope`:
    - `Otp` (messages with extracted `otp_code`)
    - `Promotions` (`category = 'promotions'`)
    - `Newsletters` (`category = 'newsletters'`)
    - `Notifications` (`category = 'updates'`)
    - `SenderDomain { domain: String }` (lowercased, normalized sender domain)
  - `RetentionAction`: `Archive`, `Trash`
  - `RetentionPolicy`: `id`, `name`, `enabled`, `scope`, `older_than_days` (clamped `1..=365`), `only_if_read`, `exclude_starred`, `exclude_pinned`, `exclude_vip`, `action`, `last_run_ts`, `last_matched_count`, `created_at_ts`, `updated_at_ts`
  - `RetentionPreview`: `policy_id`, `matched_count`, `sample_messages: Vec<MessageSummary>` (capped at 20)
  - `RetentionRunResult`: `policy_id`, `affected_count`, `action`, `ran_at_ts`
- Pure validation & normalization helpers (`normalize_retention_domain`, `clamp_retention_days`, `default_retention_presets()`).
- Safety-first defaults: `exclude_starred = true`, `exclude_pinned = true`, `exclude_vip = true`, `only_if_read = true` (false for `Otp` preset).

### 2. SQLite Persistence (`crates/plume-store/`)
- Schema migration v12 (`crates/plume-store/src/schema.rs`):
  - Table `retention_policies`:
    ```sql
    CREATE TABLE IF NOT EXISTS retention_policies (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 0,
        scope_kind TEXT NOT NULL,
        scope_value TEXT NOT NULL DEFAULT '',
        older_than_days INTEGER NOT NULL,
        only_if_read INTEGER NOT NULL DEFAULT 1,
        exclude_starred INTEGER NOT NULL DEFAULT 1,
        exclude_pinned INTEGER NOT NULL DEFAULT 1,
        exclude_vip INTEGER NOT NULL DEFAULT 1,
        action TEXT NOT NULL,
        last_run_ts INTEGER,
        last_matched_count INTEGER NOT NULL DEFAULT 0,
        created_at_ts INTEGER NOT NULL,
        updated_at_ts INTEGER NOT NULL
    );
    ```
  - Record schema version `12` in `schema_version`.
- Store operations (`crates/plume-store/src/ops/retention.rs`):
  - `list_retention_policies() -> Result<Vec<RetentionPolicy>>`
  - `upsert_retention_policy(policy: RetentionPolicy) -> Result<RetentionPolicy>`
  - `delete_retention_policy(policy_id: String) -> Result<bool>`
  - `preview_retention_policy(policy_id: String, now_ts: i64, sample_limit: usize) -> Result<RetentionPreview>`
    - Queries inbox messages (excluding Trash/Spam/Sent/Drafts/Archive) older than `now_ts - older_than_days * 86400`, matching `scope`, and respecting `only_if_read`, `exclude_starred`, `exclude_pinned`, `exclude_vip` (via `sender_preferences.is_vip = 1`).
    - Strictly read-only; returns exact total count + up to `sample_limit` (max 20) `MessageSummary` rows ordered by `date_ts ASC`.
  - `execute_retention_policy(policy_id: String, now_ts: i64) -> Result<RetentionRunResult>`
    - Runs the exact same filter, moves matched messages to each account's Archive or Trash folder (marking read when archiving/trashing), updates `last_run_ts` and `last_matched_count`, and returns `RetentionRunResult`.
  - `execute_due_retention_policies(now_ts: i64, min_interval_secs: i64) -> Result<Vec<RetentionRunResult>>`
    - Executes enabled policies whose `last_run_ts` is `None` or older than `now_ts - min_interval_secs`.

### 3. Protocol, Daemon RPC & Scheduler (`crates/plume-protocol/`, `crates/plume-daemon/`)
- Protocol types in `crates/plume-protocol/src/retention.rs` (re-exported in `lib.rs`):
  - `RetentionPolicyIdParams`, `RetentionPolicyUpsertParams`, `RetentionPreviewParams`, `RetentionListResult`.
- RPC handlers in `crates/plume-daemon/src/rpc/retention.rs` (wired in `rpc/mod.rs`):
  - `retention.list`
  - `retention.upsert`
  - `retention.delete`
  - `retention.preview`
  - `retention.run` (emits `emit_counts` when `affected_count > 0`)
- Scheduler (`crates/plume-daemon/src/scheduler.rs`):
  - Periodic background sweep every 30 minutes (`1800s`) for enabled policies not run in the last 6 hours (`21600s`).
  - In `--demo` mode, automatic background mutation is skipped so demo preview counts remain deterministic until the user explicitly clicks **Sweep Now**.
- Demo Fixtures (`crates/plume-daemon/src/demo/fixtures.rs` & `demo/mod.rs`):
  - Seeds 3 realistic policies (Expired OTPs > 1d, Read Promotions > 7d, Read Newsletters > 14d) and ensures aged demo OTP/promo messages exist so dry-run preview immediately displays realistic matched messages.

### 4. macOS SwiftUI Client (`apple/Sources/`)
- Models & Self-Contained L10n (`RetentionModels.swift`, `RetentionL10n.swift` with 100% EN/ZH-Hans parity).
- Client (`PlumeClient+Retention.swift`) & `@Observable` Controller (`RetentionController.swift`, zero edits to `AppStore.swift`).
- UI (`RetentionPoliciesView.swift`, embedded cleanly in `SettingsView+Rules.swift`):
  - Plume Atelier section card **"Auto-Expiry & Inbox Retention"** below Saved Rules.
  - Quick Preset chips (Expired OTPs · Read Promotions · Read Newsletters · Read Notifications) + "+ New Policy" editor sheet (scope, domain input if `SenderDomain`, age days stepper, action Archive/Trash, safety guardrail toggles).
  - Each policy row shows enabled toggle, scope/age/action summary, safety badges (protects Starred · Pinned · VIP), last-sweep metadata, **Preview** button (opens Dry-Run Preview sheet listing exact count & sample messages), and **Sweep Now** button with inline status toast.
  - Respects `accessibilityReduceMotion`, light/dark palettes, and EN/ZH localization.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; Rust `#![forbid(unsafe_code)]`.
- Production files ≤ 800 lines; test files ≤ 1000 lines.
- No remote server auto-deletion without moving through standard local Archive/Trash semantics.
