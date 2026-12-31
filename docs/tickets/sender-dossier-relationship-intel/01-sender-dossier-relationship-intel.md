# Ticket: Sender Dossier 2.0 — Relationship Intelligence & Private Notes (`sender-dossier-relationship-intel-01`)

## Objective
Upgrade `SenderDossierPopover` with local relationship cadence insights, same-organization colleague discovery (`@domain` footprint with 1-click filtering), persistent local private sender notes, and 1-click Markdown brief copy.

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/SenderRelationshipEngine.swift` (new)
- `apple/Sources/PlumeModels/SenderRelationshipL10n.swift` (new)
- `apple/Sources/PlumeModels/SenderNotesStore.swift` (new)
- `apple/Sources/PlumeApp/Views/SenderDossierIntelSectionView.swift` (new)
- `apple/Sources/PlumeApp/Views/SenderDossierPopover.swift`
- `apple/Tests/PlumeModelsTests/SenderRelationshipTests.swift` (new)
- `docs/specs/sender-dossier-relationship-intel.md`
- `docs/tickets/sender-dossier-relationship-intel/01-sender-dossier-relationship-intel.md`

## Implementation Steps
1. **Pure-Swift Models & Engine (`PlumeModels`)**:
   - Implement `SenderRelationshipEngine.swift`: cadence tier calculation, consumer/freemail domain exclusion list, same-domain colleague discovery & ranking, unread/attachment ratios, and Markdown brief formatter.
   - Implement `SenderNotesStore.swift`: atomic JSON persistence keyed by normalized lowercased email, isolated demo storage URL, and `seedDemoNotesIfEmpty(isDemoMode:)` pre-populating realistic notes for demo senders.
   - Implement `SenderRelationshipL10n.swift`: complete EN & ZH-Hans strings with parity guarantee.
2. **SwiftUI Integration (`PlumeApp`)**:
   - Create `SenderDossierIntelSectionView.swift` rendering:
     - Cadence tier pill + `Copy Brief` button (copies Markdown brief to `NSPasteboard` with checkmark feedback).
     - Same-domain colleagues section (`@domain` badge, `Filter @domain` action triggering `store.searchText = "from:@<domain>"`, and clickable colleague chips).
     - Inline local Private Note editor backed by `SenderNotesStore` with immediate save/clear and subtle saved feedback.
   - Embed `SenderDossierIntelSectionView` into `SenderDossierPopover.swift` while keeping total popover height comfortable (scrollable if needed, `width: 360`, respecting `plumePalette` and `reduceMotion`).
3. **Tests (`PlumeModelsTests`)**:
   - Add `SenderRelationshipTests.swift` covering:
     - Cadence tier boundaries (`frequent`, `active`, `occasional`, `firstContact`).
     - Consumer domain filtering (`gmail.com`, `qq.com`, `icloud.com` return `organizationDomain == nil`; corporate domains extract colleagues and exclude self).
     - `SenderNotesStore` save/reload/delete/normalization and demo seeding on a temp directory.
     - Markdown brief formatting (EN & ZH) and EN/ZH localization key parity.

## Acceptance Criteria
- [ ] `swift test --package-path apple --disable-xctest --filter SenderRelationshipTests` passes.
- [ ] In `--demo --view unified_inbox`, clicking a message sender opens `SenderDossierPopover` showing cadence pill, org colleagues (for corporate senders), editable private note, and working Copy Brief / Filter @domain actions.
- [ ] Demo notes are isolated from real user data.
- [ ] `bash scripts/check-file-lines.sh` passes (all prod files ≤ 800 lines).
