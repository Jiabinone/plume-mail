# Scoped Local FTS5 RAG Ask-Inbox, Session History & Interactive Citation Grounding

## Problem Statement

Plume Mail's **Ask Inbox** tab inside `InboxBriefingSheet` currently operates as a stateless, unscoped single-shot query box:

1. **No Scope Controls**: Users cannot narrow their question to a specific time window (`7d` / `30d` / `90d` / `All`), account, VIP senders, or messages with attachments — causing noisy recall across thousands of older emails.
2. **No Session History or Follow-Ups**: Submitting a new question immediately erases the previous answer and citations, making iterative investigation across a thread or topic frustrating.
3. **Weak Evidence Grounding**: Citations render only a raw text snippet with an "Open" button. Users cannot see *why* a citation matched (no matched-term highlighting), cannot see how many scoped emails were scanned vs cited (no grounding confidence indicator), cannot copy an answer with formatted Markdown citations, and hit a dead end when an external AI backend is not configured.

## Solution

Upgrade **Ask Inbox** into a scoped, multi-turn, citation-grounded Local FTS5 RAG assistant with zero third-party dependencies:

1. **Interactive RAG Scope Bar**: Compact Plume Atelier scope chips in Ask Inbox for Time Window (`7d`, `30d`, `90d`, `All`), Account filter, `VIP Only`, `Has Attachment`, and `Unread Only`.
2. **Client-Side Hybrid Evidence Recall & Grounding**: Combines the daemon's FTS5 `search.query` recall (scoped by active chips) with `ai.ask_inbox` synthesis via a dedicated `PlumeClient+RagAssistant.swift` coordinator. Computes deterministic lexical + recency + VIP + attachment reranking, extracts exact Unicode/CJK-safe matched-term highlight ranges, and provides a deterministic **Local Evidence Synthesis** fallback when no cloud AI key is configured (and in `--demo` mode) so Ask Inbox is always genuinely useful offline.
3. **Multi-Turn Session History & Exportable Citations**: Persists a bounded session Q&A history (isolated under `PLUME_HOME`), renders each turn with an **Evidence Grounding Badge** (`Verified · N citations from M scanned`), inline highlighted citation cards (`InboxRagCitationCardView`), one-click **Copy with Citations (Markdown)**, and contextual follow-up prompt chips.

## User Stories

1. As a heavy email user investigating a recent invoice or project thread, I want to scope Ask Inbox by time range (`7d`, `30d`, `90d`, `All`), account, `VIP`, `Has Attachment`, or `Unread` so that recall stays laser-focused on relevant emails.
2. As a user asking multiple related questions, I want my recent Q&A turns to remain visible in a scrollable session history (with a one-click Clear History action) so that I can compare answers and revisit earlier citations without re-running queries.
3. As a user verifying an AI answer, I want each citation card to highlight the exact matched query terms (supporting both English words and CJK phrases) and show a relevance indicator so that I can confirm the evidence at a glance.
4. As a user who wants to trust the answer's completeness, I want a grounding badge showing how many scoped messages were scanned and how many verified citations support the answer.
5. As a user sharing findings in Slack, Linear, or a document, I want a one-click "Copy Answer with Citations" button that copies clean Markdown with numbered `[1]` references (sender, subject, date, snippet).
6. As a privacy-first user who has not configured a remote LLM API key, I want Ask Inbox to still perform local FTS5 scoped recall and present a structured, grounded Local Evidence Summary with highlighted citations instead of an error dead-end.
7. As a user clicking any citation card's "Open Message" button, I want Plume Mail to jump straight to that exact message in the main window and close or step aside cleanly.
8. As a bilingual user (EN / ZH-Hans), I want all scope chips, grounding badges, local synthesis headings, empty states, and copy confirmations to have 100% EN/ZH localization parity.

## Implementation Decisions

