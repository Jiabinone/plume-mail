# Attachments Hub AI Batch Bilingual Translator & Cross-Document Glossary Pack Studio

## 1. Problem & User Value
Cross-border deals, procurement tenders, vendor onboarding, and travel reimbursements routinely arrive with 3–8 foreign-language attachments (e.g., an English MSA PDF, a Japanese technical spec, a German invoice/quote, and a Markdown/CSV annex). Today, users must translate attachments one by one, risking inconsistent terminology translations across documents and spending manual effort compiling a unified bilingual review package.

This feature adds a **Batch Bilingual Translator & Cross-Document Glossary Pack Studio** directly in the Attachments Hub (`--view attachments`, `AttachmentsHubView.swift`), letting users multi-select attachments, run a **Cross-Document Term Consistency Pre-Scan** to lock shared terminology before translating, execute a **cancellable per-file Batch Bilingual Translation pipeline** with Fact-Guard verification, and export a **Unified Parallel Bilingual Dossier (Markdown / HTML)** or hand off a bilingual summary pack straight to Compose.

## 2. Architecture & Module Placement
- **Domain Kit (`PlumeAttachmentsKit`)**:
  - `AttachmentBilingualPackModels.swift`:
    - `AttachmentPackItemCandidate`: wraps `IndexedAttachment` + extracted/indexed excerpt + detected source language + selection state.
    - `AttachmentPackSharedTerm`: cross-document recurring term candidate (`sourceTerm`, `occurrenceCount`, `documentNames`, `suggestedTarget`, `isLockedToGlossary`).
    - `AttachmentPackTranslationItem`: per-file bilingual output (`attachmentId`, `filename`, `sourceLanguage`, `targetLanguage`, `translatedTitle`, `executiveSummary`, `parallelSegments: [AttachmentPackParallelSegment]`, `matchedGlossaryTerms`, `factGuardStatus`, `latencyMs`, `isFromDemo`).
    - `AttachmentPackRunProgress`: `completedCount`, `totalCount`, `currentFilename`, `isRunning`, `wasCancelled`.
    - `AttachmentBilingualPackResult`: batch summary, shared terms applied, per-file results, and cross-document consistency score.
  - `AttachmentBilingualPackL10n.swift`: Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) localization dictionary.
  - `AttachmentBilingualPackEngine.swift`:
    - Cross-document term miner (`mineSharedTerms(across candidates:existingGlossary:)`) discovering recurring domain/capitalized/acronym terms appearing across selected attachments and cross-referencing `TranslationGlossaryStore.shared.entries`.
    - Smart candidate preset selector (`allForeign`, `docsAndPdfs`, `latestFive`) + local excerpt loader reading `AttachmentContentIndexStore.shared` / indexed snippet metadata.
    - Structured JSON prompt builder + tolerant parser for per-file `ai.complete_text` (`scenario: "translation"`, `response_format: "json"`, with `TranslationGlossaryStore.shared.rpcGlossaryParams` + session-locked shared terms injected!).
    - Deterministic numeric/currency/date Fact-Guard (`verifyDocumentFacts(source:translated:)`) per translated document.
    - Deterministic rich EN/ZH `--demo` batch translator so `--view attachments --demo` demonstrates multi-file progress, cross-doc glossary locking, side-by-side bilingual tabs, and dossier export immediately.
    - Unified Parallel Bilingual Dossier exporters (`exportMarkdownDossier` and `exportHtmlDossier` with clean print-friendly two-column styling).
- **UI Kit (`PlumeAttachmentsUI`)**:
  - `AttachmentBilingualPackButtonView.swift`: Compact Atelier action pill (`doc.on.doc.fill` / `globe`) matching `AttachmentSemanticFinderButtonView` in `AttachmentsHubView` tool strip.
  - `AttachmentBilingualPackCardsView.swift`: Modular cards for (a) Multi-Select Attachment Picker with quick-select presets, (b) Cross-Document Shared Term Consistency Matrix with one-click **Lock Term to Glossary** (`TranslationGlossaryStore.shared.addEntry`), (c) Live Batch Progress & Cancel strip, and (d) Per-Document Side-by-Side Parallel Translation Viewer with Glossary Match chips & Fact-Guard badges.
  - `AttachmentBilingualPackStudioSheetView.swift`: `840×680` studio sheet with target language selector (`TranslationTargetLanguage`), translation tone selector (`TranslationTone`), privacy/local-only guard banner, Batch Translate / Stop button, Export Unified Markdown / HTML Dossier (via `NSSavePanel` or pasteboard), Copy Bilingual Summary Pack, and **Jump to Attachment in Hub** action.
- **App Wiring (`PlumeApp`)**:
  - `AttachmentsHubView+AiBilingualPack.swift`: Clean extension following the exact pattern of `AttachmentsHubView+AiSemanticFinder.swift`.
  - `AttachmentsHubView.swift`: Add `@State var showAiBilingualPackStudio: Bool = false`, `.sheet(isPresented: $showAiBilingualPackStudio)`, and `aiBilingualPackButton` in `AttachmentFlowLayout` (~12 lines added, keeping `AttachmentsHubView.swift` around ~541 lines).

## 3. Non-Goals & Guardrails
- Completely orthogonal to `AttachmentsHubView+Detail.swift`, `AttachmentsHubView+AiCrossDoc.swift`, and `AttachmentsHubView+AiSemanticFinder.swift`.
- Zero third-party Swift dependencies; pure SwiftUI + Foundation + AppKit (`NSSavePanel` / `NSPasteboard`).
- Every new/modified file strictly ≤ 800 lines; full EN/ZH localization parity; no hardcoded API keys or stub buttons.
