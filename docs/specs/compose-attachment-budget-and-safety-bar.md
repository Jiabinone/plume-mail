# Compose Attachment Size Budget & Safety Inspector Bar

## Problem Statement

When attaching multiple files in `ComposeWindowView`, Plume Mail currently renders a basic horizontal list of attachment pills and a plain text total when more than one file is attached. Heavy email users routinely hit three frustrating outbound attachment failures:
1. **Silent SMTP Size Limit Breaches**: Users do not see how close their combined attachments are to the 25 MiB outbound limit (or stricter 20 MiB corporate/Exchange/iCloud limits) until an upload fails or delivery bounces.
2. **Accidental Sensitive / Risky File Leaks**: Accidentally dragging a `.pem`, `.key`, `.p12`, `.env`, `.kdbx`, or executable archive (`.dmg`, `.exe`, `.sh`, `.bat`) into a draft goes unnoticed in a plain pill list.
3. **Hard-to-Manage Multi-File Lists**: When 3+ files are attached, users cannot quickly tell which attachment dominates the size budget, spot duplicate filenames, sort largest-first, or clear failed uploads in one click.

## Solution

Upgrade the compose attachment strip into a crisp, zero-dependency **Attachment Size Budget & Safety Inspector Bar**:

1. **Deterministic Pure-Swift Analyzer (`ComposeAttachmentBudgetEngine`)**:
   - Computes total active bytes, failed count, uploading count, usage ratio against `ComposeAttachmentLimits.maxTotalBytes` (25 MiB), and health tier:
     - `.healthy` (< 75% of 25 MiB, i.e., < 18.75 MiB)
     - `.warning` (75%–100%, or exceeds 20 MiB strict-provider advisory threshold)
     - `.exceeded` (> 25 MiB)
   - Flags per-attachment risk badges deterministically:
     - `.sensitiveCredential` for `.pem`, `.key`, `.p12`, `.pfx`, `.env`, `.kdbx`, `.id_rsa`, `id_ed25519`
     - `.executableOrScript` for `.exe`, `.dmg`, `.pkg`, `.app`, `.sh`, `.bat`, `.cmd`, `.ps1`, `.msi`
     - `.duplicateFilename` when two or more attachments share the same case-insensitive filename
   - Provides deterministic sorting (`original` vs `largestFirst`) so users can immediately surface the heaviest file to trim.
2. **Native SwiftUI Budget & Safety Bar (`ComposeAttachmentBudgetBarView`)**:
   - Compact header row above the horizontal attachment pills:
     - Proportional thin capsule budget bar tinted by tier (accent/success -> amber warning -> danger red) with exact `X.X MB / 25 MB` monospaced readout.
     - Inline risk summary pill (e.g., "1 sensitive file" / "1 duplicate" / "20 MB+ provider limit") with tooltip breakdown.
     - Quick actions when helpful: toggle **Largest First** sort (when 2+ attachments) and **Clear Failed** button (when any attachment has an upload error).
   - Enhanced attachment pills showing subtle risk icon/tint when flagged as sensitive/executable/duplicate while keeping the existing remove (`×`) and upload spinner ergonomics intact.
3. **Demo & Visual QA Support**:
   - Supports optional environment flag `PLUME_DEMO_ATTACHMENTS=budget` in `--demo --open-compose` preview rendering (purely in-memory inside `ComposeAttachmentBudgetBarView` when demo mode is active and `store.composeState.attachments` is empty) so Zero-Hijack visual QA can inspect the budget bar, risk badges, and largest-first layout without modifying Rust demo seed files.

## Implementation Decisions

- **Pure-Swift Engine (`apple/Sources/PlumeModels/ComposeAttachmentBudgetEngine.swift`)**:
  - `ComposeAttachmentBudgetTier`: `.healthy`, `.warning`, `.exceeded`.
  - `ComposeAttachmentRiskKind`: `.sensitiveCredential`, `.executableOrScript`, `.duplicateFilename`.
  - `ComposeAttachmentSortMode`: `.addedOrder`, `.largestFirst`.
  - `ComposeAttachmentBudgetReport`: `totalBytes`, `maxBytes`, `usageRatio`, `tier`, `exceedsStrictProviderAdvisory` (> 20 MiB), `uploadingCount`, `failedCount`, `risksByAttachmentId: [UUID: [ComposeAttachmentRiskKind]]`, `totalRiskyCount`, `largestAttachmentId`.
  - Pure static functions `analyze(_ attachments: [ComposeAttachment], maxBytes: Int = ComposeAttachmentLimits.maxTotalBytes)` and `sorted(_ attachments: [ComposeAttachment], mode: ComposeAttachmentSortMode)`.
- **Bilingual Localization (`apple/Sources/PlumeModels/ComposeAttachmentBudgetL10n.swift`)**:
  - Complete EN (`en`) and Simplified Chinese (`zh-Hans`) strings with 100% key and format-placeholder parity verified by unit test.
- **SwiftUI Integration**:
  - Build `apple/Sources/PlumeApp/Views/ComposeAttachmentBudgetBarView.swift` using Plume Atelier tokens (`plumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumePressButtonStyle`) and `accessibilityReduceMotion`.
  - Replace the body of `attachmentStrip` in `ComposeWindowView+Toolbar.swift` with a clean delegation to `ComposeAttachmentBudgetBarView`, keeping `ComposeWindowView+Toolbar.swift` concise (~500 lines, far below the 800-line redline).

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/ComposeAttachmentBudgetTests.swift`)**:
  - Budget tier boundaries: healthy (< 75%), warning (75%..100%), strict 20 MiB advisory, exceeded (> 25 MiB), and exclusion of errored attachments from active byte totals.
  - Sensitive credential extension/basename detection (`.pem`, `.key`, `.env`, `.p12`, `.kdbx`, `id_ed25519`), executable/script detection (`.dmg`, `.exe`, `.sh`), and case-insensitive duplicate filename detection.
  - `sorted(_:mode:)` preserving original order vs deterministic largest-first ordering.
  - 100% EN/ZH key and format-placeholder parity in `ComposeAttachmentBudgetL10n`.
- **Verification**: `swift test --package-path apple --disable-xctest --filter ComposeAttachmentBudgetTests` and `bash scripts/check-file-lines.sh`.

## Out of Scope

- Automatic client-side ZIP compression or image downsampling of attachments.
- Modifying `ComposeWindowView.swift` or Rust outbox upload RPCs.
