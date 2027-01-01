# Compose Image Privacy Scrubber & Smart Resize

## Problem Statement

Plume Mail emphasizes local-first privacy, yet when users attach photos (`JPEG`, `PNG`, `HEIC`, `TIFF`, `WEBP`) to outbound emails, those images frequently carry sensitive EXIF/GPS/TIFF/IPTC/XMP metadata (GPS coordinates, camera serial numbers, software versions, capture timestamps) and bloated multi-megabyte dimensions. `ComposeAttachmentBudgetBarView` warns when total attachment size nears the 25 MiB limit (or 10 MiB strict provider advisory), but gives users no built-in way to strip metadata or downscale/compress images before sending.

## Goals

1. **Privacy by construction**: Inspect attached image metadata locally via Apple `ImageIO` / `CoreGraphics` (zero third-party dependencies) and deterministically strip GPS, EXIF, TIFF, IPTC, and XMP tags while preserving visual orientation.
2. **Smart size reduction**: Offer clean resize presets (`original`, `balanced1600`, `compact1024`, `small800`) and JPEG quality control so users stay comfortably under email provider attachment caps.
3. **Zero friction in Compose**: Surface a compact privacy/optimize badge directly inside `ComposeAttachmentBudgetBarView` (only when image attachments are present) plus per-image pill actions, supporting one-click single-image or batch "Scrub & Optimize All".
4. **Demo & offline testability**: Work identically on local uploaded files, in-memory data, and `--demo` mode (via a synthetic JPEG generator carrying real embedded EXIF/GPS metadata).

## Non-Goals

- No third-party Swift image packages.
- No edits to `ComposeWindowView+Toolbar.swift`, `ComposeDraftHistoryPopoverView.swift`, `AppStore.swift`, or `AppStore+Compose.swift` (currently 772 lines).
- No lossy conversion of non-image attachments (PDFs, archives, documents are ignored untouched).

## Design

### 1. Models (`apple/Sources/PlumeModels/ComposeImagePrivacyModels.swift`)
- `ImageCompressionPreset`: `original` (no resize), `balanced1600` (max edge 1600px, q=0.82), `compact1024` (max edge 1024px, q=0.76), `small800` (max edge 800px, q=0.70).
- `ImagePrivacyOptions`: `stripGps: Bool = true`, `stripExifAndDevice: Bool = true`, `preset: ImageCompressionPreset = .balanced1600`, `jpegQuality: Double = 0.82`.
- `ImagePrivacyMetadataSummary`: `isSupportedImage: Bool`, `formatIdentifier: String`, `pixelWidth: Int`, `pixelHeight: Int`, `byteSize: Int`, `hasGps: Bool`, `gpsSummary: String?` (rounded display like `37.77°, -122.42°`), `cameraModel: String?`, `captureTimestamp: String?`, `sensitiveTagCount: Int`, `isAlreadyCleaned: Bool`.
- `ImageOptimizationResult`: `data: Data`, `filename: String`, `contentType: String`, `before: ImagePrivacyMetadataSummary`, `after: ImagePrivacyMetadataSummary`, `savedBytes: Int`, `removedSensitiveTagCount: Int`.
- `ImagePrivacyHelper`: `isImageAttachment(_ attachment: ComposeAttachment) -> Bool` (matches MIME prefix `image/` or extensions `jpg`, `jpeg`, `png`, `heic`, `heif`, `tiff`, `tif`, `webp`).

### 2. Engine (`apple/Sources/PlumeModels/ComposeImagePrivacyEngine.swift`)
Pure Apple `ImageIO` + `CoreGraphics` + `UniformTypeIdentifiers` (macOS 15, zero external deps):
- `inspect(data: Data, filename: String) -> ImagePrivacyMetadataSummary` and `inspect(fileURL: URL) -> ImagePrivacyMetadataSummary` reading `CGImageSourceCopyPropertiesAtIndex` without decoding the full bitmap when inspecting.
- `scrubAndOptimize(data: Data, filename: String, contentType: String, options: ImagePrivacyOptions) -> ImageOptimizationResult?`:
  - Renders an oriented image via `CGImageSourceCreateThumbnailAtIndex` with `kCGImageSourceCreateThumbnailWithTransform: true` and `kCGImageSourceThumbnailMaxPixelSize` (when preset specifies a cap smaller than the original max edge), baking EXIF orientation directly into pixel data so stripped photos never rotate sideways.
  - Writes clean output via `CGImageDestinationCreateWithData` (JPEG for `jpeg`/`heic`/`heif`/`tiff` when compressing, PNG preserved for PNG with alpha) explicitly omitting `kCGImagePropertyGPSDictionary`, `kCGImagePropertyExifDictionary`, `kCGImagePropertyTIFFDictionary`, `kCGImagePropertyIPTCDictionary`, and XMP/MakerApple dictionaries (when stripped). When `stripGps && !stripExifAndDevice`, clones safe dictionaries with GPS removed.
  - Re-inspects the encoded output to verify `after.hasGps == false` and accurate `after.sensitiveTagCount` and `savedBytes`.
