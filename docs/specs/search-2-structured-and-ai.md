# Search 2.0 (Structured Search Operators + AI Natural-Language Search + Editable Filter Chips)

## Problem Statement

Plume Mail's current search bar executes a single raw FTS5 trigram or `LIKE` text match over subject, sender, snippet, and body. Users cannot combine structured filters such as sender, recipient, attachment presence, read/starred state, triage category, date range, or account—nor can they type natural-language queries like `"上周 GitHub 发来的带附件未读邮件"` and see transparent, editable filter pills controlling what is matched.

## Solution

Upgrade Plume Mail's search experience to **Search 2.0** with a deterministic local query engine, optional transparent AI natural-language parsing, and native macOS editable filter chips:

1. **Deterministic Structured Query Parser & Local SQLite/FTS5 Execution (`plume-core`, `plume-store`)**: Parse structured operators (`from:`, `to:`, `has:attachment`, `is:unread`, `is:read`, `is:starred`, `category:primary|promotions|newsletters`, `after:YYYY-MM-DD`, `before:YYYY-MM-DD`, `account:<id|name|email>`) alongside quoted phrases and free-text terms. Execute pure structured queries directly against indexed SQLite columns and combine multi-term free text with FTS5 trigram (`>= 3` chars) plus `LIKE` fallback (`1–2` chars).
2. **Transparent AI Natural-Language Query Parsing (`plume-ai`, `plume-protocol`, `plume-daemon`)**: Expose `ai.parse_search`, which converts a Chinese or English natural-language search sentence into a validated `StructuredSearchQuery`, canonical operator string, and short human-readable explanation—never opaque black-box message IDs. Include a deterministic bilingual `--demo` fallback so offline preview and UI verification work without API keys.
3. **macOS Search Bar Upgrade with Editable Filter Chips (`PlumeModels`, `PlumeClient`, `PlumeApp`)**: Parse the live search query into interactive filter chips rendered below the search bar (click a chip to edit its value in a compact popover, click `×` to remove), add quick-filter insertion controls, add a one-click AI parse sparkle button with dismissible explanation pill, and maintain strict EN/ZH localization parity.

## User Stories

1. As a daily email user, I want to combine operators like `from:github has:attachment is:unread` in the search bar, so that I can narrow hundreds of messages down to exact matches instantaneously offline.
2. As a user searching for multi-word subjects or exact phrases, I want quoted phrases like `"SQLite WAL"` and multi-word text queries to work alongside structured operators without syntax errors.
3. As a user with short 1–2 character CJK or acronym queries (e.g. `发票` or `AI`), I want short free-text terms combined with structured filters like `from:stripe` to still return accurate matches despite FTS5 trigram's 3-character minimum.
4. As a user managing multiple accounts, I want to filter search results by `account:"Personal Gmail"` or `account:demo-gmail`, so that I can isolate work vs personal matches even from Unified Inbox.
5. As a user searching by timeframe, I want to use `after:YYYY-MM-DD` and `before:YYYY-MM-DD` (inclusive calendar dates in UTC) to find receipts or threads from a specific week or month.
6. As a user who prefers typing naturally, I want to type `"上周 GitHub 发来的带附件未读邮件"` and click the AI parse button to translate my sentence into transparent, editable filter chips (`from:github`, `has:attachment`, `is:unread`, `after:YYYY-MM-DD`) with a brief explanation.
7. As a user reviewing parsed or manually typed filter chips, I want to click any chip to edit its value (for example switching `category:promotions` to `category:primary` or adjusting a date) or click `×` to remove just that filter while keeping the rest of my search intact.
8. As a user who does not remember search syntax, I want quick-filter options (`Has Attachment`, `Starred`, `Primary`, `Last 7 Days`, `From…`) available right from the search header so I can build structured queries with one click.
9. As a user without an AI provider configured, I want all structured operators, FTS5/LIKE search, quick filters, and editable chips to work 100% locally with zero degradation, while clicking AI parse shows clear actionable guidance.
10. As a user typing a literal URL or colon-containing subject (e.g. `Re: invoice` or `https://example.com`), I want unrecognized `key:value` tokens to be treated safely as plain search text rather than dropped or rejected.

