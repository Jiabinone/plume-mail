# Ticket: ai-attachments-bilingual-pack-translator-and-glossary-studio-01

## Goal
Build the **Attachments Hub AI Batch Bilingual Translator & Cross-Document Glossary Pack Studio** in `PlumeAttachmentsKit`, `PlumeAttachmentsUI`, `AttachmentsHubView+AiBilingualPack.swift`, and `AttachmentsHubView.swift`, enabling multi-attachment batch bilingual translation with pre-scan cross-document term locking, Fact-Guard verification, and unified parallel Markdown/HTML dossier export.

## Strict Constraints (Fast Dev Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this round (compilation, line-limit checks, and live UI/AI QA are deferred to the batch verification round).
- Keep every new and edited `.swift` file strictly **≤ 800 lines**.
- Zero third-party Swift dependencies; explicit module imports only (`PlumeModels`, `PlumeAppCore`, `PlumeAttachmentsKit`, `PlumeAttachmentsUI`); never add `@_exported import`.
- Never hardcode API keys or leave placeholder/stub buttons.
- Complete symmetric EN (`en`) and ZH (`zh-Hans`) localization for all UI strings.

## Owned Paths
- `apple/Sources/PlumeAttachmentsKit/AttachmentBilingualPackModels.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/AttachmentBilingualPackL10n.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/AttachmentBilingualPackEngine.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentBilingualPackButtonView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentBilingualPackCardsView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentBilingualPackStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+AiBilingualPack.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView.swift` (edit — minimal state/button/sheet hook)

## Implementation Checklist
1. **Models (`AttachmentBilingualPackModels.swift`)**:
   - Define `AttachmentPackSelectionPreset` (`allForeign`, `docsAndPdfs`, `latestFive`), `AttachmentPackItemCandidate`, `AttachmentPackSharedTerm`, `AttachmentPackParallelSegment` (`index`, `originalText`, `translatedText`, `note`), `AttachmentPackFactGuardSummary` (`checkedCount`, `preservedCount`, `missingTokens`), `AttachmentPackTranslationItem`, `AttachmentPackRunProgress`, and `AttachmentBilingualPackExportFormat` (`markdown`, `html`).
2. **Localization (`AttachmentBilingualPackL10n.swift`)**:
   - Provide complete symmetric `en` and `zh-Hans` localization maps for button labels, selection presets, cross-doc glossary scan cards, batch progress/cancel controls, fact-guard badges, parallel viewer labels, and Markdown/HTML export & copy toasts.
3. **Engine (`AttachmentBilingualPackEngine.swift`)**:
   - Implement `buildCandidates(from attachments: [IndexedAttachment], contentIndex: AttachmentContentIndexStore) -> [AttachmentPackItemCandidate]` extracting available indexed text snippets (falling back to filename/subject/sender context when unindexed) and detecting source language via `NLLanguageRecognizer`.
   - Implement `applyPreset(_:to candidates:) -> Set<String>` and `mineSharedTerms(across selected: [AttachmentPackItemCandidate], existingGlossary: [TranslationGlossaryEntry]) -> [AttachmentPackSharedTerm]` detecting recurring acronyms, capitalized terms, and domain phrases across documents.
   - Implement `buildDocumentPrompt(candidate:targetLanguage:tone:glossary:sharedTerms:uiLocale:) -> (system: String, prompt: String)` and tolerant JSON parser `parseAiResponse(...) -> AttachmentPackTranslationItem?` for `ai.complete_text` (`scenario: "translation"`, `response_format: "json"`, with `TranslationGlossaryStore.shared.rpcGlossaryParams` merged with session-locked shared terms).
   - Implement deterministic `verifyDocumentFacts(source:translated:) -> AttachmentPackFactGuardSummary`.
   - Implement deterministic `buildDemoTranslationItem(for candidate:targetLanguage:tone:sharedTerms:localeCode:) -> AttachmentPackTranslationItem` so `--view attachments --demo` produces rich multi-document parallel translations without network calls.
   - Implement `exportMarkdownDossier(items:targetLanguage:sharedTerms:localeCode:) -> String` and `exportHtmlDossier(items:targetLanguage:sharedTerms:localeCode:) -> String` (properly HTML-escaped, clean two-column parallel print table).
4. **UI Views (`PlumeAttachmentsUI`)**:
   - `AttachmentBilingualPackButtonView.swift`: Compact pill button matching `AttachmentSemanticFinderButtonView` style.
   - `AttachmentBilingualPackCardsView.swift`: Modular cards for Attachment Selection list + preset pills, Cross-Document Shared Term Pre-Scan chips (with one-click Lock to Glossary via `TranslationGlossaryStore.shared.addEntry(source:target:preserveOriginal:false, note:)`), Batch Progress bar with Stop button, and Per-Document Parallel Bilingual Viewer with Fact-Guard & Glossary Match badges + Jump to Attachment button.
   - `AttachmentBilingualPackStudioSheetView.swift`: `840×680` studio sheet coordinating candidate loading, target language (`TranslationTargetLanguage`) & tone (`TranslationTone`) pickers, cancellable sequential/bounded batch execution via `store.client.aiCompleteText` (respecting cloud privacy/local-only settings + `--demo` fallback), Copy Unified Brief, Save Markdown/HTML Dossier (`NSSavePanel`), and Jump to Attachment callback.
5. **App Integration (`AttachmentsHubView+AiBilingualPack.swift` & `AttachmentsHubView.swift`)**:
   - Create `AttachmentsHubView+AiBilingualPack.swift` mirroring `AttachmentsHubView+AiSemanticFinder.swift` (`aiBilingualPackButton`, `aiBilingualPackStudioSheet`, selection helper).
   - Wire `@State var showAiBilingualPackStudio: Bool = false`, `aiBilingualPackButton`, and `.sheet(isPresented: $showAiBilingualPackStudio)` into `AttachmentsHubView.swift` (~12 lines total).

## Definition of Done (No Build/Test Commands)
- All 8 owned files are created/updated cleanly with Swift 6 `package` visibility and explicit imports.
- Real AI batch pipeline calls `store.client.aiCompleteText` with glossary terms injected and supports mid-batch cancellation; `--view attachments --demo` showcases end-to-end multi-file translation, shared-term locking, and Markdown/HTML export.
- All files strictly ≤ 800 lines; EN/ZH localization keys 100% symmetric.
