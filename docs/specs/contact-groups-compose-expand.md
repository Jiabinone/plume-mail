# Contact Groups & `@group` Compose Expansion

## Problem Statement

Power users frequently email the same recurring sets of recipients (e.g., `@product`, `@engineering`, `@investors`, `@family`). Plume Mail already provides individual contact autocomplete (`ContactAutocompleteStore`), a Contacts Directory (`ContactsDirectorySheetView`), and 1-to-1 personalized Mail Merge campaigns, but lacks **reusable Recipient Groups / Distribution Lists** that can be managed once and expanded inline with `@group` right inside Compose `To` / `CC` / `BCC` fields.

## Goals

1. **Reusable group management**: Add a dedicated `Groups` tab in `ContactsDirectorySheetView` (`ContactsSheetMode.groups`) to create, edit, color-tag, and delete named recipient groups with a normalized `@handle`, default role (`to` / `cc` / `bcc`), and member picker backed by existing contacts (plus manual email entry).
2. **Instant `@group` expansion in Compose**: Typing `@` (or any matching handle/name prefix) inside `PlumeRecipientField` (`ComposeWindowView+Header.swift`) surfaces matching groups alongside individual suggestions via `ComposeGroupAutocompletePopoverView`. Selecting a group (`Return` / `Tab` / click) expands all members deterministically while deduplicating case-insensitively against existing recipients.
3. **Privacy-safe BCC default**: Groups marked with `defaultRole == .bcc` show a clear "BCC" privacy badge; when expanded from `To` / `CC`, offer safe confirmation or directly indicate expansion target so users don't accidentally expose external lists. (For simplicity inside a single field, expanding a group inserts deduplicated member tokens directly into the active field, AND when a group has `defaultRole == .bcc` from the `To`/`CC` field, the popover includes a one-click "Expand into BCC" helper badge / automatic routing hook.)
4. **Demo isolation**: Persist groups in an atomic JSON file (`defaultStorageURL(isDemoMode:)`) completely isolated from real user data when `--demo` is active, seeded with 3 realistic bilingual groups (`@product`, `@engineering`, `@investors`).

## Non-Goals

- No server-side CardDAV / Google Contacts group sync in this ticket.
- No changes to `ComposeWindowView+Toolbar.swift`, `ComposeMailMergeSheetView.swift`, or Rust crates.

## Design

### 1. Models (`apple/Sources/PlumeModels/ContactGroupsModels.swift`)
- `ContactGroupDefaultRole`: `to`, `cc`, `bcc`.
- `ContactGroupColor`: `blue`, `indigo`, `emerald`, `amber`, `rose`, `slate` (mapping cleanly to Atelier palette colors in the view layer).
- `ContactGroupRecord`: `Identifiable, Codable, Equatable, Sendable, Hashable` with `id: UUID`, `name: String`, `handle: String` (normalized slug, lowercase `[a-z0-9_-]`, auto-derived from name or user-edited, rendered with `@`), `color: ContactGroupColor`, `defaultRole: ContactGroupDefaultRole`, `members: [String]` (normalized lowercase valid email addresses or formatted `Name <email>` deduplicated by lowercased email), `updatedAtTs: Int64`.
- `ContactGroupExpansionResult`: `addedRecipients: [String]`, `skippedDuplicateCount: Int`, `totalMemberCount: Int`.
- `ContactGroupExpander.expand(group:existingTokens:existingOtherFieldEmails:) -> ContactGroupExpansionResult`: pure deterministic case-insensitive deduplication preserving member order.

### 2. Store (`apple/Sources/PlumeModels/ContactGroupsStore.swift`)
Thread-safe (`NSLock`) `@unchecked Sendable` store mirroring `ContactAutocompleteStore`:
- `defaultStorageURL(isDemoMode:)`: stores under `Application Support/PlumeMail/contact-groups.json` (or `contact-groups-demo.json` / temp path in `--demo`).
- Atomic CRUD: `allGroups()`, `save(_:)`, `delete(id:)`, `search(query:limit:)` (handles leading `@`, matches handle prefix > handle substring > display name > member email).
- Validation: rejects empty name, invalid handle, duplicate handle (case-insensitive), or duplicate member emails.
- `seedDemoGroupsIfEmpty(isDemoMode:)`: seeds 3 realistic bilingual demo groups (`@product` / 产品组, `@engineering` / 工程团队, `@investors` / 投资人 with `defaultRole: .bcc`).

### 3. Localization
- `apple/Sources/PlumeModels/ContactGroupsL10n.swift`: 100% EN / ZH-Hans parity for group editor, badges, privacy BCC hint, empty state, and Compose popover hints.
- `apple/Sources/PlumeModels/ContactsDiscoveryL10n.swift`: add `contacts.mode.groups` key in both EN and ZH-Hans (small ~2-line edit).

### 4. Views
- `apple/Sources/PlumeModels/ContactsDiscoveryEngine.swift`: add `case groups` to `ContactsSheetMode` (~1 line).
- `apple/Sources/PlumeApp/Views/ContactsDiscoverySectionView.swift`: handle `case .groups` icon in `ContactsModeSegmentedBar` and keep `ContactsDiscoverySectionView` switch clean (~6 lines).
- `apple/Sources/PlumeApp/Views/ContactsGroupsSectionView.swift` (new): complete Atelier CRUD view inside `ContactsDirectorySheetView` with group list cards (color dot, `@handle`, member count chip, default role badge, inline quick actions: Copy Emails / Compose to Group / Edit / Delete) and an inline editor bar with contact-autocomplete member chips + manual email input.
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift` (minimal edit, ~25 lines, 570 → ~595 lines): wire `ContactGroupsStore` state and render `ContactsGroupsSectionView` when `activeMode == .groups`, plus "Compose to Group" handler that populates `store.prepareNewCompose()` respecting `defaultRole` (`to`/`cc`/`bcc`).
- `apple/Sources/PlumeApp/Views/ComposeGroupAutocompletePopoverView.swift` (new): compact Atelier popover card rendered when `@`-prefixed or matching group suggestions exist in `PlumeRecipientField`, showing color dot, `@handle`, display name, member count, optional `BCC` privacy badge, and keyboard selection highlight.
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift` (minimal edit, ~55 lines, 635 → ~690 lines): pass `ContactGroupsStore` into `PlumeRecipientField` and `onRouteToBcc` closure; when user accepts a group suggestion, expand all deduplicated members into the active field (or into `bcc` when user triggers the BCC-privacy route on a `.bcc` group), updating `draftSaved = false` and scheduling autosave.

### 5. Testing (`apple/Tests/PlumeModelsTests/ContactGroupsTests.swift`)
- Handle normalization, validation, and duplicate-handle rejection.
- Persistence round-trip (save, reload from temp URL, edit, delete).
- Search matching with and without leading `@`, handle prefix ranking over substring.
- `ContactGroupExpander` case-insensitive deduplication across existing tokens and other fields.
- `--demo` isolation & seed check (3 groups created, BCC role on `@investors`).
- 100% EN / ZH-Hans parity check on `ContactGroupsL10n` (and `contacts.mode.groups` in `ContactsDiscoveryL10n`).
