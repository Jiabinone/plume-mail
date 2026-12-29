# Spec: Subscription Hub & RFC 8058 One-Click Unsubscribe

## Problem Statement

Even after promotional ads and newsletters are separated from the Focused inbox, users still accumulate dozens of forgotten mailing lists and recurring marketing senders. Unsubscribing today forces users to hunt for tiny footer links, open a browser, navigate dark-pattern confirmation pages, and manually clean up old issues from each sender. Worse, blindly fetching arbitrary links inside untrusted emails in the background introduces severe SSRF and tracking risks.

## Solution

Deliver **Subscription Hub & RFC 8058 One-Click Unsubscribe**, building directly on Stage 1's `MailCategory` and `SenderPreference` foundation:

1. **Native RFC 2369 / RFC 8058 Header Extraction & SSRF-Safe One-Click Unsubscribe**:
   - Parse `List-Unsubscribe` (HTTPS URL and `mailto:` address) and `List-Unsubscribe-Post` (`List-Unsubscribe=One-Click`) plus `is_automated` headers during mail sync, storing them in SQLite and feeding them directly into the deterministic triage classifier.
   - When a sender supports RFC 8058 One-Click over a validated **public HTTPS URL** (strict SSRF protection: reject non-HTTPS, loopback, private IPv4/IPv6, link-local, `.local`/`localhost`, DNS rebinding to private IPs, no redirects, no cookies, 10s timeout), Plume Mail sends the standard `POST` with `List-Unsubscribe=One-Click` in the background.
   - When a sender only provides a standard HTTPS page or `mailto:` address, Plume Mail never makes a blind background request; instead it returns the validated target so the client opens the browser or pre-fills a safe compose window.
   - Unsubscribing records `sender_preferences.unsubscribed_at_ts` (and optionally archives existing messages from that sender) so unsubscribed senders stay clearly marked and muted.
2. **Subscription Hub (`SmartFolder.subscriptions`) in Sidebar Smart Tools**:
   - Placed alongside `Verification Codes` and `Temp Mail` in the Sidebar's **Smart Tools** section.
   - Aggregates recurring subscription/promotional senders by normalized email address, showing total volume, 30-day message count, open/read rate, and an **"Inactive / Suggest Unsubscribe"** indicator for senders with repeated messages and low/zero opens.
   - Offers one-click **Unsubscribe**, **Unsubscribe & Archive History**, and non-destructive **Archive All From Sender**.
3. **On-Demand AI Newsletter Digest (`ai.digest_subscriptions`)**:
   - Provides a single opt-in **"AI Digest"** button inside the Subscription Hub that synthesizes recent unread newsletters into one concise editorial card with source references—zero background token burn, with realistic bilingual Demo Mode output.
4. **Quick Unsubscribe in Reading Pane & Settings Visibility**:
   - Emails carrying unsubscribe metadata expose a compact **"Unsubscribe"** action right on the Reading Pane triage banner.
   - Settings' Remembered Senders list surfaces `Unsubscribed` badges with one-click reset.

## User Stories

1. As a user overwhelmed by recurring newsletters, I want a dedicated **Subscriptions** view under Smart Tools showing all subscription senders grouped cleanly, so that I can audit every list in one place.
2. As a user auditing subscriptions, I want to see each sender's 30-day email volume and my read rate, with low-read-rate "zombie" subscriptions highlighted, so that I immediately know which lists to drop.
3. As a user unsubscribing from a compliant mailing list, I want a native one-click **Unsubscribe** button that executes RFC 8058 in the background without opening my browser, so that opting out takes one second.
4. As a security-conscious user, I want background one-click HTTP POST strictly restricted to public HTTPS endpoints with private-IP / loopback / redirect blocking and no cookies, so that malicious emails cannot probe my local network (SSRF) or silently trigger unsafe GET links.
5. As a user unsubscribing from a sender that only supplies a web preferences link or `mailto:` header, I want Plume Mail to safely open that link or pre-fill an unsubscribe email instead of silently failing or sending unsafe background requests.
6. As a user cleaning up after opting out, I want an option to **Unsubscribe & Archive History** (non-destructive Archive, never permanent delete), so that old blasts disappear from my inbox in one action.
7. As a user reading a newsletter or promotional email in the Reading Pane, I want a compact **Unsubscribe** button right on the triage banner when the email provides unsubscribe headers, so that I don't need to scroll to the footer or switch views.
8. As a user with several unread newsletters, I want an on-demand **AI Digest** button in the Subscription Hub that condenses recent unread newsletters into one scannable summary card with links back to the original messages, so that I can catch up in 30 seconds without burning background tokens.
9. As a user reviewing remembered sender rules in Settings, I want to see which senders I have unsubscribed from and reset any entry in one click.
10. As a user syncing real IMAP/Gmail/Graph/JMAP mail, I want `List-Unsubscribe` and `is_automated` headers persisted into the local store and fed into the Stage 1 triage engine, so that header-based newsletters are classified accurately even without keyword heuristics.
11. As a bilingual user, I want all Subscription Hub labels, read-rate indicators, unsubscribe confirmations, AI digest cards, and error messages localized cleanly in both Simplified Chinese and English.

