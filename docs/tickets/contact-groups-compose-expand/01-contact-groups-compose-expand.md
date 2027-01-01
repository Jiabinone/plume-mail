# Ticket: contact-groups-compose-expand-01

- **Spec**: `docs/specs/contact-groups-compose-expand.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-settings accounts` → open Contacts Directory → Groups tab; also Compose window `@product` autocomplete)
- **Dependencies**: None (100% orthogonal to in-flight tickets and sibling lookahead tickets)

## Owned Paths
- `apple/Sources/PlumeModels/ContactGroupsModels.swift` (new)
- `apple/Sources/PlumeModels/ContactGroupsStore.swift` (new)
- `apple/Sources/PlumeModels/ContactGroupsL10n.swift` (new)
- `apple/Sources/PlumeModels/ContactsDiscoveryEngine.swift` (edit — add `case groups` to `ContactsSheetMode`)
- `apple/Sources/PlumeModels/ContactsDiscoveryL10n.swift` (edit — add `contacts.mode.groups` EN/ZH)
- `apple/Sources/PlumeApp/Views/ContactsGroupsSectionView.swift` (new)
- `apple/Sources/PlumeApp/Views/ContactsDiscoverySectionView.swift` (edit — handle `.groups` icon/switch)
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift` (edit — wire `.groups` tab & Compose-to-Group action)
- `apple/Sources/PlumeApp/Views/ComposeGroupAutocompletePopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift` (edit — integrate `@group` autocomplete & deduplicated expansion, keep ≤ 730 lines)
- `apple/Tests/PlumeModelsTests/ContactGroupsTests.swift` (new)

## Acceptance Criteria
1. Zero third-party Swift dependencies; reuses existing `ContactAutocompleteStore`, `AccountOnboardingHelper`, and Atelier design tokens.
2. Users can create, edit, color-tag, search, copy, compose-to, and delete reusable groups in **Contacts Directory → Groups** with member selection from existing contacts or manual email entry.
3. Typing `@` (or matching slug/name) in Compose `To`/`CC`/`BCC` displays matching groups via `ComposeGroupAutocompletePopoverView` with keyboard navigation (`↑`/`↓`/`Return`/`Tab`/`Esc`).
4. Accepting a group deterministically expands deduplicated member recipients (case-insensitive email comparison against existing tokens across fields) and respects `.bcc` privacy-routing option cleanly.
5. Demo mode isolates persistence in a separate demo file and seeds 3 bilingual demo groups (`@product`, `@engineering`, `@investors` with default `.bcc`).
6. 100% EN / ZH-Hans localization parity across `ContactGroupsL10n` and updated `ContactsDiscoveryL10n`.
7. Every edited file stays strictly ≤ 800 lines; `ContactGroupsTests` and `swift build --package-path apple` pass with zero errors.

## Verification Steps
1. Run `swift test --package-path apple --disable-xctest --filter ContactGroupsTests`.
2. Run `swift build --package-path apple`.
3. Run `bash scripts/check-file-lines.sh`.
4. (Post-merge UI QA) Launch `--demo --open-settings accounts` in Light/Dark & EN/ZH-Hans, open Contacts Directory → Groups tab and also test `@` expansion in Compose; capture with Zero-Hijack Peekaboo and score via `decision-gate`.