## Implementation Decisions

- **Pure Structured Query Model & Parser (`plume-core::search`)**:
  - `StructuredSearchQuery`:
    - `from: Vec<String>`
    - `to: Vec<String>`
    - `has_attachment: Option<bool>`
    - `is_read: Option<bool>`
    - `is_starred: Option<bool>`
    - `category: Option<MailCategory>`
    - `after_date: Option<String>` (canonical `YYYY-MM-DD`) and derived `after_ts: Option<i64>` (start of UTC day `00:00:00`)
    - `before_date: Option<String>` (canonical `YYYY-MM-DD`) and derived `before_ts: Option<i64>` (end of UTC day `23:59:59`)
    - `account: Option<String>`
    - `text_terms: Vec<String>`
  - Tokenizer handles double-quoted phrases (`"exact phrase"`) and quoted operator values (`from:"Cloud Weekly"`, `account:"Personal Gmail"`). Operator keys are case-insensitive (`from`, `to`, `has`, `is`, `category`, `after`, `before`, `account`).
  - Operator value normalization:
    - `has:attachment` / `has:attachments` / `has:file` → `has_attachment = Some(true)`
    - `is:unread` → `is_read = Some(false)`; `is:read` → `is_read = Some(true)`; `is:starred` → `is_starred = Some(true)`
    - `category:` parses `primary`, `promotions`, `newsletters` via `MailCategory::parse_loose` (plus localized aliases like `主要`, `推广`, `订阅`).
    - `after:` / `before:` validate real calendar dates (`YYYY-MM-DD` or `YYYY/MM/DD`, leap-year accurate via civil-date math with zero external date-crate overhead). Invalid date tokens fall back to `text_terms` rather than failing or silently dropping.
    - Unrecognized `key:value` tokens (including `http://...`, `Re:...`) are preserved as plain `text_terms`.
  - Canonical serializer `StructuredSearchQuery::to_query_string()` emits deterministic operator tokens followed by free-text terms (quoting any value containing whitespace).
  - Pure `AiParseSearchResult { structured_query: String, parsed: StructuredSearchQuery, explanation: String }`.
