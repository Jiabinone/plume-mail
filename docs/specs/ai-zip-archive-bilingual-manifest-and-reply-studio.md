# ZIP Archive AI Bilingual Manifest, Deliverable Audit & Cross-Language Reply Studio

## 1. Background & Problem
Cross-border teams routinely receive `.zip` archives (`Q4_Vendor_Package.zip`, `契約書一式_2026.zip`, `Release_Deliverables_v3.zip`) bundling dozens of nested files with foreign filenames, mixed contracts/spreadsheets/scripts, and occasional security red flags (double-extension lures, encrypted entries, nested archives, executables, or path traversal).

`ZipArchiveInspectorSheetView` currently inspects the Central Directory safely in memory and flags heuristic threats, but lacks AI understanding and bilingual translation:
- Users inspecting an archive with Japanese, German, Chinese, or English filenames cannot see translated paths/filenames inline while keeping directory structure and file extensions intact.
- Users cannot quickly understand what deliverables the archive actually contains, how they map to the parent email's subject/context, or whether flagged security findings warrant rejecting the package vs. selectively extracting safe files.
- Replying to the sender to confirm receipt, request missing files, or reject a dangerous executable requires leaving the inspector and manually copying exact filenames, risking typos or mistranslations.

## 2. Goals & Non-Goals
### Goals
1. **Glossary-Aware Bilingual Entry & Folder-Path Translation**:
   - Batch-translate ZIP entry display names / path segments via `store.client.aiTranslateText` using `[SEG N]` markers and `TranslationGlossaryStore.shared.enabledEntries`.
   - Preserve exact file extensions (`.pdf`, `.xlsx`, `.docx`, `.sh`, `.exe`), version tags (`v2.3`, `2026Q4`), and path delimiters (`/`).
   - Render an inline translated subtitle directly under each entry row in `ZipArchiveInspectorSheetView` (toggleable **Original** / **Bilingual**), plus **Copy Bilingual Manifest Markdown**.
   - Cache in SQLite via `translation.cache_get` / `translation.cache_set` (`zip_ai_trans:<fnv1a>:<lang>:<glossaryFp>`, 24h TTL).
2. **Collapsible AI Manifest Intelligence & Deliverable Audit Drawer**:
   - Smoothly expand `ZipArchiveInspectorSheetView` (`760 → 1060` width) with a trailing AI Manifest drawer toggled from the header bar.
   - Cross-reference the ZIP entry tree, sizes, compression ratios, and `ZipRiskKind` findings against the parent email context (`item.subject`, `item.senderName`, `item.senderEmail`, and matching snippet from `store.messages`) using `store.client.aiDraftReply(messageId: item.messageId, ...)` (Responses API compatible, cached under `zip_ai_brief:<fnv1a>:<lang>`).
   - Structured JSON audit includes:
     - **Bilingual Executive Package Summary** & Package Archetype (e.g., *Vendor Deliverables*, *Legal/Contract Bundle*, *Financial Close Pack*, *Technical Release*, *Suspicious / Mixed Archive*)
     - **Extraction Verdict Guidance** (*Safe to Extract All*, *Extract Safe Files Only*, *Quarantine / Reject Archive*) with plain-language bilingual rationale
     - **Deliverable Category Rollup** (grouped counts & purposes: Contracts/Docs, Financials/Data, Code/Scripts, Media/Assets, Archives/Other)
     - **Forensic Risk Explanations & Completeness Checks**: plain-language explanation of every flagged entry (clicking selects that entry in the main list!) + suspected missing or mismatched deliverables, each with selectable checkboxes for cross-language follow-up.
3. **Cross-Language Archive Receipt, Missing-Files & Security Rejection Reply Studio**:
   - Modal sheet (`ZipArchiveAiReplySheetView`) supporting 4 intents:
     - *Confirm Receipt & Manifest Summary*
     - *Request Missing / Incomplete Deliverables*
     - *Flag Unsafe File & Request Clean Re-Upload*
     - *Ask Filename / Version Clarification*
   - Supports 3 tones (*Diplomatic*, *Direct*, *Compliance-Strict*) and auto-detected or selectable target language (`TranslationTargetLanguage`).
   - Generates target-language reply + live **Back-Translation** in the user's UI language + **Manifest Fact Guard** verifying that the archive name, entry counts, and selected/flagged filenames appear verbatim without hallucination, plus one-click **Open in Compose** handoff.
