# 02: AI Natural-Language Search RPC & Demo Fallback

**What to build:** Users can submit a natural-language search sentence in Chinese or English via `ai.parse_search` and receive a validated, canonical structured query string, parsed structured filter object, and human-readable explanation—backed by the configured AI provider in real mode and a deterministic bilingual parser in `--demo` mode—while `messages.search` enforces structured operators consistently in both local and remote modes.

**Blocked by:** 01 (Core Structured Search Parser & SQLite/FTS5 Execution)

**Status:** done

- [x] `plume-protocol` defines `AiParseSearchParams` and `AiParseSearchResult` (reusing `StructuredSearchQuery`) with JSON contract tests.
- [x] `plume-ai` implements `AiClient::parse_search_query` with strict JSON parsing, markdown-fence stripping, validation/normalization via `plume-core`, and mock-server TDD tests covering valid JSON, fenced JSON, invalid field sanitization, and empty input rejection.
- [x] `plume-daemon` exposes `ai.parse_search` RPC with deterministic bilingual `--demo` fallback (handling unread/read, starred, attachments, categories, relative dates, sender hints, and account hints) and clear actionable error when AI is unconfigured in real mode.
- [x] `messages.search` respects structured operators cleanly even when `remote: true` (forwarding free-text terms and applying local structured filters/fallback).
- [x] Full Rust tests for `plume-protocol`, `plume-ai`, and `plume-daemon` pass (`cargo test -p plume-protocol -p plume-ai -p plume-daemon`).
