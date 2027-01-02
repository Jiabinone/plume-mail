# Image EXIF & Visual Privacy AI Bilingual Auditor, Geolocation Risk Narrator & Safe-Share Clearance Studio

## 1. Problem & Opportunity
Plume Mail's `ImageMetadataInspectorSheetView` (`PlumeAttachmentsUI`) inspects raw EXIF, GPS, IPTC, and XMP tags on image attachments (and ships with a built-in demo photo `SF-Bridge-Site-Photo.jpg` containing rich GPS/camera/author metadata) and offers local lossless stripping. However:
- Raw EXIF/XMP tag dumps (`GPSLatitude`, `LensModel`, `CreatorTool`, `XMP:HistorySoftwareAgent`, foreign-language `IPTC:Caption-Abstract` / `CopyrightNotice` / `By-line`) are cryptic for everyday and cross-border users.
- Users struggle to tell **what real-world privacy/OPSEC exposure** a photo carries (e.g., exact home/site coordinates, device serial/lens fingerprint, internal Photoshop/Lightroom edit history, timezone correlation, or sensitive foreign-language IPTC credits/captions) and **which scrub checkboxes** to toggle before forwarding to clients, press, or legal counsel.
- When forwarding a scrubbed photo to an overseas partner or compliance officer, users often need a concise bilingual privacy clearance note confirming what metadata was removed and preserving non-sensitive attribution.

## 2. Goals & Non-Goals
### Goals
1. **Zero-Pixel-Leak AI Privacy Auditor Drawer (`ImageExifAiAuditorDrawerView`)**:
   - Sends **only structured metadata summaries** (never raw image pixels) through Plume's daemon AI endpoint (`store.client.aiTranslateText` with active `TranslationGlossaryStore` entries) and caches results in SQLite KV (`image_exif_ai_audit:<fp>:<lang>`, 6-hour TTL) via `store.client.getTranslationCache`/`setTranslationCache`.
   - Produces a human-readable bilingual privacy verdict (**Clear to Share**, **Scrub Before External Share**, **High-Risk Hold**), 0–100 risk score, structured leak-vector cards (GPS/Geolocation, Device/Lens Fingerprint, Editing Software Trail, Foreign IPTC/XMP Text, Capture Timestamp/Timezone), and an **AI Recommended `ImageMetadataScrubOptions` Preset** with 1-click **Apply AI Scrub Preset** + **Undo** directly updating `scrubOptions`.
2. **Foreign IPTC / XMP Bilingual Metadata Translator**:
   - Automatically detects and translates non-native IPTC/XMP descriptive tags (`Caption`, `Headline`, `Copyright`, `Credit`, `Keywords`, `UserComment`, `Creator`) side-by-side (`[SEG N]` batch translation with glossary preservation) so users never accidentally forward an embarrassing or confidential foreign-language photo caption or copyright note.
3. **Cross-Language Safe-Share Clearance & Cover-Note Studio (`ImageExifAiClearanceSheetView`)**:
   - Generates a tailored cover note or compliance clearance memo in the recipient's language (`TranslationTargetLanguage`: `zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`) for 4 audiences (`External Client`, `Legal & Compliance`, `Press & Media`, `Internal Team`).
   - Includes live **Back-Translation Verification** in the user's UI language and a **Fact Guard** verifying filename, dimensions, GPS-removed status, and exact removed tag count are accurately reported without hallucinated claims.
   - Offers 1-click **Copy Markdown Clearance Report**, **Copy Notice**, and **Scrub & Open Clean Draft in Compose**.
4. **Seamless Integration & `--demo` Excellence**:
   - Mirrors the proven Atelier pattern of `PdfPrivacyInspectorSheetView+AiAuditor.swift`: header toggle button (`AI 隐私鉴证 / AI Privacy Audit`) opens a clean collapsible right-hand drawer (expanding sheet width smoothly when open) without crowding existing Metadata / Scrub tabs.
   - Full EN / ZH-Hans parity and high-craft deterministic `--demo` synthesis on `SF-Bridge-Site-Photo.jpg` and real attachments.

### Non-Goals
- Uploading raw image bytes to remote AI endpoints (strictly metadata-only text payload for maximum privacy).
- Modifying `ImageMetadataInspectorEngine.swift` core scrubbing logic or Rust daemon RPC schemas.

