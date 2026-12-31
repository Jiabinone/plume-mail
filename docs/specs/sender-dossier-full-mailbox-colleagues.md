# Sender Dossier Full-Mailbox Historical Colleague Discovery

## Context & Goal
`sender-dossier-relationship-intel-01` introduced the same-organization Colleagues graph in the Sender Dossier card, powered by `SenderRelationshipEngine.discoverColleagues(...)`. Currently, discovery only scans in-memory `ContactAutocompleteStore` suggestions and currently loaded `loadedMessages` (plus `profile.recentMessages`), which misses historical colleagues whose messages live in archived or unloaded folders.

This cleanup ticket closes `CLOSING_CLEANUP_QUEUE[25]` by adding a bounded full-mailbox SQLite colleague query inside `plume-store`'s `get_sender_profile(...)`, returning structured `colleagues` on `SenderProfile`, and merging them cleanly in Swift's `SenderRelationshipEngine`.

## Technical Design

### 1. Rust Core Model (`crates/plume-core/src/types/message.rs`)
- Add a lightweight serializable struct (automatically re-exported via `pub use types::*;` in `plume-core/src/lib.rs`):
  ```rust
  #[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
  pub struct SenderColleague {
      pub email: String,
      #[serde(default)]
      pub display_name: Option<String>,
      pub message_count: u64,
  }
  ```
- Extend `SenderProfile` with:
  ```rust
  #[serde(default)]
  pub colleagues: Vec<SenderColleague>,
  ```
  so existing JSON clients and caches remain 100% backward-compatible.

### 2. Rust Store Query (`crates/plume-store/src/ops/senders.rs`)
- Add helper `extract_organization_domain(normalized_sender: &str) -> Option<&str>`:
  - Splits on the last `@`, lowercases, rejects empty or invalid domains without `.`, and skips major public/consumer email providers (`gmail.com`, `googlemail.com`, `outlook.com`, `hotmail.com`, `live.com`, `msn.com`, `icloud.com`, `me.com`, `mac.com`, `yahoo.com`, `ymail.com`, `proton.me`, `protonmail.com`, `qq.com`, `163.com`, `126.com`, `sina.com`, `foxmail.com`, `yeah.net`, `aliyun.com`, `fastmail.com`, `aol.com`, `zoho.com`, `gmx.com`, `mail.com`, `hey.com`, `yandex.com`, `pm.me`).
- Add helper `is_automated_local_part(local_part: &str) -> bool`:
  - Matches the same automated exact local parts (`noreply`, `no-reply`, `donotreply`, `do-not-reply`, `mailer-daemon`, `postmaster`, `bounce`, `bounces`, `notifications`, `notification`, `alerts`, `alert`, `newsletter`, `newsletters`, `updates`, `billing`, `invoices`, `receipts`, `support`, `help`, `info`, `hello`, `team`, `admin`, `security`, `system`, `automated`, `auto`, `bot`, `robot`, `daemon`, `calendar-notification`) and prefixes (`noreply`, `no-reply`, `donotreply`, `do-not-reply`, `mailer-daemon`, `bounce+`, `notifications+`, `auto-`).
- Add `query_domain_colleagues(conn: &Connection, normalized_sender: &str, domain: &str, max_colleagues: usize) -> StoreResult<Vec<SenderColleague>>`:
  - Queries across ALL visible non-trash, non-draft, non-junk messages in `messages` (same visibility exclusion rules as `get_sender_profile`, including archive and custom folders) where:
    - `lower(trim(m.from_addr)) LIKE '%@' || ?1` (and exact domain match after `@` verified in Rust to prevent subdomain collisions)
    - `lower(trim(m.from_addr)) != ?2`
  - Deduplicates messages by `(account_id, COALESCE(NULLIF(trim(message_id_header), ''), id))`.
  - Aggregates per colleague email: deduplicated `COUNT(*)` and latest non-empty `from_name` (or richest display name).
  - Filters out automated local parts and non-exact domain matches in Rust, sorts by `message_count DESC, email ASC`, and caps to `max_colleagues` (12).
- Call `query_domain_colleagues` inside `get_sender_profile` when `extract_organization_domain(&normalized)` returns `Some(domain)` (otherwise `Vec::new()`).

### 3. Swift Models & Relationship Engine (`apple/Sources/PlumeModels`)
- **`apple/Sources/PlumeModels/ProductivityModels.swift`**:
  - Add `SenderProfileColleague: Codable, Sendable, Equatable` (`email: String`, `displayName: String?`, `messageCount: UInt64`, snake_case `CodingKeys`).
  - Add `public var colleagues: [SenderProfileColleague]` (default `[]`) to `SenderProfile`, decoded via `decodeIfPresent([SenderProfileColleague].self, forKey: .colleagues) ?? []`.
- **`apple/Sources/PlumeModels/SenderRelationshipEngine.swift`**:
  - Update `discoverColleagues(...)` to accept `profileColleagues: [SenderProfileColleague]` from `profile?.colleagues ?? []`.
  - Merge `profileColleagues` alongside `knownContacts` and `loadedMessages`:
    - Validate each colleague through `isEligibleColleague(...)` so filtering rules stay unified.
    - Prefer richer display name via `preferRicherName(...)`.
    - Take `max` interaction count across `profileColleagues`, `knownContacts`, and `loadedMessages` so full-mailbox historical counts are accurately represented without double-counting.
  - Because `SenderDossierPopover` already passes `profile` directly into `SenderRelationshipEngine.analyze(...)`, the UI automatically displays full-mailbox historical colleagues with zero view regressions.

## Constraints & Guardrails
- `#![forbid(unsafe_code)]` in Rust; zero third-party Swift dependencies.
- Keep all modified production files ≤ 800 lines and test files ≤ 1,000 lines.
- No new RPC method or breaking wire format changes; `SenderProfile.colleagues` is additive with `#[serde(default)]` / `decodeIfPresent ?? []`.

## Verification Plan
- `cargo test -p plume-store sender_profile && cargo check -p plume-core -p plume-protocol -p plume-daemon`
- `swift test --package-path apple --disable-xctest --filter SenderRelationshipTests`
- `bash scripts/check-file-lines.sh`