4. **100% `--demo` Offline Fidelity & EN/ZH-Hans Parity**:
   - Works completely offline in `--demo` mode with realistic EN & ZH-Hans bilingual filename translations, manifest briefs, security explanations, and reply drafts matched to `ZipArchiveInspectorEngine.makeDemoArchive()`.

### Non-Goals
- No changes to Rust daemon RPCs, ZIP binary decompression/extraction safety logic, or `PlumeApp` host views (`ZipArchiveInspectorSheetView` already receives `item: IndexedAttachmentItem` and `store: AppStore`).

## 3. Architecture & File Layout
- **Pure Domain Logic (`PlumeAttachmentsKit`)**:
  - `ZipArchiveAiModels.swift`: `ZipAiDrawerTab`, `ZipAiExtractionGuidance`, `ZipAiCategoryRollup`, `ZipAiFindingInsight`, `ZipAiDeliverableCheck`, `ZipAiManifestBrief`, `ZipAiFilenameTranslation`, `ZipAiReplyIntent`, `ZipAiReplyTone`, `ZipAiFactGuardResult`, `ZipAiReplyDraft`.
  - `ZipArchiveAiEngine.swift`:
    - FNV-1a 64-bit fingerprint over `report.filename` + sorted entry paths/sizes/crc32/findings for SQLite cache keys (`zip_ai_trans:...`, `zip_ai_brief:...`, 24h TTL).
    - Entry path tokenizer that extracts human-readable path stems while shielding extensions & version codes, builds `[SEG N]` batch translation payload (capped at 80 entries), applies `TranslationGlossaryEntry` rules, and parses responses tolerantly.
    - Compact manifest digest builder + parent email context builder + Responses API JSON prompts & resilient fence/prose parser for `ZipAiManifestBrief` and `ZipAiReplyDraft`.
    - `verifyManifestFactGuard(draftText:archiveFilename:selectedEntryPaths:totalEntryCount:)`: verifies exact archive name and cited entry filenames appear accurately.
    - `exportBilingualManifestMarkdown(report:translation:brief:localeCode:)`.
    - Deterministic local heuristic fallback (`heuristicBrief`) + rich `--demo` offline fixtures in EN & ZH-Hans.
  - `ZipArchiveAiL10n.swift`: Complete EN & ZH-Hans localization table (100% key parity).
- **Native SwiftUI Layer (`PlumeAttachmentsUI`)**:
  - `ZipArchiveInspectorSheetView.swift`: Add minimal `@State` hooks, header AI Manifest toggle button, inline bilingual translated subtitle in `entryRow(_:)`, trailing drawer mount (`width: showAiDrawer ? 1060 : 760`), and `.sheet(isPresented: $showAiReplySheet)`. Keep strictly `<= 720` lines.
  - `ZipArchiveInspectorSheetView+AiManifest.swift`: All AI orchestration (`runAiManifestBrief`, `runAiFilenameTranslation`, cache read/write skipping demo entries, bilingual Markdown copy, entry selection sync, task cancellation, Settings → AI deep-link).
  - `ZipArchiveAiManifestDrawerView.swift`: 310pt trailing Atelier drawer with **Audit** & **Bilingual Tree** tabs, target language picker, cache/demo pill + Refresh button, extraction guidance banner, category chips, clickable forensic risk & deliverable check cards with selection toggles, Copy Bilingual Manifest action, and bottom **Draft Cross-Language Reply** CTA.
  - `ZipArchiveAiReplySheetView.swift`: 760×560 modal sheet with selected entries/risks chips, intent/tone/language selectors, editable target-language Subject & Body, live Back-Translation verification pane, Manifest Fact Guard strip, Copy & **Open in Compose** handoff.

## 4. Visual & Interaction Polish
- Follows Plume Mail Atelier palette (`accentAi`, `accentAiSoft`, `accentDanger`, `accentWarning`, `accentSuccess`), `PlumeMetrics`, `PlumeTypography`, and `PlumeMotion.snappy` respecting `accessibilityReduceMotion`.
- Zero overlap with any `PlumeApp`, `PlumeReader*`, `PlumeCompose*`, `PlumePrivacy*`, `PlumeProductivity*`, or `PlumeTriage*` files.
