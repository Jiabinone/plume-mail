# Ticket: ai-related-threads-bilingual-synthesizer-studio-01

## Objective
Implement the **Related Threads AI Bilingual Context Synthesizer & Delta Radar Studio** across `PlumeReaderKit` and `PlumeReaderUI`, empowering users to synthesize cross-language related threads into a bilingual executive narrative, detect price/deadline/scope deltas and unanswered carry-over items, and generate verified bilingual replies straight from `RelatedThreadsCardView`.

## Strict Owned Paths (Do NOT modify files outside this list)
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiModels.swift` (NEW)
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiEngine.swift` (NEW)
- `apple/Sources/PlumeReaderKit/RelatedThreadsAiL10n.swift` (NEW)
- `apple/Sources/PlumeReaderUI/Views/RelatedThreadsCardView.swift` (EDIT — keep ≤ 380 lines)
- `apple/Sources/PlumeReaderUI/Views/RelatedThreadsCardView+AiSynthesizer.swift` (NEW)
- `apple/Sources/PlumeReaderUI/Views/RelatedThreadsAiDrawerView.swift` (NEW)
- `apple/Sources/PlumeReaderUI/Views/RelatedThreadsAiSynthesizerSheetView.swift` (NEW)

## Implementation Plan
1. **`PlumeReaderKit` Pure Models & Engine (`public`, `Sendable`)**:
   - Create `RelatedThreadsAiModels.swift` with Codable/Sendable models for hydrated thread inputs, cross-thread deltas (`high`/`medium`/`info`), carry-over unresolved items (`isSelected` UI binding friendly), chronological timeline entries, reply tone presets (`executive`, `diplomatic`, `direct`, `warm`), Fact Guard verification reports, synthesis reports, reply drafts (subject, body, back-translation, preserved/missing facts), and 24h TTL SQLite cache envelopes.
   - Create `RelatedThreadsAiEngine.swift`:
     - Deterministic FNV-1a 64-bit cache key builder (`related_threads_ai:<hash>:<targetLang>`) incorporating current message ID, sorted candidate IDs/dates, target language, and glossary fingerprint (`TranslationGlossaryStore.shared.entries`).
     - Bounded digest builder combining `detail` body + up to 4 hydrated related thread bodies (capped cleanly to prevent prompt bloat).
     - Strict JSON prompt builders for (a) Cross-Thread Bilingual Synthesis + Deltas + Carry-Over Items, and (b) Context-Aware Bilingual Reply incorporating checked carry-over items and delta clarifications; plus `[SEG N]` batch translation helper for multilingual timeline summaries with custom glossary injection.
     - Resilient JSON parser (strips markdown code fences, extracts first `{...}` block, handles missing optional fields cleanly without crashing).
     - Deterministic `verifyFactGuard(sources:generatedText:)` extracting currencies/amounts, percentages, dates, and uppercase alphanumeric ticket/PO tokens (`PO-`, `INV-`, `#1234`, etc.) to flag omitted or altered critical facts.
     - Deterministic local heuristic synthesis fallback (used when AI is disabled outside `--demo`) and rich EN/ZH-Hans (plus JA/KO/FR/DE/ES sample) `--demo` fixtures.
     - Markdown bilingual brief exporter (`exportMarkdownBrief(report:detail:localeCode:)`).
   - Create `RelatedThreadsAiL10n.swift` with complete `en` and `zh-Hans` dictionaries and 100% key parity.

2. **`PlumeReaderUI` Host Wiring & Atelier Views (`package`)**:
   - Update `RelatedThreadsCardView.swift` minimally:
     - Add header ✨ **AI Brief** toggle pill beside `summaryCount` / `collapseButton` (using `palette.accentAi` / `palette.accentAiSoft`, `PlumeMotion.snappy`, and `reduceMotion`).
     - Render collapsible `RelatedThreadsAiDrawerView` below the candidate list when activated, and attach `.sheet(isPresented: $showAiSynthesizerSheet)` presenting `RelatedThreadsAiSynthesizerSheetView`.
     - Reset per-message AI drawer state cleanly on `.onChange(of: detail.summary.id)`.
   - Create `RelatedThreadsCardView+AiSynthesizer.swift`:
     - Parallel hydration of up to 4 candidate bodies via `store.client.readMessage(id: candidate.message.id, allowRemote: false)` with graceful fallback to `candidate.message.snippet`.
     - Cache-first orchestration (`store.client.getTranslationCache(key:)` / `setTranslationCache(key:contentJson:)`) skipping cache writes for `--demo` fixtures; live Responses API execution via `store.client.aiDraftReply(messageId: detail.summary.id, instruction: ..., outputLanguage: ...)` and `store.client.aiTranslateText(subject:body:targetLanguage:)` for back-translation / bilingual timeline segments.
     - One-click Compose handoff: calls `store.prepareReply(detail: detail, replyAll: false)`, updates `store.composeState.subject` (if non-empty) and `store.composeState.body`, and opens the compose window (`openWindow(id: "compose")`).
     - AI-disabled non-demo path shows heuristic synthesis + working CTA to open Settings → AI (`store.openSettings(tab: .ai)` or equivalent `Notification`/environment action available in `PlumeAppCore` — verify exact `AppStore` settings navigation API before calling).
   - Create `RelatedThreadsAiDrawerView.swift`:
     - Compact Plume Atelier inline drawer showing bilingual executive summary, source-language & target-language switcher (`TranslationTargetLanguage`), delta badges, clickable `[#N]` thread citation chips (`store.openMessageById`), Refresh button, and "Open Full Studio" button.
   - Create `RelatedThreadsAiSynthesizerSheetView.swift`:
     - `820×580` Atelier sheet with 3 tabs (`Overview & Deltas`, `Bilingual Timeline`, `Context Reply`), interactive carry-over checklist, Fact Guard status banner, target-language + tone selectors, live reply generation + back-translation verification side-by-side preview, Copy Bilingual Markdown Brief button, and Open in Compose CTA.

## Fast Zero-Compile Delivery Contract (MUST FOLLOW)
- **DO NOT** write unit test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- **DO** manually verify every new/edited `.swift` file is **≤ 800 lines** (e.g., via `wc -l`), double-check Swift 6 types/imports/method signatures against `PlumeModels`, `PlumeClient`, `PlumeAppCore`, and `PlumeReaderKit`, verify 100% EN/ZH-Hans L10n key parity, ensure `--demo` works completely offline with zero real API keys, and commit/package cleanly.