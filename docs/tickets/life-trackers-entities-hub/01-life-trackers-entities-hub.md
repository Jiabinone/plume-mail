# Ticket 01: Cross-Inbox Packages, Trips & Bills Hub (`life-trackers-entities-hub-01`)

## Goal
Implement the **Trackers Hub (Packages · Trips · Bills)** (`TrackersHubEngine` + `TrackersHubL10n` + `TrackersHubSheetView`), wire candidate message loading & jump-to-message in `AppStore+HubsAndSearch.swift`, and expose a Smart Tools entry row in `SidebarView+Sections.swift`.

## Owned Paths
- `apple/Sources/PlumeModels/TrackersHubEngine.swift` (new)
- `apple/Sources/PlumeModels/TrackersHubL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/TrackersHubSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SidebarView+Sections.swift` (modify — add `TrackersHubSidebarRow` in Smart Tools)
- `apple/Sources/PlumeApp/State/AppStore+HubsAndSearch.swift` (modify — add candidate message loader & jump helper)
- `apple/Tests/PlumeModelsTests/TrackersHubEngineTests.swift` (new)
- `docs/specs/life-trackers-entities-hub.md`
- `docs/tickets/life-trackers-entities-hub/01-life-trackers-entities-hub.md`

## Implementation Checklist
1. **Pure-Swift Engine (`TrackersHubEngine.swift`)**:
   - Reuse `StructuredEntityExtractor.extract(subject:body:sender:)` to extract parcels, travel itineraries, and bills from message candidates.
   - Implement canonical `dedupKey` deduplication (newest message wins), `TrackersHubSummary` counts, category + search filtering, and `TrackersHubDismissalStore` (`UserDefaults` key `plume.trackers.dismissed_ids`, in-memory isolation when `isDemo == true`).
   - Provide `demoShowcaseItems(localeCode:)` so `--demo` mode always displays crisp bilingual packages, trips, and bills even if inbox snippets are short.
2. **Bilingual L10n (`TrackersHubL10n.swift`)**:
   - 100% EN / ZH-Hans parity for sidebar row title, hub title, category tabs, KPI badges, status pills, copy/jump/hide/restore actions, search placeholder, and empty states.
3. **Store Helpers (`AppStore+HubsAndSearch.swift`)**:
   - Add `loadTrackerCandidateMessages(limit: Int = 120) async -> [MessageSummary]` reusing `client.listMessages` (falling back to current `messages` on error) and `openTrackerSourceMessage(id: String)` to jump to the message in unified inbox.
4. **SwiftUI Hub & Sidebar Row (`TrackersHubSheetView.swift`, `SidebarView+Sections.swift`)**:
   - Build `TrackersHubSheetView` with header, KPI summary strip, segmented category filter, search field, show-hidden toggle, and responsive cards with 1-click Copy (with brief checkmark feedback), Jump to Email, and Hide/Restore.
   - Add `TrackersHubSidebarRow` in `SidebarView+Sections.swift` rendered cleanly under Smart Tools (right after `.tempMail` in `smartFolderRow`), presenting `TrackersHubSheetView` via its own `.sheet` so `SidebarView.swift` and `MainSplitView.swift` remain untouched.
5. **Tests & Gates**:
   - Write `TrackersHubEngineTests.swift` covering extraction across all 3 entity kinds, deduplication, filtering, dismissal persistence + demo isolation, and 100% EN/ZH L10n parity.
   - Verify `bash scripts/check-file-lines.sh` passes.
   - Run `swift test --package-path apple --disable-xctest --filter TrackersHubEngineTests` and `swift build --package-path apple`.
