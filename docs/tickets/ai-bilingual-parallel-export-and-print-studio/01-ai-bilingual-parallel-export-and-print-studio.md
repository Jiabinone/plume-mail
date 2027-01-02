# Ticket: Reader AI Bilingual Parallel Print & Dossier Export Studio

## Goal
Build the end-to-end **Reader AI Bilingual Parallel Print & Dossier Export Studio** (`ai-bilingual-parallel-export-and-print-studio-01`) so users can open any email's Share/Export menu in Reader and generate, inspect, edit, print, or export a publication-grade bilingual document (PDF, standalone HTML, Markdown, or Clipboard).

## Owned Paths (Strictly Stay Within These Files)
- `apple/Sources/PlumeReaderKit/BilingualExportAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualExportAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualExportAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualExportAiDeliveryService.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualExportAiPreviewView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualExportAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+BilingualExport.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift` (modify — add optional `bilingualExportTitle` & `onBilingualExport` to `ExportToolbarMenuButton`)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift` (modify — wire `bilingualExportTitle` & `onBilingualExport` in `detailActionSharing`)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift` (modify — attach `.bilingualExportSheetHost(store: store)`)

## Implementation Plan
1. **Models & L10n (`PlumeReaderKit`)**:
   - Create `BilingualExportAiModels.swift` with `Sendable`/`Equatable` types:
     - `BilingualExportLayout`: `.sideBySide`, `.interleaved`, `.translationFirstWithAppendix`
     - `BilingualExportOptions`: `targetLanguage: TranslationTargetLanguage`, `layout: BilingualExportLayout`, `includeExecutiveAbstract: Bool`, `includeGlossaryFootnotes: Bool`, `includeMetadataHeader: Bool`, `stripPrivateRoutingHeaders: Bool`
     - `BilingualExportParagraph`: `id: String`, `index: Int`, `isHeading: Bool`, `originalText: String`, `translatedText: String`
     - `BilingualExportGlossaryTerm`: `id: String`, `sourceTerm: String`, `translatedTerm: String`, `note: String`
     - `BilingualExportFactIssue`: `id: String`, `paragraphIndex: Int`, `token: String`, `kind: String` (number / currency / date / percentage)
     - `BilingualExportDocument`: subject pair, detected source language, target language, abstract pair, paragraphs, glossary terms, translator note, fact issues, `isDemoFallback: Bool`, `generatedAt: Date`, `elapsedMs: Int?`.
   - Create `BilingualExportAiL10n.swift` with complete EN and ZH-Hans strings for every UI label, layout title, option toggle, export feedback toast, and printed document section heading.
2. **AI Engine, Fact-Guard & Renderers (`PlumeReaderKit`)**:
   - Create `BilingualExportAiEngine.swift`:
     - `segmentParagraphs(from detail: MessageDetail) -> [(isHeading: Bool, text: String)]`: clean plain-text/HTML-stripped segmentation preserving headings and list blocks (capped sensibly so prompt stays crisp).
     - `suggestTargetLanguage(for detail: MessageDetail, uiLocale: String) -> TranslationTargetLanguage`: detects CJK vs Latin vs Japanese/Korean scripts and recommends the complementary target language.
     - `buildPrompt(...)` & `parseAiResponse(rawText:detail:options:sourceParagraphs:)`: parses strict JSON (handling markdown code fences cleanly) into `BilingualExportDocument`.
     - `auditFacts(paragraphs: [BilingualExportParagraph]) -> [BilingualExportFactIssue]`: deterministic regex check comparing currencies (`$`, `€`, `£`, `¥`, `USD`, `CNY`, `JPY`), percentages, ISO/slash dates, and multi-digit figures between original and translated text.
     - `makeDemoDocument(detail: MessageDetail, options: BilingualExportOptions, localeCode: String) -> BilingualExportDocument`: produces realistic, content-aware bilingual paragraphs, executive abstract, glossary terms, and cultural note in `--demo` mode so every layout & export works immediately without network credentials.
     - `renderHTML(document:options:detail:labels:localeCode:) -> String`: self-contained print-ready HTML+CSS with `@media print`, crisp typography, `break-inside: avoid` per row, clean 2-column CSS grid for `sideBySide`, styled bilingual callout cards for `interleaved`, and structured appendix for `translationFirstWithAppendix`. Escape all HTML entities safely.
     - `renderMarkdown(document:options:detail:labels:localeCode:) -> String`: clean GFM Markdown (parallel table / interleaved blockquotes / appendix + glossary table).
3. **Native Delivery Service (`PlumeReaderUI`)**:
   - Create `BilingualExportAiDeliveryService.swift` (`@MainActor`):
     - Reuses the privacy-safe offscreen `WKWebView` + `WKContentRuleList` (blocking remote `http(s)://`) pattern to execute `printDocument(...)` (`NSPrintOperation`), `exportPDF(...)` (`createPDF` + `NSSavePanel`), `exportHTML(...)` (`NSSavePanel`), `exportMarkdown(...)` (`NSSavePanel`), and `copyMarkdown(...)` (`NSPasteboard`).
4. **Atelier UI Studio (`PlumeReaderUI`)**:
   - Create `BilingualExportAiPreviewView.swift`: renders the live bilingual preview matching the selected `BilingualExportLayout`, displays the Fact-Guard badge (green when all verified, amber list with jump/highlight when issues found), allows quick inline editing of any translated paragraph before export, and renders the collapsible/visible glossary footnote table & translator nuance callout.
   - Create `BilingualExportAiStudioSheetView.swift`:
     - Header with title, detected source -> target language picker (`TranslationTargetLanguage.allCases`), and "Regenerate with AI" button (using `store.client.aiCompleteText(system:prompt:scenario: "translation", outputLanguage: target.aiLanguageCode, responseFormat: "json", glossary: glossaryParams)`, with fallback to `store.client.aiTranslateText(...)` and graceful `--demo` fallback when `!store.settings.ai.enabled && (store.isDemoMode || CommandLine.arguments.contains("--demo"))`).
     - Responsive Atelier control bar: 3-way layout segmented picker + compact toggle chips (Abstract, Glossary, Metadata, Strip Private Headers).
     - Scrollable `BilingualExportAiPreviewView` canvas.
     - Bottom action bar with Print, Export PDF, Export HTML, Export Markdown, Copy Markdown buttons + inline status feedback pill.
5. **Reader Toolbar Wiring (`PlumeApp`)**:
   - Create `MessageDetailView+BilingualExport.swift` mirroring `MessageDetailView+Redaction.swift` (`BilingualExportCoordinator`, `BilingualExportSheetHostModifier`, `openBilingualExportStudio(for:)`).
   - Add optional `bilingualExportTitle: String? = nil` and `onBilingualExport: (() -> Void)? = nil` to `ExportToolbarMenuButton` in `MessageDetailView+Controls.swift`, wire it in `MessageDetailView+Toolbar.swift`, and attach `.bilingualExportSheetHost(store: store)` in `MessageDetailView+Header.swift`.

## Strict Guardrails (Fast Zero-Compile Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this turn. Compilation, line-count checks, and visual QA are batched on every 3rd verification round.
- Keep every modified and new Swift file **≤ 800 lines** and strictly Swift 6 concurrency-safe (`Sendable`, `@MainActor` where appropriate, explicit `import`s, zero `@_exported import`, zero third-party packages).
- Never embed any real API key anywhere. Ensure 100% EN/ZH localization parity and smooth `--demo` functionality.