- **Pure-Swift RAG Scoper, Reranker, Highlighter & History Store (`InboxRagAssistantModels.swift`)**:
  - `RagSearchScope`: value type encoding `timeWindow` (`days7`, `days30`, `days90`, `all`), `accountId` (optional), `vipOnly`, `hasAttachment`, and `unreadOnly`. Deterministically compiles into an FTS5 structured search query string (using `after:YYYY-MM-DD`, `account:`, `is:vip`, `has:attachment`, `is:unread` + sanitized keywords).
  - `RagTermExtractor` & `RagHighlightRange`: Unicode/CJK-safe tokenizer (strips punctuation, deduplicates stop words, supports Chinese/Japanese/Korean substrings and case/diacritic-folded Latin terms) that computes non-overlapping match ranges within snippets and subjects.
  - `RagEvidenceReranker`: deterministic hybrid scorer combining lexical term coverage, subject boost, recency decay, VIP boost, and attachment boost to rank local FTS5 recall candidates and compute a `RagGroundingLevel` (`high`, `medium`, `localOnly`, `none`).
  - `RagLocalEvidenceSynthesizer`: builds a clean, grounded local summary (EN & ZH) directly from top-ranked FTS5 evidence when no remote AI backend is configured or when AI fails transiently, never hallucinating facts outside the retrieved snippets.
  - `RagMarkdownExporter`: formats any Q&A turn into clean Markdown with numbered `[1]` citation footnotes.
  - `RagSessionHistoryStore`: bounded ring buffer (max 20 turns) persisted as JSON inside `PLUME_HOME`-isolated storage (skipped/in-memory in `--demo` mode to leave user data clean).
- **Self-Contained Localization (`InboxRagAssistantL10n.swift`)**:
  - Dedicated EN/ZH localization table with 100% key and format-placeholder parity verified by unit tests.
- **Client Coordinator (`PlumeClient+RagAssistant.swift`)**:
  - Uses existing daemon RPCs (`search.query` for scoped FTS5 recall + `ai.ask_inbox` for AI synthesis when available) without requiring any backend schema or RPC breaking changes.
  - Merges AI-returned citations with locally recalled scoped evidence, deduplicating by `messageId` and attaching computed highlight spans and grounding telemetry (`scannedCount`, `citedCount`, `groundingLevel`).
- **SwiftUI Views (`InboxBriefingSheet.swift`, `InboxRagCitationCardView.swift`)**:
  - Upgrade `askInboxTabContent` inside `InboxBriefingSheet` with a compact horizontal scope chip bar, scrollable multi-turn conversation feed, grounding badge, Copy Markdown button with transient copied feedback, Clear History button, and contextual follow-up chips.
  - Extract `InboxRagCitationCardView` rendering sender, subject, relative date, relevance pill, highlighted `AttributedString` snippet, and one-click Open Message action, honoring Light/Dark palettes and `accessibilityReduceMotion`.

## Testing Decisions

- Unit test all pure domain seams in `apple/Tests/PlumeModelsTests/InboxRagAssistantTests.swift`:
  - `RagSearchScope` structured query compilation across all combinations of time windows, account, VIP, attachment, unread, and CJK/Latin queries.
  - `RagTermExtractor` & highlight span calculation (English case folding, CJK phrases, overlapping/adjacent hits, empty/punctuation-only input).
  - `RagEvidenceReranker` deterministic ordering (subject match + recency + VIP outranking stale weak matches) and `RagGroundingLevel` classification.
  - `RagLocalEvidenceSynthesizer` EN/ZH deterministic output and zero-match empty state.
  - `RagMarkdownExporter` formatting with numbered citations.
  - `RagSessionHistoryStore` persistence, bounded capacity eviction (20 turns), and clear behavior using an isolated temporary directory.
  - `InboxRagAssistantL10n` 100% EN/ZH key & placeholder parity.

## Out of Scope

- External vector databases or embedding model downloads (Plume Mail remains zero-external-dependency and FTS5-first).
- Modifying the Daily Briefing tab's backend prompt or daemon RPC schema.

## Further Notes

- Zero third-party Swift dependencies.
- All async Ask tasks must cancel cleanly when the sheet dismisses or a new query supersedes an in-flight request.
- Visual QA must verify the Ask Inbox view in Light & Dark modes across EN & ZH-Hans in `--demo` mode.
