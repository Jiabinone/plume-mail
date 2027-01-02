# Reader AI Bilingual Parallel Print & Dossier Export Studio

## Problem & Motivation
Cross-border teams, executives, legal counsel, and researchers regularly receive critical emails in a foreign language (contracts, vendor proposals, board updates, technical RFCs) and need to print, save as PDF, or share a publication-grade bilingual record. Plume Mail's current export menu (`ExportToolbarMenuButton` -> `MessageExportService`) only outputs single-language raw HTML, Markdown, PDF, or `.eml`, forcing users to manually copy/paste translations into external documents and lose paragraph alignment, terminology footnotes, and numeric accuracy checks.

## Product Goals
1. **Direct Reader Toolbar Entry**: Add a dedicated "Bilingual Print & Export…" ("双语对照打印与导出…") entry inside `ExportToolbarMenuButton` (`MessageDetailView+Controls.swift` / `MessageDetailView+Toolbar.swift`), opening an Atelier studio sheet coordinated via `BilingualExportCoordinator` (`MessageDetailView+BilingualExport.swift`, attached on `MessageDetailView+Header.swift` mirroring `MessageDetailView+Redaction.swift`).
2. **AI Paragraph-Aligned Translation + Executive Abstract + Glossary Footnotes**:
   - Segment the email into clean structural paragraphs (preserving headings, bullet lists, and quote boundaries) without corrupting formatting.
   - Invoke `store.client.aiCompleteText(system:prompt:scenario: "translation", outputLanguage:responseFormat: "json", glossary:)` using active `TranslationGlossaryStore` locked terms, with resilient JSON parsing, automatic fallback to `store.client.aiTranslateText(...)` if structured JSON fails, and rich deterministic `--demo` bilingual fixtures when `--demo` is active without live AI credentials.
   - Generate:
     - Bilingual subject line (`originalSubject` + `translatedSubject`)
     - Bilingual 2–3 sentence Executive Abstract (`originalAbstract` + `translatedAbstract`)
     - Aligned paragraph pairs (`BilingualExportParagraph`: index, kind, originalText, translatedText, optional user-edited override)
     - Extracted domain glossary table (`BilingualExportGlossaryTerm`: sourceTerm, translatedTerm, explanation)
     - Translator cultural/legal nuance note
3. **Deterministic Numeric/Date/Currency Fact-Guard**:
   - Compare numeric tokens, ISO/calendar dates, percentages, and currency amounts across original vs. translated paragraphs before export/print, flagging any missing or altered values so users can edit any paragraph inline prior to generating PDF/HTML/Markdown.
4. **3 Publication-Grade Print & Export Layouts**:
   - `sideBySide`: Two-column responsive/print-safe CSS grid & Markdown table (Original Left | Translation Right, `break-inside: avoid` per row).
   - `interleaved`: Original paragraph followed directly by styled translated callout block (ideal for Markdown/Notion/Confluence and narrow prints).
   - `translationFirstWithAppendix`: Clean translated reading version upfront with verbatim original appended for legal/audit traceability.
5. **Privacy-Safe Native macOS Delivery (`BilingualExportAiDeliveryService`)**:
   - Offscreen `WKWebView` with `WKContentRuleList` blocking remote `http(s)://` fetches by default.
   - One-click **Print (`NSPrintOperation`)**, **Export PDF (`NSSavePanel`)**, **Export Standalone HTML (`NSSavePanel`)**, **Export Markdown (`NSSavePanel`)**, and **Copy Bilingual Markdown (`NSPasteboard`)**.
   - Configurable toggles: include executive abstract, include glossary footnotes, include metadata header, strip sensitive routing/email metadata.

## Architecture & File Plan
- `apple/Sources/PlumeReaderKit/BilingualExportAiModels.swift`: Pure value types (`BilingualExportLayout`, `BilingualExportOptions`, `BilingualExportParagraph`, `BilingualExportGlossaryTerm`, `BilingualExportFactIssue`, `BilingualExportDocument`).
- `apple/Sources/PlumeReaderKit/BilingualExportAiEngine.swift`: Paragraph segmentation, AI prompt builder + resilient JSON/fallback parser, deterministic Fact-Guard engine, publication HTML/CSS & Markdown renderers, and `--demo` bilingual generator.
- `apple/Sources/PlumeReaderKit/BilingualExportAiL10n.swift`: Complete EN & ZH-Hans localization dictionary and format helpers.
- `apple/Sources/PlumeReaderUI/Views/BilingualExportAiDeliveryService.swift`: `@MainActor` offscreen `WKWebView` PDF/Print renderer & `NSSavePanel` / clipboard exporter (zero remote leaks, self-contained in `PlumeReaderUI`).
- `apple/Sources/PlumeReaderUI/Views/BilingualExportAiPreviewView.swift`: Live SwiftUI parallel preview canvas (supports all 3 layouts, inline translation edit popover/toggle, Fact-Guard banner, and glossary footnote table).
- `apple/Sources/PlumeReaderUI/Views/BilingualExportAiStudioSheetView.swift`: Main Atelier sheet with language picker, layout switcher, option toggles, AI regenerate/status header, embedded `BilingualExportAiPreviewView`, and print/PDF/HTML/Markdown/copy footer bar.
- `apple/Sources/PlumeApp/Views/MessageDetailView+BilingualExport.swift`: `BilingualExportCoordinator`, `BilingualExportSheetHostModifier`, and `openBilingualExportStudio(for:)`.
- `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift`, `MessageDetailView+Toolbar.swift`, `MessageDetailView+Header.swift`: Minimal surgical menu entry and sheet host modifier hook.

## Constraints & Hygiene
- Zero third-party Swift packages; no `@_exported import`; explicit imports (`import PlumeReaderKit`, `import PlumeReaderUI`, etc.).
- Every Swift file strictly ≤ 800 lines.
- Full EN + ZH-Hans localization parity and interactive `--demo` experience without live network dependency.
