# Thread Bilingual Transcript & Multi-Language Unifier Studio

## Problem & Motivation
In international email threads, participants frequently switch languages across replies (e.g., HQ opens in English, a Tokyo partner responds in Japanese, Munich legal adds conditions in German, and an internal teammate forwards context in Chinese). Currently, Plume Mail's reader translation translates only the single focused message, forcing users to click through each turn manually and piece together cross-language agreements and contradictions in their head.

## Goals
1. **Unified Thread Language Map & Flow Ribbon**:
   - Inspects all turns in the active thread (`store.threadMessages`, hydrating full bodies via `store.client.getMessage` up to a bounded window of 8 recent turns, with realistic multi-language thread synthesis in `--demo` mode when a demo message has a single turn or short thread).
   - Detects each turn's source language (`EN`, `JA`, `ZH`, `DE`, `FR`, `KO`, `ES`) and displays a crisp **Language Flow Ribbon** (e.g., `EN → JA → ZH · 3 turns · 2 switches`).
2. **Chronological Bilingual Thread Transcript (`ai.complete_text` + Glossary Injection)**:
   - Calls live `store.client.aiCompleteText` (compatible with Responses API `/responses` and Chat Completions) injecting active enabled entries from `TranslationGlossaryStore.shared`, user-selected target language (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), and register tone (`Natural`, `Formal`, `Concise`).
   - Produces:
     - **Unified Cross-Language Convergence Brief**: 1-paragraph executive summary of where the thread stands, key agreed points, and unresolved questions tagged by speaker.
     - **Turn-by-Turn Bilingual Transcript**: chronological cards showing speaker avatar initials, timestamp, detected source language pill, fluent target-language translation, optional collapsible/side-by-side original excerpt toggle, and key-shift tag (`Proposal`, `Counter`, `Approval`, `Question`, `Escalation`).
   - Provides rich deterministic bilingual `--demo` fallback when running in `--demo` mode or when live AI is unconfigured.
3. **High-Leverage Actions & Seamless Reader Integration**:
   - Mounted cleanly in `MessageDetailView+Translation.swift` (NOT touching `MessageDetailView+Toolbar.swift`) via:
     - A dedicated entry inside the inline translation Globe Menu (`Menu`) so it is always reachable without cluttering narrow toolbars.
     - A compact `ThreadBilingualTranscriptButtonView` trigger pill in the inline translation capsule (`MessageDetailView+Translation.swift`).
   - Actions inside the studio sheet:
     - **Toggle Show Original** (side-by-side / stacked bilingual mode vs. clean unified target-language reading).
     - **Copy Bilingual Thread Transcript (Markdown)** to clipboard.
     - **Insert Unified Summary into Reply** (seeds Compose window via callback and opens Compose).
     - **Re-Unify** when switching target language or translation tone.

## Architecture & Module Boundaries
- **`PlumeReaderKit`**:
  - `ThreadBilingualTranscriptModels.swift`: turn input/output structs, language flow stats, inflection tags, tone enum, convergence brief, and studio state.
  - `ThreadBilingualTranscriptL10n.swift`: 100% EN / ZH-Hans symmetric localization keys.
  - `ThreadBilingualTranscriptEngine.swift`: language detector, glossary-aware prompt builder, JSON response parser with resilient fallback, deterministic multilingual demo generator, and Markdown transcript exporter.
- **`PlumeReaderUI`**:
  - `ThreadBilingualTranscriptButtonView.swift`: compact Atelier trigger icon/pill button that presents `ThreadBilingualTranscriptStudioSheetView`.
  - `ThreadBilingualTranscriptCardsView.swift`: language flow ribbon, convergence executive brief card, and chronological bilingual turn cards.
  - `ThreadBilingualTranscriptStudioSheetView.swift`: full studio sheet (`width: 760, height: 620`) orchestrating thread hydration, live `ai.complete_text` invocation, language/tone switchers, original-text toggle, Markdown copy, and reply compose handoff.
- **`PlumeApp`**:
  - `MessageDetailView+Translation.swift`: minimal hook (~20 lines; file currently 516 lines) adding the trigger button and globe menu item alongside existing translation studio triggers.

## Non-Goals & Redlines
- Zero third-party Swift dependencies.
- Never touch `MessageDetailView+Toolbar.swift` (occupied in-flight).
- Keep all new files ≤ 550 lines and `MessageDetailView+Translation.swift` strictly ≤ 800 lines.
