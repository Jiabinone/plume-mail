# Cross-Inbox Packages, Trips & Bills Hub (`life-trackers-entities-hub`)

## Problem Statement

Plume Mail already includes a zero-token, deterministic `StructuredEntityExtractor` that detects **Parcels/Deliveries** (SF Express, JD, ZTO, YTO, UPS, FedEx, DHL, USPS, Amazon), **Flights & High-Speed Trains** (flight/train codes, routes, departure times, PNR), and **Bills & Invoices** (merchant, formatted amount, due/paid status). However, those extracted entities are currently only visible when opening an individual message (`StructuredEntityCardView`). Users who want a single glanceable dashboard of *"all packages in transit, upcoming flights/trains, and recent bills across every account"* must manually search and open emails one by one.

## Solution

Build a local-first, zero-token **Trackers Hub (Packages · Trips · Bills)** (`TrackersHubSheetView`) powered by `TrackersHubEngine` that aggregates structured entities across messages from all accounts into a unified, searchable macOS native hub.

### Key Capabilities
1. **Cross-Inbox Deterministic Aggregation**: Runs `StructuredEntityExtractor.extract(subject:body:sender:)` across recent messages loaded from `AppStore` (and optional cached bodies), deduplicating entities by canonical key (`parcel:<carrier>:<trackingNumber>`, `travel:<mode>:<code>:<departure>`, `bill:<merchant>:<invoiceOrAmount>`).
2. **Rich `--demo` Mode Showcase**: In `--demo` mode, seamlessly supplements extracted entities with realistic bilingual sample packages, flight/train itineraries, and bills if the current message slice lacks coverage across all 3 categories, while keeping dismissal preferences strictly in-memory so real `UserDefaults` stay untouched.
3. **Glanceable Summary Strip & Category Tabs**:
   - Segmented filter tabs: **All** / **Packages** / **Trips** / **Bills** with live badge counts.
   - Compact KPI strip summarizing active deliveries, upcoming trips, and due/recent bills.
   - Instant local search filtering across carrier, tracking number, flight/train code, route, PNR, merchant, invoice number, and sender.
4. **One-Click Actions**:
   - **Copy Code / Tracking / Amount** directly to `NSPasteboard` with inline copied confirmation.
   - **Jump to Email** selects and opens the source message in `AppStore` and dismisses the hub.
   - **Hide / Restore Dismissed**: Users can hide delivered packages or paid bills locally (persisted in `UserDefaults` under `plume.trackers.dismissed_ids`, isolated in `--demo`) without deleting the underlying email, and toggle "Show Hidden" to restore at any time.
5. **Sidebar Integration**: Adds a clean **Trackers** entry row inside the Smart Tools section via `SidebarView+Sections.swift` (owning its own `.sheet` presentation so zero edits are needed in `SidebarView.swift` or `MainSplitView.swift`).

## Implementation Decisions

- **Pure-Swift Aggregation Engine (`PlumeModels`)**:
  - `TrackersHubEngine.swift`: Defines `TrackersHubCategory` (`all`, `parcel`, `travel`, `bill`), `TrackerHubItem` (wraps `StructuredEntity` + `messageId`, `accountId`, `senderName`, `subject`, `receivedAt`, canonical `dedupKey`, and `primaryCopyValue`), `TrackersHubSummary`, `TrackersHubDismissalStore` (`UserDefaults` persistence with in-memory `--demo` isolation), `aggregate(messages:dismissedIds:includeDismissed:)`, `filter(items:category:query:)`, and `demoShowcaseItems(localeCode:)`.
  - `TrackersHubL10n.swift`: Complete EN / ZH-Hans localization with 100% key and placeholder parity.
- **SwiftUI Hub & Store Helper (`PlumeApp`)**:
  - `AppStore+HubsAndSearch.swift`: Adds `loadTrackerCandidateMessages(limit:)` (fetches recent unified inbox messages via existing `client.listMessages`) and `openTrackerSourceMessage(id:)` to jump cleanly to the source email.
  - `TrackersHubSheetView.swift`: Native macOS sheet (`740×580`) with segmented category bar, KPI strip, search field, show-hidden toggle, and clean grouped entity cards with copy & jump actions.
  - `SidebarView+Sections.swift`: Adds `TrackersHubSidebarRow` rendered cleanly in the Smart Tools section right below `.tempMail` with its own `@State private var showTrackersHub = false` sheet.

## Testing Decisions

- **Swift Unit Tests (`TrackersHubEngineTests.swift`)**:
  - Cross-message extraction of parcels (SF Express / UPS), flights/trains (CA / G-train), and bills (USD / CNY).
  - Deduplication when multiple emails reference the same tracking number or flight code (retaining newest message metadata).
  - Category filtering, case-insensitive search filtering, and KPI summary counts.
  - `TrackersHubDismissalStore` persistence round-trip and `--demo` in-memory isolation.
  - 100% EN / ZH-Hans `TrackersHubL10n` key and placeholder parity.
- **Visual QA**: Verify in `--demo --view unified_inbox` (Light/Dark, EN/ZH-Hans) using Zero-Hijack Peekaboo capture + `decision-gate`.

## Out of Scope

- External carrier tracking HTTP APIs (remains 100% local, zero network calls, zero third-party dependencies).
- Modifying `StructuredEntityExtractor.swift` core regex rules (consumes its existing public API directly).