## 3. Architecture & Data Flow
### 3.1 `PlumeAttachmentsKit` (Pure Swift `Sendable` Engine & Models)
- `ImageExifAiAuditorModels.swift`:
  - `ImageExifAiDrawerTab`: `audit`, `bilingualTags`
  - `ImageExifPrivacyVerdict`: `clearToShare`, `scrubBeforeExternalShare`, `highRiskHold`
  - `ImageExifLeakVectorKind`: `geolocationGps`, `deviceFingerprint`, `editingTrail`, `iptcXmpText`, `timestampTimezone`
  - `ImageExifLeakFinding`: `id`, `kind`, `severity` (`low`/`medium`/`high`), `title`, `explanation`, `evidenceKeys: [String]`
  - `ImageExifRecommendedPreset`: `stripGps`, `stripCameraAndLens`, `stripCaptureTimeAndSoftware`, `stripIptcAndXmp`, `rationale`, `toScrubOptions() -> ImageMetadataScrubOptions`
  - `ImageExifAiAuditReport`: `filename`, `targetLanguage`, `verdict`, `riskScore`, `executiveSummary`, `findings`, `recommendedPreset`, `fromCache`, `usedFallback`, `latencyMs`
  - `ImageExifBilingualTagItem`: `id`, `rawKey`, `label`, `category`, `originalValue`, `translatedValue`, `isSensitive`
  - `ImageExifBilingualTagResult`: `targetLanguage`, `items`, `fromCache`, `usedFallback`
  - `ImageExifClearanceAudience`: `externalClient`, `legalCompliance`, `pressMedia`, `internalTeam`
  - `ImageExifClearanceDraft`: `audience`, `targetLanguage`, `subject`, `body`, `backTranslation`, `factGuardWarnings`
- `ImageExifAiAuditorEngine.swift`:
  - FNV-1a 64-bit fingerprinting over `ImageMetadataInspectionReport` (+ optional `ImageMetadataScrubResult`) & 6-hour `CacheEnvelope` codecs (`image_exif_ai_audit:<fp>:<lang>`, `image_exif_ai_tags:<fp>:<lang>:<glossaryFp>`).
  - Privacy-safe metadata serializer (strips/redacts exact sub-meter GPS digits optionally or labels coordinate precision risk cleanly; never touches image bytes).
  - Structured AI prompt builder & fault-tolerant parser for audit findings, `[SEG N]` IPTC/XMP bilingual tag translation, and audience-tuned cross-language clearance memos + back-translation + Fact Guard.
  - Deterministic local heuristic & `--demo` fallback synthesizing rich EN/ZH results for `SF-Bridge-Site-Photo.jpg` and any real JPEG/PNG/HEIC attachment.
- `ImageExifAiAuditorL10n.swift`:
  - Complete EN and ZH-Hans lookup tables with 100% key parity.

### 3.2 `PlumeAttachmentsUI` (Native SwiftUI Atelier Views)
- `ImageMetadataInspectorSheetView.swift`: Minimal surgical hooks (~25 lines) adding `@State` properties for the AI drawer & clearance sheet, header `aiAuditorToggleButton`, optional trailing `aiAuditorDrawerPane(report)`, and `.sheet(isPresented: $showAiClearanceSheet)`. Keeps `ImageMetadataInspectorSheetView.swift` ≤ 700 lines.
- `ImageMetadataInspectorSheetView+AiAuditor.swift`: Extension implementing header button, drawer mounting, SQLite KV cache lookup/write, `store.client.aiTranslateText` calls with `TranslationGlossaryStore`, apply/undo `ImageMetadataScrubOptions` preset, Markdown clearance copy, and Compose handoff.
- `ImageExifAiAuditorDrawerView.swift`: Two-tab Atelier trailing drawer (`Privacy Audit` / `Bilingual Tags`) with target language switcher, Risk Verdict badge, Leak Vector cards, 1-click **Apply AI Scrub Preset** + **Undo**, side-by-side Original/Translated IPTC/XMP cards, and **Open Clearance Notice Studio** button.
- `ImageExifAiClearanceSheetView.swift`: Dedicated 680×520 Atelier sheet for generating cross-language safe-share cover notes / compliance clearance certificates with audience chips, language picker, live back-translation card, Fact-Guard indicator, Copy Markdown, Copy Notice, and Open in Compose.

## 4. Verification Plan (Deferred to Acceptance Round)
- Visual QA target: `--demo --view unified_inbox --lang zh-Hans` and `--lang en` → open image attachment EXIF inspector (`ImageMetadataInspectorSheetView`), toggle `AI 隐私鉴证 / AI Privacy Audit` drawer, inspect Bilingual Tags tab, apply recommended scrub preset, and open Clearance Notice Studio.
- Real AI verification: run audit & IPTC bilingual translation against live Responses API endpoint and verify SQLite KV cache hit and Fact Guard accuracy.
