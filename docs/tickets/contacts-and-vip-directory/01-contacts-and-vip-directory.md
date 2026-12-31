# Ticket: contacts-and-vip-directory-01

- **Spec**: `docs/specs/contacts-and-vip-directory.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--open-settings accounts --lang en --appearance light`, `--open-settings accounts --lang zh-Hans --appearance dark`

## Owned Paths (Strictly Isolated)
- `apple/Sources/PlumeModels/ContactsDirectoryModels.swift` (new)
- `apple/Sources/PlumeModels/ContactsDirectoryL10n.swift` (new)
- `apple/Sources/PlumeModels/ContactAutocompleteStore.swift` (CRUD additions, stays ≤ 550 lines)
- `apple/Sources/PlumeApp/Views/ContactsDirectorySheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift` (entry card + sheet hook, stays ≤ 740 lines)
- `apple/Tests/PlumeModelsTests/ContactsDirectoryTests.swift` (new)

## Implementation Steps
1. **Models, Filtering & vCard/CSV Codec (`ContactsDirectoryModels.swift`, `ContactsDirectoryL10n.swift`)**
   - Implement `DirectoryContactRecord`, merge/filter/sort helpers, and zero-dependency `ContactsPortabilityCodec` (RFC 6350 vCard + RFC 4180 CSV with spreadsheet formula-injection protection and email validation).
   - Implement `ContactsDirectoryL10n` with 100% EN / ZH-Hans parity.
2. **Store CRUD (`ContactAutocompleteStore.swift`)**
   - Add thread-safe `allContacts()`, `upsertManualContact(...)`, `setPinned(email:isPinned:)`, `removeContact(email:)`, `importContacts(...)`, and deterministic demo seeding when running in `--demo` mode with an empty store.
3. **Unit Tests (`ContactsDirectoryTests.swift`)**
   - Cover VIP+contact merging, search/filter/sort, vCard/CSV roundtrip and malformed input handling, formula-injection neutralization, store CRUD, and EN/ZH L10n parity.
4. **Native Atelier UI (`ContactsDirectorySheetView.swift`, `SettingsView+Accounts.swift`)**
   - Add a clean "Contacts & VIP Directory" summary card inside `SettingsView+Accounts.swift` showing live contact & VIP counts and opening `ContactsDirectorySheetView`.
   - Build `ContactsDirectorySheetView` with search, All/VIP/Pinned filter pills, sort menu, inline Add Contact/VIP bar, per-row VIP toggle (wired to `store.toggleVipSender`), Pin/Delete, Compose/Filter quick actions, and `.vcf`/`.csv` Import & Export via `NSOpenPanel`/`NSSavePanel`.
5. **Verification**
   - Run `bash scripts/check-file-lines.sh`.
   - Run `swift test --package-path apple --disable-xctest`.
   - Run `bash scripts/build-macos-app.sh --fast --install` and Zero-Hijack UI QA (`--demo --open-settings accounts` in EN Light and ZH-Hans Dark) scored by `decision-gate ui-qa`.
