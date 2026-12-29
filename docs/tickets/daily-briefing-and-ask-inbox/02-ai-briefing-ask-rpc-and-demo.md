# 02: AI Briefing/Ask Client, Daemon RPCs, Caching & Grounded Demo Synthesis

**What to build:** Clients can call `ai.daily_briefing` and `ai.ask_inbox` over JSON-RPC to obtain structured daily inbox briefings and Q&A answers backed by verified clickable local citations—using the configured AI provider with strict JSON/citation validation and caching in real mode, clear `AI_NOT_CONFIGURED` guidance when unconfigured, and deterministic bilingual synthesis over real SQLite candidates in `--demo` mode.

**Blocked by:** 01 (Core Briefing/Citation Grounding & Local SQLite FTS5 RAG Retrieval)

**Status:** done

- [x] `plume-protocol` defines `AiDailyBriefingParams` and `AiAskInboxParams` and re-exports `AiDailyBriefingResult`, `AiAskInboxResult`, `BriefingSection`, `BriefingItem`, `BriefingSectionKind`, `BriefingUrgency`, and `InboxCitation` with JSON contract tests.
- [x] `plume-ai` implements `AiClient::generate_daily_briefing` and `AiClient::ask_inbox` with resilient JSON parsing (fence/prose/null tolerance) and strict `plume-core` citation grounding, verified with mock HTTP server TDD tests.
- [x] `plume-daemon` wires `"ai.daily_briefing"` (with `ai_cache` + `force_refresh`) and `"ai.ask_inbox"`, returning grounded bilingual `--demo` results over real SQLite candidates and clear `"AI_NOT_CONFIGURED: ..."` `ERR_INVALID_PARAMS` in unconfigured real mode.
- [x] Full Rust workspace tests and clippy pass (`cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`).
