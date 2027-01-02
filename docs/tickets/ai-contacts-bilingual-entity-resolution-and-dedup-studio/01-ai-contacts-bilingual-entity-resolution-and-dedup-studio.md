# Ticket: ai-contacts-bilingual-entity-resolution-and-dedup-studio-01

## Objective
Implement the **Contacts AI Cross-Language Entity Resolution, Transliteration Deduplication & Safe Merge Studio** across `PlumeProductivityKit`, `PlumeProductivityUI`, and `ContactsDirectorySheetView.swift`.

## Strict Fast-Dev Constraints (MANDATORY)
- **DO NOT write unit tests.**
- **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.**
- **DO NOT embed any API keys or secrets.**
- **DO NOT touch any file outside `owned_paths`.** (Notably do NOT touch `ContactAutocompleteStore.swift` or `SettingsView+AI.swift`.)
- Ensure every Swift file is clean, Swift 6 `Sendable`-safe, uses explicit `import`s (never `@_exported import`), uses zero third-party packages, and stays well under **800 lines**.

## Owned Paths
- `apple/Sources/PlumeProductivityKit/ContactsEntityResolutionModels.swift` (NEW)
- `apple/Sources/PlumeProductivityKit/ContactsEntityResolutionL10n.swift` (NEW)
- `apple/Sources/PlumeProductivityKit/ContactsEntityResolutionEngine.swift` (NEW)
- `apple/Sources/PlumeProductivityUI/Views/ContactsEntityResolutionButtonView.swift` (NEW)
- `apple/Sources/PlumeProductivityUI/Views/ContactsEntityResolutionCardsView.swift` (NEW)
- `apple/Sources/PlumeProductivityUI/Views/ContactsEntityResolutionStudioSheetView.swift` (NEW)
- `apple/Sources/PlumeProductivityUI/Views/ContactsDirectorySheetView.swift` (EDIT: ~12 lines in `headerBar`)

## Implementation Requirements
1. **`PlumeProductivityKit` Domain Layer**:
   - Define `ContactMatchSignalKind` (`transliterationMatch`, `plusAliasVariant`, `diacriticOrOrderFlip`, `domainSiblingOverlap`, `homonymRisk`), `ContactEntityVerdict` (`confirmedSamePerson`, `likelyAliasOrMove`, `distinctHomonym`), `ContactCandidateRecord`, `ContactDuplicateCluster`, `ContactClusterAiAssessment`, `ContactsEntityResolutionReport`, and `ContactMergeUndoSnapshot` (capturing exact removed `ContactSuggestion` entries + pre-merge primary record so undo restores 100% faithfully).
   - Implement `ContactsEntityExclusionStore` (thread-safe `NSLock` JSON store mirroring `ContactGroupsStore` path conventions: `PLUME_HOME` → demo temp dir → App Support) storing normalized email pairs marked as distinct.
   - Implement `ContactsEntityResolutionEngine`:
     - `transliterateToAsciiTokens(_ name: String) -> [String]` using Foundation `String.applyingTransform(.toLatin, reverse: false)` + `.stripDiacritics` + German umlaut expansion (`ü→ue`, `ö→oe`, `ä→ae`, `ß→ss`) so `张伟` matches `Wei Zhang`, `田中太郎` matches `Taro Tanaka`, and `Müller, Hans` matches `Hans Mueller`.
     - `detectCandidateClusters(records: [DirectoryContactRecord], excludedPairs: Set<String>, isDemoMode: Bool) -> [ContactDuplicateCluster]` pairing contacts across `+alias`, diacritic/order flips, transliterated token overlap, and shared/sibling corporate domains while flagging distinct-department / ambiguous short-name pairs as `homonymRisk`.
     - In `isDemoMode` when fewer than 2 clusters are detected from live records, synthesize 4 realistic multilingual demo clusters (Chinese/Pinyin, Japanese/Romaji, German Umlaut + `+alias`, and a Homonym False-Positive Trap) clearly marked as `isDemoSample` so QA and users can experience every workflow immediately.
     - `buildPrompt(clusters:outputLanguage:) -> (system: String, prompt: String)` and `parseResponse(_ raw: String, clusters: [ContactDuplicateCluster], outputLanguage: TranslationTargetLanguage, usedAi: Bool, modelName: String?, latencyMs: Int?) -> ContactsEntityResolutionReport?`.
     - `buildDeterministicAssessment(clusters:outputLanguage:) -> ContactsEntityResolutionReport` providing accurate confidence scores, canonical bilingual name recommendations (`Wei Zhang (张伟)`), homonym warnings, and bilingual verification email drafts offline/in demo mode.
     - `executeSafeMerge(cluster:canonicalName:primaryEmail:contactStore:) -> ContactMergeUndoSnapshot?` and `undoMerge(_ snapshot: ContactMergeUndoSnapshot, contactStore: ContactAutocompleteStore)` using existing `ContactAutocompleteStore` APIs (`upsertManualContact`, `removeContact`, `setPinned`, `suggestion(for:)`).
   - Implement `ContactsEntityResolutionL10n` with complete EN and ZH-Hans dictionaries.

