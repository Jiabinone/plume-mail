# Ticket: image-exif-metadata-inspector-01

**Spec**: [image-exif-metadata-inspector.md](../../specs/image-exif-metadata-inspector.md)
**Complexity**: `standard`
**Touches UI**: `true` (`--view unified_inbox`)

## Owned Paths
- `apple/Sources/PlumeModels/ImageMetadataInspectorModels.swift` (new)
- `apple/Sources/PlumeModels/ImageMetadataInspectorEngine.swift` (new)
- `apple/Sources/PlumeModels/ImageMetadataInspectorL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ImageMetadataInspectorSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AttachmentsHubView+Detail.swift` (edit — +~24 lines, 680 → ~704 lines)
- `apple/Tests/PlumeModelsTests/ImageMetadataInspectorTests.swift` (new)

## Acceptance Criteria
1. Implement pure-Apple `ImageIO` / `CoreGraphics` models and engine in `PlumeModels` with zero third-party deps and zero edits to `ComposeImagePrivacyEngine.swift`.
2. Accurately extract GPS coordinates (decimal + sign handling + altitude), camera make/model/lens/serial, timestamps, software/artist/copyright, IPTC/XMP tags, and technical/color metadata.
3. Compute `ImageMetadataRiskLevel` (`clean` / `caution` / `high`) and support independent scrub toggles (GPS, camera/serial, timestamps, IPTC/XMP, preserve visual orientation) with verified post-scrub re-inspection.
4. Preserve PNG format/alpha when scrubbing PNG images; handle corrupt/non-image data safely without crashing.
5. Include self-contained `makeDemoPhotoWithMetadata()` JPEG generator for `--demo` showcase and unit tests.
6. Implement `ImageMetadataInspectorSheetView` (760×560) using Plume Atelier design tokens with Metadata search/filter tab, Scrub & Export tab, thumbnail preview, KPI pills, Markdown audit copy, and `NSSavePanel` **Save Clean Copy…**.
7. Mount **Inspect Metadata** button + `.sheet(item: $imageMetadataTarget)` in `AttachmentsHubView+Detail.swift` keeping it well under 800 lines.
8. Guarantee 100% EN / ZH-Hans parity in `ImageMetadataInspectorL10n.swift`.
9. Verify `bash scripts/check-file-lines.sh`, `swift test --package-path apple --disable-xctest --filter ImageMetadataInspectorTests`, and `swift build --package-path apple --disable-index-store`.
