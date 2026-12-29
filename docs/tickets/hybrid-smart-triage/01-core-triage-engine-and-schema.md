# 01: Core Triage Classifier, SQLite Schema & Inbox Category Filtering

**What to build:** Introduce `MailCategory` (`primary`, `promotions`, `newsletters`, `updates`), a deterministic local bilingual classifier in `plume-core`, idempotent SQLite schema migrations (`messages.mail_category`, `messages.category_source`, `sender_preferences.default_category`) with startup backfill, `messages.list` `category_filter` (`focused`, `noise`, or exact category), live `inbox_promotions` / `inbox_newsletters` counts in `SmartFolderCounts`, and realistic demo data spanning all four categories so Unified Inbox can filter noise at zero cost.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core` exposes `MailCategory` (`primary`, `promotions`, `newsletters`, `updates`), `MessageSummary` carries `category` and `category_source` with backwards-compatible serde defaults, `SenderPreference` carries optional `default_category`, and `SmartFolderCounts` carries `inbox_promotions` and `inbox_newsletters` with `#[serde(default)]`.
- [x] Deterministic local classifier accurately categorizes EN/ZH promotions, newsletters, transactional/CI updates, and human/OTP primary emails (never classifying OTP/security codes as promotions).
- [x] `plume-store` applies idempotent `ALTER TABLE` migrations on legacy databases without data loss, enforces precedence (`manual` > `sender_pref` > `rule`) during message upsert, backfills uncategorized rows, supports `category_filter` in `list_messages`, and reports accurate `inbox_promotions` / `inbox_newsletters` counts.
- [x] Demo seed data includes representative promotional, newsletter, transactional update, and primary emails so Unified Inbox split filtering is immediately verifiable.
- [x] Unit and SQLite integration tests cover classifier accuracy, migration safety, precedence, `category_filter`, and counts; `cargo test --workspace` and `cargo clippy --workspace --all-targets -- -D warnings` pass.