2. **`PlumeProductivityUI` Views (`package` visibility)**:
   - `ContactsEntityResolutionButtonView`: Compact secondary button in `ContactsDirectorySheetView.headerBar` (`person.2.badge.gearshape` or `sparkles.rectangle.stack` + candidate count badge) presenting `ContactsEntityResolutionStudioSheetView`.
   - `ContactsEntityResolutionCardsView`:
     - Top summary metrics bar (Total Clusters, Ready to Merge, Needs Check, Homonym Traps),
     - Reversible Undo Last Merge toast/banner when a merge snapshot exists,
     - Per-cluster card: side-by-side member pills (name, email, VIP star, interaction count, match signal tags), AI verdict badge + confidence bar, bilingual explanation, inline editable Canonical Name & Primary Email selector, **Merge Safely** button (disabled with explicit confirmation/warning style for `.distinctHomonym`), **Mark Distinct** button, and **Draft Check Email** button for `.likelyAliasOrMove`.
   - `ContactsEntityResolutionStudioSheetView`:
     - Output language selector (`TranslationTargetLanguage.allCases`), verdict filter tabs, **AI Re-Audit** button calling `store.api.aiCompleteText(...)` (respecting `store.settings.privacy.localOnly` with clear local-fallback banner),
     - On merge: executes `ContactsEntityResolutionEngine.executeSafeMerge(...)`, preserves VIP status on the surviving primary email via `store.saveSenderPreference(...)` if any merged member was VIP, invokes `onContactsChanged()`, and shows the undo banner,
     - On **Draft Check Email**: populates `store.prepareCompose(to:subject:body:)` (or sets `store.composeState`) and calls `onOpenCompose()` so the user can send a polite bilingual email-confirmation note in one click.

3. **`ContactsDirectorySheetView.swift` Integration**:
   - In `apple/Sources/PlumeProductivityUI/Views/ContactsDirectorySheetView.swift`, mount `ContactsEntityResolutionButtonView` inside `headerBar` right next to `aiStrategistToggleButton`, passing `store`, `contactStore`, `records: allRecords`, `isDemoMode: isDemoActive`, `onContactsChanged: { contactsRevision += 1 }`, `onFeedback: { msg, isErr in feedbackMessage = msg; feedbackIsError = isErr }`, and `onOpenCompose: { openWindow(id: "compose"); dismiss() }`.

## Acceptance Checklist (Code Review Only — No Build/Test Commands)
- All 7 owned files compile cleanly under Swift 6, use explicit imports, and stay well under 800 lines (`ContactsDirectorySheetView.swift` ~679 lines).
- `ContactsEntityResolutionL10n` has 100% EN/ZH key parity.
- Real `CFStringTransform` cross-script matching, real `store.api.aiCompleteText` integration, `localOnly` privacy enforcement, safe merge + undo + persisted distinct exclusions, and rich `--demo` clusters all work with zero stubs.
