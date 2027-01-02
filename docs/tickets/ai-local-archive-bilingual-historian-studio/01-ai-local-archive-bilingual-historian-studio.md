# Ticket: ai-local-archive-bilingual-historian-studio-01

## Objective
Implement the **Local Archive AI Bilingual Historian, Instant Translator & Cross-Archive Q&A Studio** across `PlumeAttachmentsKit`, `PlumeAttachmentsUI`, and `LocalArchiveInspectorSheetView` in `PlumeApp`, bringing paragraph-level bilingual translation, cross-archive chronological synthesis, cited cross-language Q&A, and bilingual Markdown dossier export to `.eml` / `.mbox` archives.

## Strict Owned Paths (Do NOT modify files outside this list)
- `apple/Sources/PlumeAttachmentsKit/LocalArchiveAiModels.swift` (NEW)
- `apple/Sources/PlumeAttachmentsKit/LocalArchiveAiEngine.swift` (NEW)
- `apple/Sources/PlumeAttachmentsKit/LocalArchiveAiL10n.swift` (NEW)
- `apple/Sources/PlumeAttachmentsUI/Views/LocalArchiveAiDrawerView.swift` (NEW)
- `apple/Sources/PlumeAttachmentsUI/Views/LocalArchiveAiHistorianSheetView.swift` (NEW)
- `apple/Sources/PlumeApp/Views/LocalArchiveInspectorSheetView.swift` (EDIT — keep ≤ 765 lines!)
- `apple/Sources/PlumeApp/Views/LocalArchiveInspectorSheetView+AiHistorian.swift` (NEW)

## Implementation Plan
1. **`PlumeAttachmentsKit` Pure Models & Engine (`public`, `Sendable`)**:
   - Create `LocalArchiveAiModels.swift` defining Codable/Sendable models for bilingual paragraph pairs (`index`, `sourceText`, `translatedText`), translation layout (`bilingual`, `translatedOnly`), `LocalArchiveMessageAiTranslation`, `LocalArchiveTimelineMilestone` (with `citedMessageIndices: [Int]`), `LocalArchiveKeyFactItem`, `LocalArchiveFactGuardReport`, `LocalArchiveHistorianDossier`, `LocalArchiveQaTurn`, and 24h TTL SQLite cache envelopes.
   - Create `LocalArchiveAiEngine.swift`:
     - FNV-1a 64-bit cache key generators (`local_archive_tr:<hash>:<targetLang>` and `local_archive_hist:<hash>:<targetLang>`).
     - Clean paragraph splitter (capped gracefully to keep latency crisp, e.g. up to 24 paragraphs / 10,000 chars) + `[SEG N]` batch encoder & resilient decoder supporting glossary term injection from `TranslationGlossaryStore.shared`.
     - Bounded multi-message archive digest builder (up to 16 filtered `LocalArchiveMessage` items, indexed `[#1]..[#N]` with sender, date, subject, snippet/body excerpt, and attachment names).
     - Strict JSON prompt builders for (a) Cross-Archive Bilingual Historian Dossier (overview, milestones with `[#N]` citations, key facts/decisions ledger), and (b) Cross-Language Archive Q&A returning concise localized answers with `[#N]` citations.
     - Resilient JSON/code-fence parser, `[#N]` citation index extractor, deterministic `verifyArchiveFactGuard(sourceText:generatedText:)` verifying currencies/amounts, dates, and reference tokens, heuristic local offline analyzer, bilingual Markdown dossier compiler, and realistic EN/ZH-Hans (plus sample JA/DE/FR/KO/ES) `--demo` fixtures matching `LocalArchiveParser.sampleDemoArchive`.
   - Create `LocalArchiveAiL10n.swift` with complete `en` and `zh-Hans` localized strings and 100% key parity.

2. **`PlumeAttachmentsUI` Reusable Studio Views (`package`)**:
   - Create `LocalArchiveAiDrawerView.swift`:
     - Compact Atelier inline card for the selected archived message showing translated subject, paragraph-by-paragraph Bilingual / Translated-Only switcher, `TranslationTargetLanguage` picker, glossary active indicator, Fact Guard badge, Copy Bilingual Text button, Regenerate button, and Open Archive Historian button.
   - Create `LocalArchiveAiHistorianSheetView.swift`:
     - `840×600` Atelier sheet with 2 segmented tabs:
       - **Bilingual Dossier & Timeline**: Executive overview, chronological milestones with clickable `[#N]` citation pills (`onJumpToMessage(Int)`), Key Facts & Figures table, Fact Guard banner, Copy Bilingual Markdown Dossier, and Export `.md` button.
       - **Cross-Archive Q&A**: Multi-turn chat list with clickable `[#N]` citation chips, quick bilingual starter prompt chips, input bar with Enter-to-send, and Stop/Clear controls.
     - Clean offline `--demo` badge and graceful AI-disabled non-demo heuristic banner with Settings → AI hint.

3. **`PlumeApp` Thin Host Wiring (`LocalArchiveInspectorSheetView`)**:
   - Update `LocalArchiveInspectorSheetView.swift` minimally (keep strictly ≤ 765 lines; remember `import PlumeAttachmentsUI` at the top!):
     - Add `@State` properties needed by `+AiHistorian.swift` (keep internal access so the extension file can read/mutate them cleanly).
     - Add compact ✨ **AI Historian** button in `headerToolbar` (disabled when `filteredMessages.isEmpty`).
     - Add compact ✨ **AI Translate** toggle pill in the right message detail pane header and embed `LocalArchiveAiDrawerView` above the message body when toggled open.
     - Attach `.sheet(isPresented: $showAiHistorianSheet)` presenting `LocalArchiveAiHistorianSheetView`, passing `onJumpToMessage` to select that message in the archive list and close the historian sheet.
   - Create `LocalArchiveInspectorSheetView+AiHistorian.swift`:
     - All async orchestration: SQLite KV cache lookup/store (`store.client.getTranslationCache` / `setTranslationCache`, skipping writes in `--demo`), live `[SEG N]` translation via `store.client.aiTranslateText`, live Responses API dossier & Q&A via `store.client.aiDraftReply` (anchored to `store.selectedMessageId ?? store.messages.first?.id`, with graceful `aiTranslateText` fallback when mailbox is empty), `--demo` offline branch, and `.md` dossier `NSSavePanel` export.

## Fast Zero-Compile Delivery Contract (MUST FOLLOW)
- **DO NOT** write unit test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- **DO** manually verify every new/edited `.swift` file is **≤ 800 lines** (`wc -l`, with `LocalArchiveInspectorSheetView.swift` ≤ 765 lines), verify Swift 6 types/visibility (`public` in `PlumeAttachmentsKit`, `package` in `PlumeAttachmentsUI`, explicit `import PlumeAttachmentsUI` in `LocalArchiveInspectorSheetView.swift`), verify 100% EN/ZH-Hans L10n key parity, ensure `--demo` works completely offline with zero real API keys, and commit/package cleanly.