# Per-Account Out-of-Office (Vacation Auto-Responder) Engine & Studio

## Problem Statement

Going on PTO, business travel, or national holidays is a universal email workflow, yet Plume Mail currently has no per-account **Out-of-Office (Vacation Auto-Responder)** management. Users must log into each provider's webmail separately to configure vacation replies—and naive auto-responders are notorious for triggering infinite mail loops with mailing lists, newsletters, and `no-reply@` notifications.

## Solution

Build an end-to-end, RFC 3834–safe **Per-Account Out-of-Office Studio** spanning Rust core logic, SQLite persistence, Daemon JSON-RPC, Swift client/models, and a native Settings → Accounts UI:

1. **Pure-Rust RFC 3834 Eligibility & Loop-Prevention Engine (`crates/plume-core/src/ooo.rs`)**:
   - `#![forbid(unsafe_code)]`, zero `.unwrap()`/`panic!`.
   - `OutOfOfficeConfig`: per-account `account_id`, `enabled`, `start_ts` (optional schedule start), `end_ts` (optional schedule end), `subject_prefix` (default `"Out of Office:"`), `body_template`, `only_known_senders` (optional restrict to known/non-automated contacts), `reply_once_per_sender_days` (clamped `1..=30`, default `7`), `excluded_domains: Vec<String>`, `updated_at_ts`.
   - `evaluate_ooo_eligibility(...) -> OutOfOfficeDecision`: deterministic RFC 3834 guard returning `Eligible` or a structured skip reason:
     - `Disabled` / `OutsideSchedule` (respects `start_ts`..`end_ts`)
     - `SelfSender` (never reply to own account address)
     - `AutomatedOrList` (skips `is_automated`, `list_unsubscribe_url`/`mailto`, `no-reply@` / `noreply@` / `mailer-daemon@` / `postmaster@` / `bounce@` / `notifications@`)
     - `ExcludedDomain` (matches configured `excluded_domains`)
     - `CooldownActive` (already replied to this sender within `reply_once_per_sender_days`)
     - `NotKnownSender` (when `only_known_senders` is enabled and sender is not in known contacts/VIPs)
   - `render_ooo_reply(...)`: renders safe reply subject (`Out of Office: <original>`) and body with `Auto-Submitted: auto-replied` loop-prevention semantics.

2. **SQLite Persistence (`crates/plume-store/`)**:
   - Idempotent schema migration adding:
     - `account_out_of_office` (`account_id TEXT PRIMARY KEY`, `config_json TEXT NOT NULL`, `updated_at_ts INTEGER NOT NULL`)
     - `ooo_reply_log` (`account_id TEXT NOT NULL`, `sender_addr TEXT NOT NULL`, `last_replied_ts INTEGER NOT NULL`, `PRIMARY KEY (account_id, sender_addr)`)
   - Clean sibling modules `crates/plume-store/src/ops/ooo.rs` and `crates/plume-store/src/store_ooo.rs` exposing `get_ooo_config`, `list_ooo_configs`, `set_ooo_config`, `record_ooo_reply`, `get_ooo_reply_ts`, and `clear_ooo_reply_log`.

3. **Daemon JSON-RPC (`crates/plume-daemon/src/rpc/ooo.rs`)**:
   - `accounts.list_ooo`: returns all configured `OutOfOfficeConfig` records.
   - `accounts.get_ooo`: `{ "account_id": "..." }` → `OutOfOfficeConfig` (returns sensible default if not yet configured).
   - `accounts.set_ooo`: validates `start_ts <= end_ts` (when both present), clamps `reply_once_per_sender_days` to `1..=30`, persists config, and returns saved config.
   - `accounts.preview_ooo`: `{ "account_id": "...", "config": OutOfOfficeConfig?, "limit": 20 }` → runs `evaluate_ooo_eligibility` read-only against the account's recent inbox messages and returns `OutOfOfficePreviewReport` (`eligible_count`, `skipped_count`, `items: Vec<OutOfOfficePreviewItem>` with sender, subject, decision, and skip reason), working seamlessly in both live and `--demo` modes!

4. **Native macOS Settings → Accounts UI (`OutOfOfficeStudioSheetView.swift`)**:
   - Add `OutOfOfficeSettingsCard` directly below `SignatureStudioSettingsCard` in `SettingsView+Accounts.swift` (minimal ~10-line addition, keeping file well under 800 lines), displaying how many accounts currently have an active or scheduled Out-of-Office responder.
   - Clicking **Configure** opens `OutOfOfficeStudioSheetView` (760×600 Atelier sheet):
     - Account picker sidebar/segmented selector with Active/Scheduled/Off status dot per account.
     - Toggle Enable, Schedule Start/End date pickers, Subject Prefix, Message Body editor, and 3 one-click EN/ZH bilingual presets (**Annual Leave**, **Business Travel**, **National Holiday**).
     - RFC 3834 Safety Guardrails section: Cooldown days stepper (`1–30` days), Known Senders Only toggle, Excluded Domains chips.
     - **Live Dry-Run Preview** tab/section calling `accounts.preview_ooo` so users immediately see which recent inbox senders WOULD receive an auto-reply vs which automated/list/cooldown senders are safely skipped!
   - Self-contained EN/ZH parity in `OutOfOfficeL10n.swift`.

## User Stories

1. As a user going on vacation or a business trip, I want to configure a scheduled Out-of-Office auto-reply per email account directly inside Plume Mail Settings → Accounts.
2. As a careful user, I want RFC 3834 loop-prevention guardrails (skipping mailing lists, `no-reply@`, automated notifications, self-address, and enforcing a per-sender cooldown) enabled by default.
3. As a user about to enable Out-of-Office, I want a live Dry-Run Preview against my recent inbox messages showing exactly who would vs wouldn't get auto-replied and why.
4. As a bilingual user, I want one-click EN/ZH vacation templates and 100% localized controls.

## Technical Constraints & File Boundaries

- Rust `#![forbid(unsafe_code)]` across all crates; zero `.unwrap()`/`panic!` in production code.
- Zero third-party Swift dependencies (`apple/Package.swift` unchanged).
- Strict file-size compliance: all new files ≤ 800 lines; `SettingsView+Accounts.swift` stays ≤ 720 lines; `crates/plume-store/src/schema.rs` stays ≤ 620 lines.
- Completely orthogonal `owned_paths` from all other tickets.
