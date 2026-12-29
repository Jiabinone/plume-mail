# 01: RFC 2369/8058 Header Parsing, SSRF Guard & Subscription Store Aggregation

**What to build:** Parse `List-Unsubscribe` and `List-Unsubscribe-Post` headers with a strict SSRF-safe public HTTPS validator in `plume-core`, wire them through mail backends and idempotent SQLite migrations into `plume-store` (also feeding real `is_automated` and `has_list_unsubscribe` flags into the triage classifier), add `SmartFolder::Subscriptions` + counts + sender subscription aggregation (`list_subscriptions`, `mark_sender_unsubscribed`, `archive_sender_messages`), and enrich Demo seed data with realistic RFC 8058, standard-URL, and low-read-rate subscription senders.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core` provides `unsubscribe` module (`parse_list_unsubscribe_headers`, `validate_public_https_url`, `is_private_or_disallowed_ip`), `SmartFolder::Subscriptions`, `SmartFolderCounts.subscriptions` (`#[serde(default)]`), `SubscriptionSenderSummary`, `MessageSummary` unsubscribe fields (`unsubscribe_url`, `unsubscribe_mailto`, `unsubscribe_one_click`), `SenderPreference.unsubscribed_at_ts`, and `FetchedMessage` `list_unsubscribe` / `list_unsubscribe_post`.
- [x] `plume-imap` extracts `List-Unsubscribe` and `List-Unsubscribe-Post` headers from raw MIME messages; `plume-gmail`, `plume-graph`, and `plume-jmap` populate the new fields cleanly without compilation warnings.
- [x] `plume-store` applies idempotent `ALTER TABLE` migrations (`messages.is_automated`, `messages.list_unsubscribe_url`, `messages.list_unsubscribe_mailto`, `messages.list_unsubscribe_post`, `sender_preferences.unsubscribed_at_ts`), passes real `is_automated` / `has_list_unsubscribe` into triage classification, and implements `list_subscriptions`, `mark_sender_unsubscribed`, and `archive_sender_messages`.
- [x] Demo data includes multiple subscription senders (including RFC 8058 one-click, standard web-link, and a 0%-read zombie sender) so Subscription Hub works immediately in `--demo` mode.
- [x] TDD unit and SQLite tests cover header parsing, SSRF rejection, migration safety, subscription aggregation/read-rate math, and archive/unsubscribed persistence; `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings` passes.
