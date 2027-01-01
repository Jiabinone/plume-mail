# Ticket: compose-image-privacy-scrubber-01

- **Spec**: `docs/specs/compose-image-privacy-scrubber.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox` + open Compose window with `PLUME_DEMO_ATTACHMENTS=budget`)
- **Dependencies**: None (100% orthogonal to in-flight tickets)

## Owned Paths
- `apple/Sources/PlumeModels/ComposeImagePrivacyModels.swift` (new)
- `apple/Sources/PlumeModels/ComposeImagePrivacyEngine.swift` (new)
- `apple/Sources/PlumeModels/ComposeImagePrivacyL10n.swift` (new)
- `apple/Sources/PlumeApp/State/AppStore+ImagePrivacy.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeImagePrivacyPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeAttachmentBudgetBarView.swift` (edit — keep ≤ 620 lines)
- `apple/Tests/PlumeModelsTests/ComposeImagePrivacyTests.swift` (new)

## Acceptance Criteria
1. Pure Apple `ImageIO` / `CoreGraphics` / `UniformTypeIdentifiers` implementation — zero third-party Swift packages.
2. `ComposeImagePrivacyEngine.inspect` accurately detects GPS coordinates, camera make/model, capture timestamp, pixel dimensions, and sensitive tag count without crashing on malformed or non-image bytes.
3. `scrubAndOptimize` bakes orientation cleanly, strips GPS / EXIF / TIFF / IPTC / XMP dictionaries as configured, applies max-edge resize presets (`original` / `1600` / `1024` / `800`), and verifies stripped metadata in the encoded result.
4. `AppStore+ImagePrivacy.swift` re-uploads optimized bytes through existing `client.uploadAttachment` (guarding `composeState.sessionId` against stale-session races) and best-effort cleans up the replaced `uploadId`. No edits to `AppStore.swift` or `AppStore+Compose.swift`.
5. `ComposeAttachmentBudgetBarView` shows a compact privacy shield chip when image attachments exist (highlighting GPS leak status and green cleaned state) opening `ComposeImagePrivacyPopoverView` with single/batch actions.
6. Works cleanly in `--demo` mode (`PLUME_DEMO_ATTACHMENTS=budget` shows sample image with real embedded EXIF/GPS tags without mutating real user preferences).
7. 100% EN / ZH-Hans key parity in `ComposeImagePrivacyL10n`.
8. `swift test --package-path apple --disable-xctest --filter ComposeImagePrivacyTests`, `swift build --package-path apple`, and `bash scripts/check-file-lines.sh` all pass with zero warnings/violations.

## Verification Steps
1. Run `swift test --package-path apple --disable-xctest --filter ComposeImagePrivacyTests`.
2. Run `swift build --package-path apple`.
3. Run `bash scripts/check-file-lines.sh`.
4. (Post-merge UI QA) Launch `--demo` in Light/Dark & EN/ZH-Hans with `PLUME_DEMO_ATTACHMENTS=budget`, open Compose, click the image privacy chip in `ComposeAttachmentBudgetBarView`, capture with Zero-Hijack Peekaboo and score via `decision-gate`.