- `makeDemoImageWithGPS() -> Data`: deterministically generates a small valid JPEG (e.g., 1600×1200 gradient) with embedded sample GPS (`37.7749, -122.4194`), camera Make/Model, and `DateTimeOriginal` tags so `--demo` mode and unit tests exercise real `ImageIO` metadata parsing and stripping.

### 3. Localization (`apple/Sources/PlumeModels/ComposeImagePrivacyL10n.swift`)
100% EN / ZH-Hans parity dictionary covering badges, toggles, presets, tag labels, tooltips, progress, and success/error feedback.

### 4. AppStore Extension (`apple/Sources/PlumeApp/State/AppStore+ImagePrivacy.swift`)
- `@MainActor` extension methods on `AppStore` (no edits to `AppStore.swift` or `AppStore+Compose.swift`):
  - `imagePrivacySummary(for attachment: ComposeAttachment) -> ImagePrivacyMetadataSummary?` (reads local `attachment.path` if readable; in `--demo` preview synthesizes metadata from `makeDemoImageWithGPS()`).
  - `optimizeComposeAttachment(id: UUID, options: ImagePrivacyOptions) async -> ImageOptimizationResult?`: scrubs bytes off-main (`Task.detached`), uploads clean bytes via `client.uploadAttachment`, atomically replaces the matching `ComposeAttachment` entry in `composeState.attachments` (checking `composeState.sessionId` hasn't changed), and best-effort deletes the old `uploadId`.
  - `optimizeAllComposeImages(options: ImagePrivacyOptions) async -> (processed: Int, savedBytes: Int)`.
  - Uses a private session-scoped clean-state tracker inside the extension (e.g., `Set<UUID>` keyed by attachment id) so cleaned badges update immediately in both live and `--demo` preview modes.

### 5. SwiftUI Surface
- `ComposeImagePrivacyPopoverView.swift`: Atelier popover (width ~360px) displaying:
  - Per-image summary list or active single-image card (filename, dimensions, byte size, GPS leaked warning pill / camera / timestamp tags, or green "Clean" checkmark).
  - Controls: Toggle "Strip GPS Location" (default ON), Toggle "Strip EXIF & Camera Tags" (default ON), Segmented preset picker (`Original` / `1600px` / `1024px` / `800px`), JPEG quality slider (shown when resizing/compressing).
  - Primary button "Scrub & Optimize" (or "Scrub All Images (N)") showing live byte-savings confirmation after completion.
- `ComposeAttachmentBudgetBarView.swift` (minimal edit, ~35 lines, 528 → ~565 lines):
  - When `activeList` contains at least one supported image attachment, display a compact capsule trigger button (`shield.lefthalf.filled` / green `checkmark.shield.fill` when all cleaned, warning dot when GPS detected) in the header row opening `ComposeImagePrivacyPopoverView`.
  - Respect `@Environment(\.accessibilityReduceMotion)` and `PlumeMotion.snappy`.

### 6. Testing (`apple/Tests/PlumeModelsTests/ComposeImagePrivacyTests.swift`)
- Detect GPS/camera/timestamp tags on `makeDemoImageWithGPS()`.
- Strip GPS only vs strip all EXIF/GPS/TIFF and assert `after.hasGps == false`, `after.cameraModel == nil`, `after.captureTimestamp == nil`, `after.sensitiveTagCount == 0`.
- Verify resize preset downscales largest edge to `<= 1024` / `<= 800` and preserves aspect ratio & reduces byte size.
- Verify PNG transparency preservation when optimizing PNG input.
- Verify non-image bytes safely return `nil` without crashing.
- Verify 100% EN / ZH-Hans key parity in `ComposeImagePrivacyL10n`.
