# Spec: Reader Selection Streaming Contextual Q&A, Instant Glossary-Lock & Register Compare Studio

## Problem & Motivation
When reading foreign-language emails in Plume Mail, selecting a phrase or clause opens the floating `SelectionTranslatePopoverView` for a single-shot non-streaming translation or explanation. However, power users frequently hit two immediate friction points right on a selected excerpt:
1. **No Instant Glossary-Lock**: Seeing a recurring product codename, legal term, or acronym (e.g., *Indemnity Cap*, *Net-45*, *Responses API*) requires opening a separate Translation Glossary sheet and re-typing it manually instead of locking it straight into SQLite (`ai.glossary_upsert`) from the selection card.
2. **No Interactive Streaming Follow-Up Q&A / Register Compare**: Users often want to ask a quick targeted question about the highlighted clause (*"Is there a hidden risk or obligation here?"*, *"Compare Literal vs. Business Idiomatic"*, *"Draft a 1-sentence pushback to this clause"*) with real-time Responses API streaming & collapsible reasoning trace — without leaving the reading position.

## Goals
1. **Instant Glossary-Lock Drawer (`SelectionGlossaryQuickLockView`)**:
   - Directly inside the expanded selection studio card (and accessible via a compact "Lock Term / 锁定术语" button in the footer), pre-fill `sourceTerm` from the highlighted text (sanitized & capped cleanly) and `targetTerm` from the active selection translation.
   - Support toggling **"Preserve Original / 保留原文"**, selecting domain (`general`, `engineering`, `business`, `legal`, `product`), and editing a concise note.
   - Persist immediately to **both** `TranslationGlossaryStore.shared` and the Rust daemon SQLite store via `store.client.upsertTranslationGlossary(...)`, show an inline confirmation badge, and offer a 1-click **"Re-translate Email / 用新术语重译全信"** action!
2. **Live Streaming Selection Follow-Up Q&A (`SelectionStreamingQaSectionView`)**:
   - Provide 3 one-click contextual quick-ask chips (*Risk & Obligations*, *Compare 2 Registers*, *How to Reply*) plus a custom question text field.
   - Execute via `PlumeAPIClient.aiCompleteTextStream` + `AiCompleteStreamHub.shared` (`scenario: .analysis`, `injectStoredGlossary: true`, `outputLanguage` synced to UI/target language) with:
     * Live token-by-token streaming markdown/text output
     * Collapsible **Responses API reasoning trace** (`reasoningText`) + TTFT/glossary telemetry pill
     * Inline **Stop / Cancel** button
     * **Copy Answer** and **Quote & Reply with Answer** loop-back actions
   - In `--demo` mode (when AI is disabled), stream realistic progressive bilingual demo answers and reasoning steps so `--demo` and visual QA work out of the box.
3. **File-Size Hygiene on `SelectionTranslatePopoverView.swift`**:
   - Extract `cardFooterActions` and `footerActionButton` from `SelectionTranslatePopoverView.swift` (currently 779 lines) into `SelectionTranslatePopoverView+Footer.swift` so `SelectionTranslatePopoverView.swift` drops cleanly below 710 lines with zero risk of breaching the 800-line redline.

## Constraints
- Do NOT touch `MessageDetailView+Toolbar.swift`, `MessageDetailView+Translation.swift`, or any `ReaderBilingualForward*` files.
- Keep every Swift file strictly ≤ 800 lines, zero third-party dependencies, full EN/ZH localization parity, and explicit imports only.
