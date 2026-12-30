# 01: Scoped Local FTS5 RAG Ask-Inbox, Session History & Interactive Citation Grounding

**What to build:** Upgrade Plume Mail's Ask Inbox experience (`InboxBriefingSheet`) into a scoped, multi-turn, citation-grounded Local FTS5 RAG assistant with time/account/VIP/attachment/unread scope chips, client-side hybrid evidence reranking & CJK/Latin matched-term highlighting, offline Local Evidence Synthesis fallback, bounded session Q&A history, and one-click Markdown citation export — with zero third-party dependencies and 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths (Strict Boundary)
Only create or modify files within these paths:
- `apple/Sources/PlumeModels/InboxRagAssistantModels.swift`
- `apple/Sources/PlumeModels/InboxRagAssistantL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+RagAssistant.swift`
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet.swift`
- `apple/Sources/PlumeApp/Views/InboxRagCitationCardView.swift`
- `apple/Tests/PlumeModelsTests/InboxRagAssistantTests.swift`

## Acceptance Criteria

- [ ] **Pure-Swift Scope Compiler, Reranker & Highlighter (`InboxRagAssistantModels.swift`)**: `RagSearchScope` compiles time window (`7d`/`30d`/`90d`/`All`), account, VIP, attachment, and unread filters into valid FTS5 structured queries; `RagTermExtractor` computes non-overlapping CJK & Latin highlight spans; `RagEvidenceReranker` scores and orders local candidates deterministically and classifies `RagGroundingLevel`; `RagLocalEvidenceSynthesizer` generates grounded EN/ZH local summaries when AI is unconfigured; `RagMarkdownExporter` formats answers with numbered `[1]` citations; `RagSessionHistoryStore` persists up to 20 turns cleanly.
- [ ] **Hybrid Recall & Synthesis Coordinator (`PlumeClient+RagAssistant.swift`)**: Executes scoped FTS5 recall via `search.query` alongside `ai.ask_inbox` (when available), deduplicates and merges citations by `messageId`, attaches highlight spans and grounding telemetry (`scannedCount`, `citedCount`, `groundingLevel`), and degrades gracefully to Local Evidence Synthesis without dead-end errors.
- [ ] **Scoped Multi-Turn Ask Inbox UI (`InboxBriefingSheet.swift`, `InboxRagCitationCardView.swift`)**: Compact scope chip bar fits cleanly within the 720×580 sheet without wrapping overflow; displays scrollable multi-turn Q&A history with grounding badge, highlighted citation cards (`AttributedString`), one-click Open Message jump, Copy Markdown with Citations button + feedback, Clear History action, and contextual follow-up chips; cancels in-flight async tasks cleanly on dismiss/supersede and honors `accessibilityReduceMotion`.
- [ ] **Demo Mode & Offline Usability**: Works smoothly in `--demo` mode and without an external LLM API key, rendering rich highlighted citations and clickable jumps to demo emails.
- [ ] **EN/ZH Parity & Quality Gates**: `InboxRagAssistantL10n` has 100% EN/ZH key & placeholder parity tested in `InboxRagAssistantTests.swift`; `swift test --package-path apple`, `bash scripts/build-macos-app.sh --fast --install`, and Zero-Hijack UI QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