## Implementation Decisions

### Header Parsing & SSRF Guard (`plume-core`)
- Add a dedicated `unsubscribe` module in `plume-core`:
  - `parse_list_unsubscribe_headers(list_unsubscribe: Option<&str>, list_unsubscribe_post: Option<&str>) -> UnsubscribeInfo` parsing RFC 2369 `<...>` bracketed comma-separated URIs into optional `https_url`, optional `mailto`, and `one_click: bool` (true only when both a valid `https://` URL is present and `List-Unsubscribe-Post` contains `List-Unsubscribe=One-Click`, case-insensitive).
  - `validate_public_https_url(url: &str) -> Result<Url, String>` rejecting non-`https` schemes, embedded credentials, `localhost`/`.local`/`.internal` hostnames, and literal private/loopback/link-local/unspecified/multicast IPs, plus an async DNS-checked host IP validator used right before executing the RFC 8058 POST.
- Extend `FetchedMessage` with `list_unsubscribe: Option<String>` and `list_unsubscribe_post: Option<String>`.
- Extend `MessageSummary` with optional `unsubscribe_url`, `unsubscribe_mailto`, and `unsubscribe_one_click: bool` (`#[serde(default)]`).
- Extend `SenderPreference` with `unsubscribed_at_ts: Option<i64>` (`#[serde(default)]`), updating `is_empty()`.
- Extend `SmartFolder` with `Subscriptions` (`"subscriptions"`) and `SmartFolderCounts` with `subscriptions: u64` (`#[serde(default)]`).

### Mail Backends & SQLite Store (`plume-imap`, `plume-gmail`, `plume-graph`, `plume-jmap`, `plume-store`)
- Extract `List-Unsubscribe` and `List-Unsubscribe-Post` headers during IMAP MIME parsing (and populate gracefully across Gmail/Graph/JMAP backends).
- Add idempotent `ALTER TABLE` migrations in `plume-store`:
  - `messages`: `is_automated INTEGER NOT NULL DEFAULT 0`, `list_unsubscribe_url TEXT`, `list_unsubscribe_mailto TEXT`, `list_unsubscribe_post INTEGER NOT NULL DEFAULT 0`.
  - `sender_preferences`: `unsubscribed_at_ts INTEGER`.
- Pass real `is_automated` and `has_list_unsubscribe` flags into `plume_core::triage::classify_message` during `upsert_message` and `backfill_mail_categories`.
- Implement store operations:
  - `list_subscriptions(now_ts)` aggregating non-trash, non-draft messages that either have unsubscribe metadata or belong to `newsletters`/`promotions` (grouped by normalized `from_addr`), computing `total_count`, `recent_30d_count`, `unread_count`, `read_rate_pct`, `is_inactive` (`recent_30d_count >= 2 && read_rate_pct <= 20`, or `total_count >= 3 && read_rate_pct == 0`), latest message preview, unsubscribe capability, and `unsubscribed_at_ts`.
  - `mark_sender_unsubscribed(sender_addr, now_ts)` setting `sender_preferences.unsubscribed_at_ts = Some(now_ts)` (preserving existing translation/paper/category overrides).
  - `archive_sender_messages(sender_addr)` moving non-trash/non-archive/non-draft messages from that sender to the account's Archive folder locally and returning affected message IDs.

### Daemon RPCs & AI Digest (`plume-protocol`, `plume-ai`, `plume-daemon`)
- Add RPCs:
  - `subscriptions.list`: returns `Vec<SubscriptionSenderSummary>` sorted by active (non-unsubscribed) inactive-first, then 30-day volume descending.
  - `subscriptions.unsubscribe`: accepts `{ sender_addr, message_id?, archive_existing: bool }`. Resolves unsubscribe info (from specified message or latest message from sender):
    - If `one_click` and public HTTPS URL passes SSRF + DNS check: in non-demo mode performs HTTP `POST` (`Content-Type: application/x-www-form-urlencoded`, body `List-Unsubscribe=One-Click`, `redirect::Policy::none()`, no cookies, 10s timeout); in Demo mode simulates immediate 200 OK without network access. Marks sender unsubscribed, optionally archives existing messages, emits `MessageUpdated` + `counts_updated`, and returns `{ status: "unsubscribed_one_click", ... }`.
    - Else if `unsubscribe_url` is a valid public `https://` URL: marks sender unsubscribed (optional archive), returns `{ status: "open_url", target_url }`.
    - Else if `unsubscribe_mailto` is present: marks sender unsubscribed (optional archive), returns `{ status: "open_mailto", target_mailto }`.
    - Else (no unsubscribe header): marks sender unsubscribed + sets `default_category = promotions` (muted/filtered), optionally archives existing, returns `{ status: "muted_locally" }`.
  - `subscriptions.archive_sender`: non-destructively archives existing inbox messages from `sender_addr`, emits `MessageUpdated` + `counts_updated`.
  - `ai.digest_subscriptions`: accepts `{ output_language? }`, gathers up to 8 recent unread newsletter/subscription messages, invokes `AiClient::digest_subscriptions` (or realistic bilingual Demo digest), and returns `{ headline, items: [{ sender_name, subject, takeaway, message_id }], generated_at_ts }`.

