# Ticket: compose-attachment-budget-and-safety-bar-01

## Goal
Upgrade the compose window attachment strip into an interactive Attachment Size Budget & Safety Inspector Bar displaying real-time 25 MiB quota usage, sensitive/executable/duplicate file warnings, largest-first sorting, and one-click failed-upload cleanup.

## Owned Paths
- `apple/Sources/PlumeModels/ComposeAttachmentBudgetEngine.swift` (new)
- `apple/Sources/PlumeModels/ComposeAttachmentBudgetL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeAttachmentBudgetBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (delegate `attachmentStrip` to `ComposeAttachmentBudgetBarView`)
- `apple/Tests/PlumeModelsTests/ComposeAttachmentBudgetTests.swift` (new)
- `docs/specs/compose-attachment-budget-and-safety-bar.md`
- `docs/tickets/compose-attachment-budget-and-safety-bar/01-compose-attachment-budget-and-safety-bar.md`

## Implementation Steps
1. **Create `ComposeAttachmentBudgetEngine.swift` (`PlumeModels`)**:
   - Define `ComposeAttachmentBudgetTier`, `ComposeAttachmentRiskKind`, `ComposeAttachmentSortMode`, and `ComposeAttachmentBudgetReport`.
   - Implement `analyze(_:maxBytes:)` computing active bytes, usage ratio, tier (`< 0.75` healthy, `0.75...1.0` warning, `> 1.0` exceeded), 20 MiB strict-provider advisory flag, sensitive credential/executable/duplicate filename detection, and largest attachment identification.
   - Implement `sorted(_:mode:)` supporting `.addedOrder` and `.largestFirst`.
2. **Create `ComposeAttachmentBudgetL10n.swift` (`PlumeModels`)**:
   - Provide complete EN and ZH-Hans strings and format helpers with exposed key sets for parity tests.
3. **Create `ComposeAttachmentBudgetBarView.swift` (`PlumeApp`)**:
   - Render compact budget progress bar + `X.X MB / 25 MB` monospaced label, inline risk summary badge with hover tooltip, Largest-First toggle (when >= 2 files), Clear Failed button (when failed count > 0), and enhanced horizontal attachment pills with risk indicators and remove buttons.
   - Support `PLUME_DEMO_ATTACHMENTS=budget` in demo mode for Zero-Hijack visual QA without modifying Rust demo seed files.
4. **Wire into `ComposeWindowView+Toolbar.swift`**:
   - Delegate `attachmentStrip` cleanly to `ComposeAttachmentBudgetBarView` (keeping `ComposeWindowView+Toolbar.swift` well under 550 lines).
5. **Write `ComposeAttachmentBudgetTests.swift`**:
   - Verify budget tier thresholds, errored-attachment exclusion, sensitive/executable/duplicate detection, sorting stability, and 100% EN/ZH localization parity.

## Acceptance Criteria
- [ ] Budget progress bar accurately reflects active attachment bytes vs 25 MiB cap and switches visual tier at 75% and 100%.
- [ ] Sensitive files (`.pem`, `.key`, `.env`, `.p12`, `.kdbx`, `id_ed25519`), executables (`.dmg`, `.exe`, `.sh`), and duplicate filenames are clearly flagged on both summary and individual pills.
- [ ] Largest-First sort and Clear Failed actions work smoothly without altering compose footer layout at 660px width.
- [ ] `swift test --package-path apple --disable-xctest --filter ComposeAttachmentBudgetTests` passes 100%.
- [ ] `bash scripts/check-file-lines.sh` passes with all files within line limits.
