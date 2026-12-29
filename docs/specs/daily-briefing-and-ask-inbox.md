# Daily Inbox Briefing & Ask My Inbox (Local FTS5 RAG + Grounded Clickable Citations)

## Problem Statement

When starting the workday or catching up across multiple accounts, users have to manually scan dozens of messages across Unified Inbox, Needs Reply, Follow-Up, and Snoozed to figure out what requires immediate action, which bills/receipts arrived, and what commitments are due. Similarly, answering cross-email questions like `"林知遥发了什么附件？"` or `"What bills are due this week?"` requires piecing together multiple search results manually.

## Solution

Build a local-first **Daily Inbox Briefing & Ask My Inbox** assistant powered by SQLite FTS5 retrieval and strict grounded-citation verification:

1. **Pure Grounded Citation Models, Keyword Extraction & Local SQLite FTS5 RAG (`plume-core`, `plume-store`)**: Define typed briefing sections (`urgent_replies`, `bills_and_deliveries`, `follow_ups`, `highlights`), verified `InboxCitation`s, bilingual keyword extraction (`extract_rag_keywords`), and deterministic citation sanitization that strips any hallucinated `message_id` not present in the local candidate set. Add SQLite retrieval queries (`collect_briefing_candidates` and `retrieve_inbox_rag_context`) combining FTS5 trigram, short-term escaped `LIKE`, attachment filename matching, intent boosts, multi-folder deduplication, and Trash/Drafts exclusion.
2. **AI Client & Daemon RPC (`plume-protocol`, `plume-ai`, `plume-daemon`)**: Expose `ai.daily_briefing` (with `ai_cache` support + `force_refresh`) and `ai.ask_inbox`. Support real configured AI providers with strict JSON parsing and verified citation filtering, provide realistic grounded bilingual `--demo` synthesis backed by actual SQLite candidates, and return an explicit actionable `AI_NOT_CONFIGURED` error when AI is unconfigured in real mode.
3. **Calm Plume Atelier Briefing & Q&A Sheet (`PlumeModels`, `PlumeClient`, `PlumeApp`)**: Provide clean entry points from the main toolbar (`sparkles.rectangle.stack`) and Command Palette (`⌘K`) without cluttering the 3-pane workspace. Present a spacious sheet with segmented **Daily Briefing** and **Ask My Inbox** tabs, clickable verified citations jumping straight to the source email, starter question chips, and a 1-click **Open AI Settings** setup state when AI is unconfigured.

## User Stories

1. As a busy email user starting my morning, I want a one-click **Daily Inbox Briefing** summarizing urgent replies, bills/deliveries, due follow-ups/snoozes, and key highlights from the last 24–72 hours, so that I get situational awareness in seconds.
2. As a user reviewing a briefing item, I want every item to include a verified clickable **View Email** button that jumps straight to the originating message (including snoozed, sent follow-up, or custom-folder messages) with zero hallucinated links.
3. As a user trying to recall a detail across accounts, I want to ask a question in Chinese or English (e.g. `"林知遥发了什么附件？"` or `"Which bills or invoices arrived recently?"`) in **Ask My Inbox** and receive a grounded answer backed by local FTS5 retrieval plus clickable source email citations.
4. As a privacy-focused user, I want retrieval to happen 100% locally in SQLite FTS5—sending only the top relevant bounded excerpts (never credentials or full mailbox dumps) to my configured AI endpoint.
5. As a user who has not yet configured an AI provider, I want a clear, polite setup card explaining how to enable AI with a one-click button straight to **Settings → AI**, rather than a cryptic raw error.
6. As a user testing or previewing Plume Mail in `--demo` mode offline, I want both **Daily Briefing** and **Ask My Inbox** to work deterministically over the real demo SQLite inbox with genuine clickable citations.

## Implementation Decisions

- **Pure Briefing Models, Keyword Extraction & Grounding (`plume-core::briefing`)**:
  - `BriefingSectionKind`: `urgent_replies`, `bills_and_deliveries`, `follow_ups`, `highlights`.
  - `BriefingUrgency`: `high`, `normal`, `low` (default `normal`).
  - `BriefingItem { message_id, sender_name, subject, summary, urgency, date_ts }`.
  - `BriefingSection { kind, title, items }`.
  - `AiDailyBriefingResult { headline, generated_at_ts, window_hours, analyzed_count, sections }`.
  - `InboxCitation { message_id, sender_name, subject, snippet, date_ts }`.
  - `AiAskInboxResult { answer, citations, retrieved_count }`.
  - `RagEmailCandidate` carries bounded plain-text `excerpt` (`<= 500` chars), metadata flags (`needs_reply`, `snooze_until_ts`, `follow_up_at_ts`, `has_attachments`, `category`), and indexed `attachment_names`.
  - `extract_rag_keywords(question: &str) -> Vec<String>` extracts meaningful English words (stopword-filtered, `>= 2` chars) and CJK tokens/phrases (stripping common Chinese question/filler particles) for FTS5 + short-term `LIKE` retrieval.
  - `sanitize_briefing_result` and `sanitize_ask_citations` enforce strict grounding: every `message_id` MUST belong to the retrieved local candidate map, canonicalizing `sender_name`/`subject`/`date_ts`/`snippet` from SQLite and discarding any hallucinated IDs.
