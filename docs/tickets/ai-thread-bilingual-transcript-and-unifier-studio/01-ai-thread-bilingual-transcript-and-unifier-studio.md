# Ticket: `ai-thread-bilingual-transcript-and-unifier-studio-01`

## Objective
Implement the **Thread Bilingual Transcript & Multi-Language Unifier Studio** in `PlumeReaderKit`, `PlumeReaderUI`, and `MessageDetailView+Translation.swift` so users can unify multi-turn / mixed-language email threads into a single glossary-locked bilingual transcript and convergence brief.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeReaderKit/ThreadBilingualTranscriptModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ThreadBilingualTranscriptL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/ThreadBilingualTranscriptEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ThreadBilingualTranscriptButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ThreadBilingualTranscriptCardsView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ThreadBilingualTranscriptStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift` (edit: ~20 lines)

## Implementation Checklist
1. **Models & L10n (`PlumeReaderKit`)**:
   - Define `ThreadTranscriptTone` (`natural`, `formal`, `concise`), `ThreadTurnShiftTag` (`opening`, `proposal`, `counter`, `question`, `approval`, `escalation`, `update`), `ThreadTurnSourceInput`, `ThreadLanguageFlowStats`, `ThreadBilingualTurnResult`, `ThreadConvergenceBrief`, `ThreadBilingualTranscriptResult`, and `ThreadBilingualTranscriptState`.
   - Implement symmetric EN + ZH-Hans localization tables in `ThreadBilingualTranscriptL10n.swift`.
2. **Engine (`ThreadBilingualTranscriptEngine.swift`)**:
   - Implement lightweight per-turn language detection (`detectLanguageCode(for:)`) and language-flow summary computation (`analyzeLanguageFlow(turns:)`).
   - Build prompts for `store.client.aiCompleteText` that embed up to 8 chronological turns (each bounded cleanly to avoid token bloat) plus active enabled glossary rules from `TranslationGlossaryStore.shared`, requesting structured JSON output for the unified convergence brief and per-turn bilingual translations.
   - Parse JSON robustly (stripping code fences, matching turns by ID/index, tolerating partial fields) and provide deterministic multilingual `--demo` fallback (`buildDemoResult(...)`) that works richly even on single-message demo items by showing thread context turns cleanly.
   - Implement `renderMarkdownTranscript(_:showOriginal:localeCode:)` for clipboard export and `buildReplySeed(_:localeCode:)` for compose handoff.
3. **UI Views (`PlumeReaderUI`)**:
   - `ThreadBilingualTranscriptButtonView.swift`: compact Atelier icon button matching `TranslationCompareTriggerButton` / `ReaderPlainLanguageButtonView` sizing (`22x22` icon button in the inline translation capsule) that opens `ThreadBilingualTranscriptStudioSheetView`.
   - `ThreadBilingualTranscriptCardsView.swift`:
     - **Language Flow Ribbon**: horizontal chips showing detected turn languages (`EN → JA → ZH`), switch count, and glossary-applied badge.
     - **Convergence Brief Card**: unified summary, agreed decisions list, and open questions list.
     - **Chronological Bilingual Turn Cards**: speaker badge, relative/short date, source-language pill, shift-tag badge, fluent target-language text with subtle left accent bar, and optional original excerpt when `showOriginal` is enabled.
   - `ThreadBilingualTranscriptStudioSheetView.swift`:
     - On appear, hydrates up to 8 messages from `store.threadMessages` (falling back to `[detail]` and using `store.client.getMessage(id:)` for missing bodies when connected and not demo-only).
     - Toolbar controls: target language picker (`TranslationTargetLanguage`), tone segmented control (`Natural / Formal / Concise`), `Show Original` toggle, and Refresh button.
     - Footer actions: `Copy Bilingual Markdown` (with transient copied feedback) and `Insert Brief into Reply` (invoking `onOpenReplyWithSummary` callback).
4. **Reader Wiring (`MessageDetailView+Translation.swift`)**:
   - Mount `ThreadBilingualTranscriptButtonView` cleanly inside `inlineTranslationCapsule(_:)` alongside existing translation studio buttons, and wire `onOpenReplyWithSummary` to prepare a reply in `store.composeState` and call `openWindow(id: "compose")`.
   - Also expose a `Menu` action inside the translation globe menu section for quick discovery.
   - **Do NOT touch `MessageDetailView+Toolbar.swift`**.

## Constraints (Fast Zero-Compile Dev Mode)
- **DO NOT** write unit tests or run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-verification round.
- Keep all new files ≤ 550 lines and `MessageDetailView+Translation.swift` strictly ≤ 800 lines.
- Zero third-party Swift packages; explicit target imports (`PlumeModels`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`).
- Compilation, file-size redline checks, and live AI/UI QA (`--view unified_inbox`) will execute in the scheduled verification round.
