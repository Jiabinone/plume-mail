# Reader AI Bilingual Plain-Language Simplifier & Reading-Level Adapter Studio

## 1. Problem & User Value
Cross-language power users frequently receive dense foreign emails—legal notices, compliance updates, technical RFCs, bureaucratic Japanese/German/English procurement memos, or long financial briefings. Even after literal translation, complex nested clauses and domain-heavy phrasing remain slow to digest, hard to forward to non-technical teammates, and intimidating for language learners who want graded bilingual reading support.

This feature adds a **Bilingual Plain-Language & Reading-Level Adapter Studio** directly inside the Reader's inline translation capsule (`MessageDetailView+Translation.swift`), letting users transform any email into 4 calibrated reading-complexity tiers while enforcing a deterministic **Zero-Fact-Loss Guard** so dates, monetary figures, percentages, and obligations are never silently dropped during simplification.

## 2. Architecture & Module Placement
- **Domain Kit (`PlumeReaderKit`)**:
  - `ReaderPlainLanguageModels.swift`: Reading-level tiers (`executive30s`, `plainEveryday`, `languageLearner`, `structuredTechnical`), local complexity metrics (`ReaderComplexityMetrics`), fact-anchor verification items (`ReaderFactAnchorCheck`), simplified bilingual paragraph pairs (`ReaderPlainParagraphPair`), learner vocabulary glosses (`ReaderLearnerVocabItem`), studio result payload (`ReaderPlainLanguageReport`), and per-message/language/tier in-memory cache (`ReaderPlainLanguageCache`).
  - `ReaderPlainLanguageL10n.swift`: Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) localization dictionary with zero missing keys.
  - `ReaderPlainLanguageEngine.swift`:
    - Pure-Swift deterministic readability analyzer (word/character counts, avg sentence length, estimated reading seconds, complexity score) and numeric/currency/date/percentage fact-anchor extractor (`extractFactAnchors`).
    - Fact-Loss Guard (`verifyFactPreservation`) comparing source anchors against simplified output so omitted figures/deadlines are explicitly flagged.
    - Structured JSON prompt builder & tolerant response parser targeting `ai.complete_text` (`scenario: "translation"`, `response_format: "json"`, with `TranslationGlossaryStore.shared.rpcGlossaryParams` automatically injected).
    - Deterministic high-craft EN/ZH `--demo` synthesis engine producing realistic 4-tier bilingual rewrites, complexity deltas, fact-preservation checks, and vocabulary glosses when AI is disabled in demo mode.
    - Markdown Bilingual Brief exporter (`exportMarkdown`).
- **UI Kit (`PlumeReaderUI`)**:
  - `ReaderPlainLanguageButtonView.swift`: Compact icon button (`text.badge.star` / complexity alert dot when source email is dense) mounted in `MessageDetailView+Translation.swift`, opening the studio sheet with `.plumeThemeScope()`.
  - `ReaderPlainLanguageCardsView.swift`: Reusable Atelier cards for the Complexity Audit KPI strip, Zero-Fact-Loss Guard checklist, Side-by-Side Original ↔ Simplified Bilingual Paragraph Deck, and Learner Vocabulary Gloss Cards (with one-click **Lock to Glossary** via `TranslationGlossaryStore.shared.addEntry`).
  - `ReaderPlainLanguageStudioSheetView.swift`: Full studio sheet (`760×660`) with reading-level segmented/pill switcher, target language picker (`TranslationTargetLanguage`), glossary injection status badge, privacy/local-only guard banner, live regenerate button, copy bilingual brief action, and one-click **Open Draft with Simplified Brief** callback.
- **App Wiring (`PlumeApp`)**:
  - `MessageDetailView+Translation.swift`: Mount `ReaderPlainLanguageButtonView` next to `TranslationFidelityQaTriggerView` (~15 lines, keeping the file well below 530 lines) and wire `onOpenComposeWithBrief` to pre-fill a forward/reply draft in the compose window.

## 3. Core User Flows
1. **Trigger & Instant Local Audit**: Opening the studio immediately computes local readability metrics and source fact anchors (numbers, currencies, dates, percentages) without waiting on network latency.
2. **4 Reading-Level Tiers**:
   - **30-Sec Executive (`executive30s`)**: BLUF headline + 3–5 concise bullets + decision/deadline callout.
   - **Plain Everyday (`plainEveryday`)**: Short active-voice sentences, zero bureaucratic jargon, side-by-side bilingual paragraphs.
   - **Graded Bilingual Reader (`languageLearner`)**: CEFR B1–B2 simplified prose + target-language learner vocabulary/idiom cards with pronunciation/register notes and one-click Glossary lock.
   - **Structured Technical Clarity (`structuredTechnical`)**: Preserves exact technical/contract terminology while untangling dense multi-clause paragraphs into scannable numbered points.
3. **Real AI & Demo Execution**:
   - Real AI: Calls `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` (`scenario: "translation"`, `responseFormat: "json"`, `glossary: TranslationGlossaryStore.shared.rpcGlossaryParams`). Respects `store.composeTranslateLocalOnly` / cloud privacy boundary.
   - Demo Mode (`--demo` with AI off): Instant tier-aware bilingual demo synthesis matching the selected email and target language.
4. **Zero-Fact-Loss Verification & Action Handoff**:
   - Every numeric/date/currency anchor extracted from the source email is verified against the simplified output (`preserved` vs `omitted` pill badges).
   - Users can copy the formatted Bilingual Plain Brief as Markdown or open a Compose draft pre-populated with the simplified bilingual summary for teammates/executives.

## 4. Non-Goals & Guardrails
- Zero third-party Swift packages; pure SwiftUI + Foundation.
- Every new or modified `.swift` file strictly ≤ 800 lines.
- No fake buttons, no hardcoded API keys, full EN/ZH parity.
