# Spec: Incoming Image EXIF / GPS / Device Metadata Inspector & Scrubber (`image-exif-metadata-inspector`)

## 1. Problem Statement
Plume Mail already provides outbound compose image scrubbing (`compose-image-privacy-scrubber-01`), incoming PDF metadata inspection (`pdf-metadata-scrubber-and-inspector-01`), and incoming ZIP safe contents inspection (`zip-archive-safe-inspector-01`). The missing sibling in `AttachmentsHubView+Detail.swift` is an **incoming image metadata inspector & privacy scrubber**: when users receive `.jpg`, `.png`, `.heic`, `.tiff`, or `.webp` attachments (receipts, whiteboard photos, document scans, personal photos), they cannot inspect embedded GPS coordinates, camera make/model/lens, serial numbers, software/editor tags, IPTC/XMP metadata, or export a verified clean copy before sharing or archiving.

## 2. Solution
Add a zero-dependency, pure-Apple-`ImageIO`/`CoreGraphics` **Image Metadata Inspector & Privacy Scrubber** mounted cleanly inside `AttachmentsHubView+Detail.swift` alongside the existing PDF Privacy Inspector and ZIP Safe Inspector sheets.

1. **Models (`ImageMetadataInspectorModels.swift`)**:
   - `ImageMetadataCategory`: `.locationGps`, `.cameraLens`, `.captureSoftware`, `.iptcXmp`, `.technicalColor`.
   - `ImageMetadataRiskLevel`: `.clean`, `.caution`, `.high` (`high` when GPS coordinates or body/lens serial number present; `caution` when camera model, timestamps, software/editor, author/copyright, or IPTC/XMP tags present; `clean` otherwise).
   - `ImageMetadataEntry`: `id`, `category`, `key`, `rawKey`, `value`, `isSensitive`, `isRemovedBy(options:)`.
   - `ImageMetadataInspectionReport`: `filename`, `formatIdentifier`, `pixelWidth`, `pixelHeight`, `byteSize`, `hasAlpha`, `orientation`, `gpsDecimalSummary`, `riskLevel`, `entries`, `sensitiveCount`, `xmpTagCount`, `isDemoSample`.
   - `ImageMetadataScrubOptions`: `stripGps: Bool = true`, `stripCameraAndSerial: Bool = true`, `stripTimestamps: Bool = true`, `stripIptcAndXmp: Bool = true`, `preserveOrientation: Bool = true`, `outputQuality: Double = 0.92`.
   - `ImageMetadataScrubResult`: `data: Data`, `suggestedFilename: String`, `contentType: String`, `before: ImageMetadataInspectionReport`, `after: ImageMetadataInspectionReport`, `removedTagCount: Int`, `savedBytes: Int`.
2. **Engine (`ImageMetadataInspectorEngine.swift`)**:
   - `isImageAttachment(filename:contentType:) -> Bool` (matches `image/` MIME prefix or `.jpg`, `.jpeg`, `.png`, `.heic`, `.heif`, `.tif`, `.tiff`, `.webp`, `.gif`).
   - `inspect(data:filename:isDemoSample:) -> ImageMetadataInspectionReport?`: reads `CGImageSourceCopyPropertiesAtIndex` + `CGImageSourceCopyMetadataAtIndex` (XMP namespace inspection) without decoding the full bitmap when inspecting. Formats decimal GPS coordinates (with N/S/E/W sign handling), altitude, camera make/model/lens/serial, exposure/ISO/focal length, original/digitized/modified timestamps, software/artist/copyright, IPTC creator/keywords/city/country, and color space/DPI/bit depth/dimensions.
   - `scrub(data:filename:contentType:options:) -> ImageMetadataScrubResult?`:
     - Uses `CGImageSourceCreateThumbnailAtIndex` with `kCGImageSourceCreateThumbnailWithTransform: true` when `preserveOrientation` is enabled and orientation != 1 (or strips metadata dictionary selectively when keeping non-stripped categories), ensuring scrubbed photos never rotate sideways.
     - Preserves PNG format and alpha transparency for PNG inputs; outputs JPEG/HEIC/TIFF/PNG via `CGImageDestinationCreateWithData`.
     - Explicitly removes targeted dictionaries/keys (`kCGImagePropertyGPSDictionary`, camera/serial keys in EXIF/TIFF, timestamp keys, IPTC/MakerApple/XMP metadata).
     - Re-inspects output bytes to compute exact verified `after`, `removedTagCount`, and `savedBytes`.
   - `renderMarkdownReport(_ report: ImageMetadataInspectionReport, localeCode: String) -> String`: concise copyable Markdown audit summary.
   - `makeDemoPhotoWithMetadata() -> Data`: self-contained JPEG generator embedding realistic GPS (`37.7749° N, 122.4194° W`, altitude `16.4m`), camera (`Apple` / `iPhone 16 Pro`), lens, `BodySerialNumber`, `Software`, `DateTimeOriginal`, and `Artist`/`Copyright` tags for `--demo` showcase and unit tests (does NOT modify `ComposeImagePrivacyEngine.swift`).
