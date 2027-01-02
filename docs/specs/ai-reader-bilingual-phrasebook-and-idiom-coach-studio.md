# Spec: Reader AI Bilingual Phrasebook, Idiom Coach & Expression Vault Studio

## 1. Background & Problem
Cross-language professionals read dozens of native foreign-language business emails every week (English, Japanese, German, French, Chinese). Beyond understanding a single email via translation, a huge daily need is **capturing authentic native idioms, diplomatic escalations, executive phrasings, and polite pushback patterns** from real correspondence (e.g., *"gentle nudge ahead of Friday's freeze"*, *"looping in legal to unblock sign-off"*, *"お手数をおかけしますが"*, *"承蒙关照"*) so they can reuse them accurately in future replies.

While Plume Mail already has a strict 1-to-1 Terminology Glossary for proper nouns and acronyms (`TranslationGlossaryStore`), it has no **Bilingual Phrasebook & Idiom Coach** that:
- Mines reusable sentence patterns, idioms, and subtle pragmatic expressions from the currently open email;
- Explains cultural register, nuance, and "when to use / when to avoid" guidance in the user's native language;
- Converts extracted expressions into fill-in-the-blank reusable templates (`"Following up on [topic] ahead of [deadline]"`);
- Saves favorites into a searchable, persistent local **Expression Vault** with 1-click **"Insert into Reply / Compose"** and Markdown / Anki TSV flashcard export.

## 2. Goals
1. **Expression Vault Models & Persistent Local Store (`PlumeReaderKit`)**:
   - Define `PhrasebookRegister` (`.executive`, `.diplomatic`, `.negotiation`, `.technical`, `.warmFollowUp`, `.legalCaution`), `BilingualPhraseEntry` (`id`, `expression`, `sourceLanguage`, `nativeTranslation`, `nuanceExplanation`, `usageGuidance`, `avoidWhen`, `reusableTemplate`, `exampleSentence`, `exampleTranslation`, `register`, `sourceSubject`, `sourceSender`, `savedAtTs`, `isFavorite`), and `PhrasebookExtractionResult`.
   - Implement `BilingualPhrasebookStore` (`@Observable @MainActor`) persisted to Application Support JSON with strict `--demo` isolation and curated realistic EN/JA/DE/ZH business expressions pre-seeded in `--demo` mode.
2. **AI Email Idiom & Expression Miner (`BilingualPhrasebookEngine`)**:
   - Analyze the currently open `MessageDetail` (subject + plain/HTML text) via `store.client.aiCompleteText(..., scenario: "analysis", outputLanguage: ..., responseFormat: "json")` to extract 4–6 high-value reusable expressions, pragmatic nuances, cultural cautions, and slot-based reply templates.
   - Provide rich deterministic `--demo` extraction tailored to the active message's content/language when AI is not enabled in demo mode.
   - Provide deterministic export formatters:
     - **Markdown Study Sheet** (`exportMarkdown(entries:localeCode:)`)
     - **Anki TSV Flashcards** (`exportAnkiTsv(entries:)`)
3. **Reader Toolbar Entry & 2-Tab Atelier Phrasebook Studio (`PlumeReaderUI` + `MessageDetailView+Toolbar.swift`)**:
   - Create `BilingualPhrasebookButtonView`: compact Atelier icon button (`text.book.closed` / badge dot when vault has entries) mounted cleanly inside `MessageDetailView+Toolbar.swift` (`detailActionSharing`) that hosts `BilingualPhrasebookStudioSheetView` via `.sheet` without adding any state variables to `MessageDetailView.swift`.
   - Create `BilingualPhrasebookStudioSheetView` (clean 860×620 macOS Atelier sheet):
     - **Tab 1: Extract from Current Email**:
       - Header with target explanation language selector, **"Mine Expressions with AI"** / **"Re-Analyze"** CTA, and loading/error states;
       - Rich expression cards showing the original foreign expression, register color pill, natural native translation, **"Nuance & When to Use"**, **"Caution / Avoid When"**, slot-based **Reusable Template** box, and action bar (**"Save to Vault"**, **"Copy Template"**, **"Use in Reply"**);
     - **Tab 2: My Expression Vault**:
       - Live search box + register filter pills + favorites-only toggle;
       - Saved phrase cards with favorite star, copy, **"Use in Compose"**, and delete controls;
       - One-click **"Copy Markdown Study Sheet"** and **"Export Anki TSV"** actions (via `NSSavePanel` / clipboard with confirmation toast).

## 3. Non-Goals
- Do not modify `MessageDetailView.swift`, `MessageDetailView+Translation.swift`, `SelectionTranslatePopoverView.swift`, or Rust daemon files.
- Do not duplicate proper-noun Glossary management (`TranslationGlossaryStore`).
- Do not introduce any third-party Swift dependencies.

## 4. File Size & Architecture Constraints
- Keep `MessageDetailView+Toolbar.swift` strictly ≤ 800 lines (currently 422 lines; add only 2–4 lines in `detailActionSharing`).
- Keep every newly created file in `PlumeReaderKit` and `PlumeReaderUI` strictly ≤ 800 lines.
- Use Swift 6 `package` visibility and explicit imports; maintain 100% EN/ZH localization key parity in `BilingualPhrasebookL10n.swift`.
