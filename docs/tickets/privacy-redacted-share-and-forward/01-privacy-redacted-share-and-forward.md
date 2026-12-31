# Ticket 01: Privacy Redacted Share & Safe Forward（隐私脱敏工作室）

- **ID**: `privacy-redacted-share-and-forward-01`
- **Spec**: `docs/specs/privacy-redacted-share-and-forward.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)

## Scope & Owned Files

- Create `apple/Sources/PlumeModels/MessageRedactionEngine.swift`
- Create `apple/Sources/PlumeModels/MessageRedactionL10n.swift`
- Create `apple/Tests/PlumeModelsTests/MessageRedactionEngineTests.swift`
- Create `apple/Sources/PlumeApp/Views/MessageRedactionSheetView.swift`
- Create `apple/Sources/PlumeApp/Views/MessageDetailView+Redaction.swift`
- Edit `apple/Sources/PlumeApp/Views/MessageDetailView+Controls.swift` (keep ≤ 500 lines)
- Edit `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift` (keep ≤ 770 lines — strictly ≤ 800!)

## Implementation Checklist

1. **Pure-Swift Redaction Engine (`PlumeModels`)**:
   - Define `RedactionCategory` (`secret`, `otpCode`, `paymentCard`, `phone`, `email`, `governmentId`, `ipAddress`), `RedactionStyle` (`labeledTag`, `bullets`, `partialLast4`), `RedactionFinding` (`Identifiable`, `Hashable`, `Sendable`), and `MessageRedactionReport`.
   - Implement deterministic local scanners with Luhn checksum verification for `paymentCard`, context-aware OTP detection, API key/JWT/Bearer detection, CN/US/Intl phone detection, email detection, CN 18-digit ID / US SSN detection, and strict octet-bounded IPv4 detection.
   - Resolve overlapping ranges cleanly (priority: `secret` > `paymentCard` > `governmentId` > `email` > `phone` > `otpCode` > `ipAddress`, tie-break by longer match).
   - Implement `applyRedaction(to:findings:disabledCategories:excludedFindingIds:style:) -> String` and `renderRedactedMarkdown(detail:report:disabledCategories:excludedFindingIds:style:) -> String` + `renderSafeForwardBody(...)`.
   - Implement `MessageRedactionL10n` with 100% EN / ZH-Hans parity.
2. **Unit Tests (`PlumeModelsTests`)**:
   - Add `MessageRedactionEngineTests.swift` testing all 7 categories, Luhn rejection of non-card numbers, overlap resolution, all 3 redaction styles, selective opt-out, Markdown & safe-forward output, empty/clean email handling, and EN/ZH localization parity.
3. **SwiftUI Redaction Studio (`PlumeApp/Views`)**:
   - Build `MessageRedactionSheetView.swift` with Plume Atelier styling (`PlumeGlassCard`, `PlumeMetrics`, `PlumeTypography`, `plumePalette`, `accessibilityReduceMotion`):
     - Header with shield icon, title, finding count badge, and Escape/Close button.
     - Interactive category pills showing per-category match counts, redaction style segmented control, and `Redacted | Original` preview mode toggle.
     - Scrollable monospace/body preview (highlighting redacted tokens or original sensitive spans) + right/bottom toggleable findings list so users can selectively keep any item unredacted.
     - Footer action bar: **Copy Redacted Markdown**, **Export `.md`** (`NSSavePanel`), and **Safe Forward** (dismisses sheet and opens Compose with `Fwd: <redacted subject>` and redacted body).
   - Create `MessageDetailView+Redaction.swift` encapsulating sheet state/presentation helpers.
   - Add optional `redactShareTitle` / `onRedactShare` hook to `PrintExportToolbarMenuButton` in `MessageDetailView+Controls.swift` and wire it cleanly in `MessageDetailView+Header.swift` (minimal ≤ 15-line diff).

## Verification

- Run `bash scripts/check-file-lines.sh` (verify `MessageDetailView+Header.swift` ≤ 800 lines!)
- Run `swift test --package-path apple --filter MessageRedactionEngineTests --disable-xctest`
- Build app with `bash scripts/build-macos-app.sh --fast --install` and verify via Zero-Hijack Peekaboo + `decision-gate`.