3. **Localization (`ImageMetadataInspectorL10n.swift`)**: 100% EN / ZH-Hans parity for all labels, categories, risk verdicts, scrub toggles, tooltips, feedback, and Markdown export headers.
4. **Atelier Inspector Sheet (`ImageMetadataInspectorSheetView.swift`, 760×560)**:
   - Safety verdict banner (`high` red / `caution` amber / `clean` green) + demo sample badge when showing the enriched sample photo.
   - Header bar with thumbnail preview, KPI pills (Dimensions / File Size / Format / Sensitive Tags / GPS), and segmented switcher (**Metadata** / **Scrub & Export**).
   - **Metadata** tab: search bar + category filter chips (All / Sensitive / GPS / Camera / Time & Software / IPTC & XMP / Technical), categorized key-value rows with one-click copy, and **Copy Audit Report (Markdown)**.
   - **Scrub & Export** tab: granular scrub toggles with live projected removal count badge, JPEG quality slider (when lossy), before→after summary comparison, **Save Clean Copy…** (`NSSavePanel`), and **Copy Clean Image** feedback.
   - In `--demo`, clicking **Inspect Metadata** on `Plume-Icon-Preview.png` opens the real attachment metadata and offers a one-click **Load GPS Sample Photo** toggle (or defaults to `makeDemoPhotoWithMetadata()` if attachment bytes cannot be fetched offline) so reviewers immediately inspect real GPS/EXIF tags and scrubbing verification.
5. **Minimal Host Wiring (`AttachmentsHubView+Detail.swift`)**:
   - Currently 680 lines; add `@State private var imageMetadataTarget: IndexedAttachmentItem?`, conditional **Inspect Metadata** pill button (matching the existing `Inspect Archive` / `PDF Privacy` buttons), and `.sheet(item: $imageMetadataTarget)` (~24 lines → ~704 lines total, well under 800).

## 3. Non-Goals
- Zero third-party Swift packages; zero Rust changes; do not edit `ComposeImagePrivacyEngine.swift`.
- No destructive overwriting of server/cached email attachments (scrubbing always saves a new clean copy via `NSSavePanel`).
- No EXIF editing/spoofing (inspection and privacy stripping only).

## 4. Verification
- `apple/Tests/PlumeModelsTests/ImageMetadataInspectorTests.swift` covering:
  - `isImageAttachment` MIME/extension detection (accepts jpg/png/heic/webp/tiff; rejects pdf/zip/txt).
  - Real `ImageIO` parsing of `makeDemoPhotoWithMetadata()` (detects GPS coords, altitude, camera make/model, serial, timestamp, software, `riskLevel == .high`).
  - Selective scrub (GPS only keeps camera tags; full scrub removes GPS + camera + serial + timestamps + IPTC/XMP and drops `riskLevel` to `.clean`).
  - Output re-inspection verification (`after.gpsDecimalSummary == nil`, `after.sensitiveCount == 0`).
  - PNG transparency/format preservation.
  - Non-image/corrupt bytes safely return `nil` without crashing.
  - Markdown report generation & 100% EN/ZH-Hans L10n key/placeholder parity.
- `bash scripts/check-file-lines.sh`, `swift test --package-path apple --disable-xctest --filter ImageMetadataInspectorTests`, and `swift build --package-path apple --disable-index-store` succeed.
