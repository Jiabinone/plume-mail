# Ticket `ai-image-exif-privacy-bilingual-auditor-studio-01`

## Objective
Implement the **Image EXIF & Visual Privacy AI Bilingual Auditor, Geolocation Risk Narrator & Safe-Share Clearance Studio** across `PlumeAttachmentsKit` and `PlumeAttachmentsUI`, upgrading `ImageMetadataInspectorSheetView` with zero-pixel-leak AI risk auditing, foreign IPTC/XMP bilingual translation, 1-click AI-recommended scrub presets, and a cross-language safe-share clearance notice studio.

## Strict Fast-Dev Constraints
- **ZERO-COMPILE FAST DEV MODE**: Do **NOT** write unit tests, do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Compilation, file-line checks, and visual/AI verification are consolidated into the scheduled acceptance round.
- **File size redline**: Keep every Swift production file **≤ 800 lines** (`ImageMetadataInspectorSheetView.swift` is currently 660 lines — keep net edits to ≤ 35 lines and place all AI logic in `ImageMetadataInspectorSheetView+AiAuditor.swift` and the new sibling files).
- **Zero third-party Swift packages**, pure SwiftUI + Foundation/AppKit, Swift 6 `Sendable` cleanliness, explicit imports only.
- **Zero-pixel-leak privacy rule**: NEVER send raw image bytes or base64 image data to AI RPCs — transmit ONLY structured EXIF/GPS/IPTC/XMP metadata text from `ImageMetadataInspectionReport`.
- **Never commit real API keys** or leave stub buttons.
- **100% EN / ZH-Hans localization parity** across all keys in `ImageExifAiAuditorL10n.swift`.

## Owned Paths (Strictly Stay Within These Files)
- Create `apple/Sources/PlumeAttachmentsKit/ImageExifAiAuditorModels.swift`
- Create `apple/Sources/PlumeAttachmentsKit/ImageExifAiAuditorEngine.swift`
- Create `apple/Sources/PlumeAttachmentsKit/ImageExifAiAuditorL10n.swift`
- Create `apple/Sources/PlumeAttachmentsUI/Views/ImageExifAiAuditorDrawerView.swift`
- Create `apple/Sources/PlumeAttachmentsUI/Views/ImageExifAiClearanceSheetView.swift`
- Create `apple/Sources/PlumeAttachmentsUI/Views/ImageMetadataInspectorSheetView+AiAuditor.swift`
- Edit `apple/Sources/PlumeAttachmentsUI/Views/ImageMetadataInspectorSheetView.swift`
- Spec & ticket docs (pre-populated by coordinator):
  - `docs/specs/ai-image-exif-privacy-bilingual-auditor-studio.md`
  - `docs/tickets/ai-image-exif-privacy-bilingual-auditor-studio/01-ai-image-exif-privacy-bilingual-auditor-studio.md`

## Implementation Checklist
1. **`PlumeAttachmentsKit` Models (`ImageExifAiAuditorModels.swift`)**:
   - Define `public` `Sendable`, `Codable`, `Equatable` types: `ImageExifAiDrawerTab`, `ImageExifPrivacyVerdict`, `ImageExifLeakVectorKind`, `ImageExifRiskSeverity`, `ImageExifLeakFinding`, `ImageExifRecommendedPreset` (mapping directly onto `ImageMetadataScrubOptions`), `ImageExifAiAuditReport`, `ImageExifBilingualTagItem`, `ImageExifBilingualTagResult`, `ImageExifClearanceAudience`, `ImageExifClearanceDraft`.
   - Reuse `TranslationTargetLanguage` from `PlumeModels` and `ImageMetadataInspectionReport` / `ImageMetadataScrubOptions` / `ImageMetadataScrubResult` from `PlumeAttachmentsKit`.
2. **`PlumeAttachmentsKit` Engine (`ImageExifAiAuditorEngine.swift`)**:
   - Implement FNV-1a 64-bit fingerprinting over `ImageMetadataInspectionReport` (+ optional `ImageMetadataScrubResult`) and 6-hour `CacheEnvelope` JSON codecs (`image_exif_ai_audit:<fp>:<lang>`, `image_exif_ai_tags:<fp>:<lang>:<glossaryFp>`).
   - Implement metadata-only prompt builders & resilient parsers for:
     - Privacy risk audit (GPS geolocation exposure, camera/lens fingerprint, editing software trail, IPTC/XMP copyright/caption text, capture time/timezone correlation) + recommended `ImageMetadataScrubOptions` preset.
     - `[SEG N]` batch bilingual translation of human-readable IPTC/XMP/EXIF descriptive entries (preserving active `TranslationGlossaryStore` terms).
     - Audience-tailored cross-language clearance notice (`externalClient`, `legalCompliance`, `pressMedia`, `internalTeam`) + live back-translation verification + Fact Guard (verifies filename, GPS-scrubbed status, and removed tag count are not distorted).
   - Provide rich deterministic EN/ZH demo/offline synthesis (especially tuned for the built-in `SF-Bridge-Site-Photo.jpg` demo photo and generic EXIF reports).
   - Add Markdown clearance certificate renderer (`renderClearanceMarkdown`).
3. **`PlumeAttachmentsKit` Localization (`ImageExifAiAuditorL10n.swift`)**:
   - Provide `public enum ImageExifAiAuditorL10n` with `string(_:localeCode:)` and `format(_:localeCode:_:)`, ensuring 100% EN / ZH-Hans key parity.
4. **`PlumeAttachmentsUI` Views**:
   - **`ImageExifAiAuditorDrawerView.swift`**: Trailing Atelier drawer (320pt wide) with two tabs (`Privacy Audit` / `Bilingual Tags`), target language selector, verdict badge, leak vector cards, 1-click **Apply AI Scrub Preset** + **Undo**, side-by-side Original/Translated tag cards with per-card copy, and **Clearance Notice Studio** launcher button.
   - **`ImageExifAiClearanceSheetView.swift`**: 680×520 Atelier sheet with audience pills, target language selector, AI generation + back-translation verification card, Fact-Guard badge, Copy Clearance Markdown, Copy Notice, and Open in Compose (`store.prepareNewCompose(...)` + `openWindow(id: "compose")`).
   - **`ImageMetadataInspectorSheetView+AiAuditor.swift` & `ImageMetadataInspectorSheetView.swift`**:
     - Mirror `PdfPrivacyInspectorSheetView+AiAuditor.swift`: add `aiAuditorToggleButton` to `headerBar`, expand sheet width smoothly (`760` → `1080`) when `showAiDrawer` is active, mount `aiAuditorDrawerPane(report)` beside `tabBody(report)`, and present `ImageExifAiClearanceSheetView`.
     - Wire SQLite KV caching via `store.client.getTranslationCache`/`setTranslationCache`, real AI calls via `store.client.aiTranslateText` (with `TranslationGlossaryStore`), and graceful `--demo` / offline fallback.

## Done Definition
- All 7 Swift files are clean, Swift 6 `Sendable`-safe, and each ≤ 800 lines.
- No raw image pixels are ever transmitted in AI payloads.
- Every UI button is functionally wired, supports Light/Dark palettes via `plumePalette`, respects `accessibilityReduceMotion`, and renders richly in `--demo` for both `en` and `zh-Hans`.