- **SQLite & FTS5 Execution (`plume-store`)**:
  - Upgrade `search_messages` to parse the query string with `plume_core::parse_search_query`.
  - Resolve `account:` against the `accounts` table by exact `id`, case-insensitive email, or case-insensitive display name (from `config_json`). If an `account:` filter matches zero configured accounts, return an empty result list rather than leaking other accounts' messages. When an explicit `account_id` RPC argument is also supplied, intersect both constraints.
  - Build parameterized SQL dynamically (`params_from_iter`):
    - Escape LIKE wildcards (`%`, `_`, `\`) with `ESCAPE '\'` for `from:`, `to:`, and 1–2 char free-text filters.
    - Join `messages_fts` only when at least one free-text term has `>= 3` characters, combining multiple `>= 3`-char terms via FTS5 `AND` of double-quoted escaped phrases.
    - Pure structured queries (no free-text terms) run directly against `messages` without `messages_fts`, ordered by `date_ts DESC LIMIT ?`.
- **Daemon RPC & AI Parsing (`plume-ai`, `plume-protocol`, `plume-daemon`)**:
  - Keep `messages.search` backward-compatible; when `remote: true` and structured operators are present, send only free-text terms (when non-empty) to remote search and apply local structured filtering / fallback so structured constraints are always respected.
  - Add `ai.parse_search` RPC (`AiParseSearchParams { query: String, locale?: Option<String>, today_date?: Option<String> }` → `AiParseSearchResult`).
  - `plume-ai::AiClient::parse_search_query`: sends system + user prompt with `today_date` and lightweight account labels `(id, name, email)` (never credentials), expects strict JSON matching `StructuredSearchQuery` fields + `explanation`, strips markdown fences, validates/normalizes via `plume-core`, and constructs the canonical `structured_query`.
  - `--demo` mode provides a deterministic bilingual (ZH + EN) natural-language parser handling unread/read, starred, attachments, categories, relative timeframes (`today`/`今天`, `yesterday`/`昨天`, `last week`/`上周`/`近7天`, `this month`/`本月`), sender hints, and account hints.
- **macOS Swift Models, Client & UI (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - `SearchQueryModels.swift`: Swift `StructuredSearchQuery`, `SearchFilterChip` (typed enum/struct for `from`, `to`, `hasAttachment`, `readState`, `starred`, `category`, `after`, `before`, `account`), `SearchQueryParser` (parity tokenizer + serializer + chip mutation helpers), and `AiParseSearchResult`.
  - Add `--search <query>` (`PLUME_SEARCH`) to `PlumeLaunchOptions` so Zero-Hijack UI verification can boot directly into an active structured search state without stealing focus.
  - `PlumeClient.aiParseSearch(query:locale:todayDate:)` calling `ai.parse_search`.
  - `MessageListView` search header:
    - Inline AI parse button (`sparkles` SF Symbol) inside the search capsule when `searchText` is non-empty, disabled with small spinner while parsing, `.focusEffectDisabled()`.
    - Horizontal editable filter chip bar shown whenever active structured chips exist: each chip displays a crisp SF Symbol + label, opens a lightweight edit popover on click, and removes cleanly via `×`.
    - Compact `+ 筛选 / Filter` popover menu button in the filter row (keeps resting header clean while providing 1-click insertion of `has:attachment`, `is:starred`, `category:primary|promotions|newsletters`, `after:<7d>`, `from:`, `account:`).
    - Dismissible AI explanation line right beneath chips when populated by `ai.parse_search`.
    - Full EN/ZH localization parity with zero orphaned keys.

## Testing Decisions

- **Public seams tested (strict TDD, Red→Green)**:
  1. **Rust `plume-core::search` seam**: Tokenizer & parser tests for all operators, quoted values with spaces, multi-term text + quoted phrases, invalid dates falling back to text, URLs/colons preserved as text, Chinese/English category aliases, leap-year UTC boundary timestamps, and `parse -> to_query_string -> parse` round-trip idempotence.
  2. **Rust `plume-store` seam**: SQLite search tests covering pure structured filters (`has:attachment`, `is:unread`, `is:starred`, `category:`, `after:`, `before:`, `from:`, `to:`, `account:` by id/name/email), combined structured + FTS5 (`>=3` char) + short (`1–2` char LIKE) queries, LIKE wildcard escaping (`%`, `_`), and unknown `account:` returning empty results.
  3. **Rust `plume-ai` & `plume-daemon` seam**: Mock-server tests for `AiClient::parse_search_query` (strict JSON, fenced JSON, invalid date/category sanitization, empty query rejection); daemon RPC round-trips for `messages.search` with structured queries and `ai.parse_search` in `--demo` mode (both ZH and EN natural-language queries).
  4. **Swift `PlumeModels` & `PlumeClient` seam**: `SearchQueryParser` parity tests (parse, chip add/update/remove, round-trip formatting, quoted values), `AiParseSearchResult` Codable decoding, `--search` launch option parsing, real `AF_UNIX` socket test for `ai.parse_search`, and EN/ZH localization parity + zero orphaned keys.
  5. **Visual QA seam**: Zero-Hijack `peekaboo` capture + `decision-gate` (`ui-qa`) scoring on `--demo --lang zh-Hans --search "from:github has:attachment is:unread"` (dark & light) plus active filter-chip interaction.

## Out of Scope

- Saved search folders / pinned smart searches persisted in SQLite (can be layered later on top of `StructuredSearchQuery`).
- Boolean `OR` / parenthesized nested query ASTs or regex operators in v1 (conjunctive `AND` operators + quoted phrases cover everyday mail search cleanly and predictably).
- Server-side provider query syntax translation (e.g. Gmail `q=` or IMAP `SEARCH` translation for every operator) beyond passing free-text terms to remote search and enforcing local structured filtering.
