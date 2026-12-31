# Ticket: macOS Native Spotlight Search Integration (`CoreSpotlight`)

- **ID**: `spotlight-search-integration-01`
- **Spec**: `docs/specs/spotlight-search-integration.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `["--open-settings general"]`

## Owned Paths
- `apple/Sources/PlumeModels/SpotlightIndexingModels.swift`
- `apple/Sources/PlumeModels/SpotlightIndexingL10n.swift`
- `apple/Sources/PlumeApp/Services/SpotlightIndexingService.swift`
- `apple/Sources/PlumeApp/Views/SpotlightSettingsSectionView.swift`
- `apple/Sources/PlumeApp/PlumeApp.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+General.swift`
- `apple/Tests/PlumeModelsTests/SpotlightIndexingTests.swift`

## Implementation Checklist
1. **Models & L10n (`PlumeModels`)**:
   - Create `SpotlightIndexingModels.swift` with `SpotlightIndexingPreferences`, `SpotlightSearchableRecord`, deterministic `uniqueIdentifier` (`plume.message.<id>`) & `domainIdentifier` (`plume.account.<accountId>`), privacy-safe snippet redaction when `privacySubjectAndSenderOnly == true`, and `parseMessageId(fromUniqueIdentifier:)`.
   - Create `SpotlightIndexingL10n.swift` with complete EN & Simplified Chinese strings (matching `SmartSnoozeL10n` style; do not edit `Localization.swift`).
2. **Service (`PlumeApp/Services/SpotlightIndexingService.swift`)**:
   - Define `SpotlightIndexBackend` protocol with `CoreSpotlightIndexBackend` (using Apple `CoreSpotlight` + `UniformTypeIdentifiers`, zero third-party deps) and `InMemorySpotlightIndexBackend` (automatically used in `--demo` mode so real macOS Spotlight is untouched).
   - Implement `@MainActor @Observable SpotlightIndexingService` with `UserDefaults` persistence, debounced incremental `syncMessages`, `reindexNow`, `clearIndex`, and `setEnabled` (clearing index on disable).
3. **App Wiring (`PlumeApp.swift`)**:
   - Add `.onContinueUserActivity(CSSearchableItemActionType)` on the main window to parse `CSSearchableItemActivityIdentifier`, open the main window, and call `await store.openMessageById(messageId)`.
   - Attach a lightweight `SpotlightIndexSyncModifier(store: store)` to detect `--demo` mode and keep the index in sync when `store.messages` updates.
4. **Settings UI (`SpotlightSettingsSectionView.swift` & `SettingsView+General.swift`)**:
   - Build `SpotlightSettingsSectionView` matching Atelier design primitives (`SettingsSectionCard`, `SettingsControlRow`, `SettingsActionButtonStyle`) with Enable toggle, Privacy toggle ("Subject & Sender Only"), indexed count/timestamp status, "Reindex Now", and "Clear Index" buttons.
   - Embed `SpotlightSettingsSectionView(store: store)` inside `GeneralSettingsTab` in `SettingsView+General.swift` (keep file well under 800 lines).
5. **Tests & Verification**:
   - Add `apple/Tests/PlumeModelsTests/SpotlightIndexingTests.swift` covering record mapping, privacy snippet redaction, identifier parsing, preferences clamping, and EN/ZH L10n key parity.
   - Verify compilation (`swift build --package-path apple` and `swift test --package-path apple --filter SpotlightIndexingTests`), check file line limits (`bash scripts/check-file-lines.sh`), and run Zero-Hijack UI QA on `--open-settings general`.
