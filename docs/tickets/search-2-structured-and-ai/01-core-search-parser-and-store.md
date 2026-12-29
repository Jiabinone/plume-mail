# 01: Core Structured Search Parser & SQLite/FTS5 Execution

**What to build:** Users can execute structured search queries combining `from:`, `to:`, `has:attachment`, `is:unread`/`is:read`, `is:starred`, `category:`, `after:YYYY-MM-DD`, `before:YYYY-MM-DD`, `account:<id|name|email>`, quoted phrases, and short/long free-text terms directly against the local SQLite & FTS5 store, with deterministic serialization back to canonical query syntax.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core` provides a pure `StructuredSearchQuery` type, `parse_search_query(&str)`, UTC civil-date range conversion (`after_ts`, `before_ts`), and `to_query_string()` canonical round-trip serializer, preserving unrecognized `key:value` tokens and invalid dates as plain text terms.
- [x] `plume-store::search_messages` executes pure structured queries (no free text), FTS5 trigram multi-term queries (`>= 3` chars), short `1–2` char LIKE queries (with `%`/`_`/`\` escaping), and combined structured + text queries accurately.
- [x] `account:` operator resolves by account ID, display name, or email address (case-insensitive) and returns an empty list when no account matches, while intersecting cleanly with any explicit `account_id` scope.
- [x] Strict TDD unit and SQLite integration tests cover all operators, edge cases, date boundaries, LIKE escaping, and round-trip idempotence (`cargo test -p plume-core -p plume-store`).
