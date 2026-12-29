# 01: Core Briefing/Citation Grounding & Local SQLite FTS5 RAG Retrieval

**What to build:** Plume Mail defines typed Daily Briefing and Ask Inbox citation models, extracts bilingual search keywords for local retrieval, strips any hallucinated message IDs deterministically, and retrieves grounded, deduplicated, Trash/Draft-free email candidates from SQLite FTS5 + attachments + metadata.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] `plume-core::briefing` exports documented `BriefingSectionKind`, `BriefingUrgency`, `BriefingItem`, `BriefingSection`, `AiDailyBriefingResult`, `InboxCitation`, `AiAskInboxResult`, `RagEmailCandidate`, `extract_rag_keywords`, `sanitize_briefing_result`, and `sanitize_ask_citations`.
- [x] `plume-store` implements `collect_briefing_candidates(window_hours, now_ts, limit)` and `retrieve_inbox_rag_context(question, account_id, limit)` combining FTS5 trigram, escaped short-term `LIKE`, attachment filename matching, intent boosts, Trash/Draft/Junk exclusion (including localized folders and trashed siblings), and multi-folder deduplication.
- [x] Strict TDD unit and SQLite integration tests verify bilingual keyword extraction, hallucinated citation rejection, candidate ranking, attachment-aware RAG retrieval, and Trash/Draft/duplicate exclusion (`cargo test -p plume-core -p plume-store && cargo clippy -p plume-core -p plume-store --all-targets -- -D warnings`).