- **Local SQLite FTS5 RAG Retrieval (`plume-store`)**:
  - `collect_briefing_candidates(window_hours, now_ts, limit)`: excludes Trash/Drafts/Junk (including localized folder names and trashed siblings), deduplicates multi-folder copies by `(account_id, message_id_header)`, prioritizes `needs_reply`, upcoming/due `follow_up` & `snooze`, and recent non-promotional Inbox emails within `window_hours` (plus bills/receipts regardless of category), capped cleanly (default 24).
  - `retrieve_inbox_rag_context(question, account_id, limit)`: combines `messages_fts` (`>= 3`-char keywords), escaped ASCII-lowercased `LIKE` across subject/sender/snippet/body/attachment filenames, and deterministic intent boosts (`needs_reply`, `has_attachments`, `follow_up`, `snooze`, billing keywords), deduplicates multi-folder copies, excludes Trash/Drafts/Junk, ranks by match score + recency, and falls back to top recent Inbox emails when a broad summary question has no narrow keyword hits.
- **Protocol, AI Client & Daemon RPC (`plume-protocol`, `plume-ai`, `plume-daemon`)**:
  - `AiDailyBriefingParams { locale?: String, window_hours?: u32, force_refresh: bool }` → `"ai.daily_briefing"` → `AiDailyBriefingResult`.
  - `AiAskInboxParams { question: String, account_id?: AccountId, locale?: String }` → `"ai.ask_inbox"` → `AiAskInboxResult`.
  - `plume-ai`: `AiClient::generate_daily_briefing` and `AiClient::ask_inbox` parse resilient JSON (stripping fences/surrounding prose, tolerating explicit `null`s), then pass through `plume-core` citation sanitization so hallucinated IDs are impossible.
  - `plume-daemon`:
    - Uses `ai_cache` for configured-AI `ai.daily_briefing` keyed by `(locale, window_hours, candidate_fingerprint)` unless `force_refresh` is true.
    - Returns `ERR_INVALID_PARAMS` prefixed with `"AI_NOT_CONFIGURED: "` when AI is unconfigured in real mode.
    - Provides deterministic grounded bilingual synthesis in `--demo` mode directly over the SQLite-retrieved `RagEmailCandidate`s.
- **macOS Atelier Briefing & Ask Inbox UI (`PlumeModels`, `PlumeClient`, `PlumeApp`)**:
  - `BriefingModels.swift` mirroring all Rust types + `AiBriefingHelper.isNotConfiguredError(_:)` + `BriefingDrawerMode` (`briefing` | `ask`).
  - `PlumeLaunchOptions`: add `--open-briefing`, `--briefing-tab briefing|ask`, and `--demo-ask <question>` for Zero-Hijack visual QA.
  - `PlumeClient`: add `aiDailyBriefing(...)` and `aiAskInbox(...)` covered by non-starving `AF_UNIX` socket contract tests.
  - `InboxBriefingSheet.swift`: clean Atelier modal sheet (`720 × 580`) launched from a subtle `sparkles.rectangle.stack` toolbar icon in `MainSplitView` and Command Palette (`⌘K`) entries, with `.focusEffectDisabled()`, `reduceMotion` compliance, generation guards against async races, clickable citations routing via `store.openMessageById`, and guided Settings → AI setup state.

## Testing Decisions

- **Public seams tested (strict TDD, Red→Green)**:
  1. **Rust `plume-core::briefing` & `plume-store` seam**: Unit tests for bilingual keyword extraction, hallucinated `message_id` filtering, empty-section pruning; SQLite integration tests for `collect_briefing_candidates` (windowing, Trash/Draft exclusion, multi-folder dedup, priority ordering) and `retrieve_inbox_rag_context` (FTS5 + 2-char CJK + attachment filename + intent boosts + fallback).
  2. **Rust `plume-protocol`, `plume-ai` & `plume-daemon` seam**: JSON contract tests; mock HTTP server tests for `AiClient::generate_daily_briefing` and `AiClient::ask_inbox` (fenced JSON, surrounding prose, hallucinated ID stripping, empty question rejection); daemon RPC round-trips for `ai.daily_briefing` and `ai.ask_inbox` in `--demo` mode (both ZH and EN) and `AI_NOT_CONFIGURED` error in unconfigured real mode.
  3. **Swift `PlumeModels` & `PlumeClient` seam**: Codable round-trips for `AiDailyBriefingResult`, `AiAskInboxResult`, `BriefingSection`, `InboxCitation`, `--open-briefing`/`--briefing-tab`/`--demo-ask` launch options, real non-starving `AF_UNIX` socket tests for both RPCs, and EN/ZH localization parity + zero orphaned keys.
  4. **Visual QA seam**: Zero-Hijack `--snapshot-out` + `decision-gate` (`ui-qa`) scoring on `--demo --lang zh-Hans --open-briefing` (dark & light) AND `--open-briefing --briefing-tab ask --demo-ask "林知遥发了什么附件？"` (dark).

## Out of Scope

- Multi-turn conversational memory persisted across app restarts (v1 Ask My Inbox answers each question cleanly against fresh local FTS5 context with verifiable citations).
- Embedding vector database / external vector APIs (local SQLite FTS5 trigram + keyword/metadata ranking keeps zero external dependencies and <10MB memory footprint).