### macOS Client UI (`PlumeModels`, `PlumeClient`, `PlumeApp`)
- Add `SmartFolder.subscriptions` in Sidebar under Smart Tools (between Verification Codes and Temp Mail) and wire `--view subscriptions` launch routing for Zero-Hijack verification.
- Build `SubscriptionHubView` (2-pane inside content + detail columns of `MainSplitView`, matching `TempMailView` + Plume Atelier tokens):
  - List column: header with total subscription count + **"✨ AI 订阅速览"** button, filter tabs (`全部` / `低活跃建议退订` / `已退订`), and sender cards showing sender name/address, 30-day volume, read-rate badge, one-click support badge, and zombie indicator.
  - Detail column: optional collapsible **AI 订阅速览** card (when generated) + selected sender management card with stats, **一键退订** / **退订并归档** / **归档历史** actions, and list of recent emails from that sender (clicking jumps to or previews the email).
- Upgrade `MessageDetailView` `triageBanner` with a compact **退订** (`Unsubscribe`) button whenever `detail.summary.hasUnsubscribeAction` is true, and update `SettingsView` Remembered Senders list to display an `已退订` (`Unsubscribed`) pill when `pref.unsubscribedAtTs != nil`.

## Testing Decisions

1. **Header Parser & SSRF Guard Seam (`plume-core`)**: Pure unit tests for RFC 2369 multi-URI `<https://...>, <mailto:...>` parsing, RFC 8058 `List-Unsubscribe-Post` matching, and strict SSRF rejection (`http://`, `127.0.0.1`, `10.0.0.1`, `169.254.169.254`, `[::1]`, `localhost`, `foo.local`, embedded userinfo) vs valid public HTTPS URLs.
2. **Store Aggregation & Migration Seam (`plume-store`)**: SQLite tests for idempotent migration on legacy DBs, `list_subscriptions` read-rate & zombie calculation, `mark_sender_unsubscribed` preserving other sender preferences, `archive_sender_messages`, and real `has_list_unsubscribe` feeding `classify_message`.
3. **Daemon RPC, RFC 8058 POST & AI Digest Seam (`plume-ai`, `plume-daemon`)**:
   - Local mock HTTP server test verifying exact RFC 8058 `POST` method, `Content-Type`, body `List-Unsubscribe=One-Click`, and non-2xx error handling.
   - SSRF rejection integration test ensuring private/loopback URLs never trigger a background POST.
   - `subscriptions.list`, `subscriptions.unsubscribe` (demo one-click, open_url fallback, muted_locally fallback, `archive_existing`), `subscriptions.archive_sender`, and `ai.digest_subscriptions` (enabled mock AI, demo mode, disabled error) RPC tests.
4. **Swift Models, Client Socket Contract & Localization Seam (`PlumeAppTests`)**:
   - `SubscriptionSenderSummary`, `SubscriptionUnsubscribeResult`, `AiSubscriptionDigestResult`, `SmartFolder.subscriptions`, and `SenderPreference.unsubscribedAtTs` decoding/encoding + EN/ZH localization parity + zero orphaned keys.
   - Unix-socket round-trip contract test for `subscriptions.list`, `subscriptions.unsubscribe`, `subscriptions.archive_sender`, and `ai.digest_subscriptions`.
5. **Visual QA Seam**:
   - Zero-Hijack background screenshots of `--view subscriptions` (dark + light + AI Digest expanded) and Reading Pane unsubscribe button scored with `decision-gate --preset ui-qa` (`PASS`, `>= 3.2/4`).

## Out of Scope

- Automated background `mailto:` sending without user confirmation (always opens pre-filled Compose or browser).
- Auto-deleting unsubscribed emails (only non-destructive Archive).
- HEY-style first-time Stranger Screener gate and natural-language rule compiler (reserved for Stage 3).
