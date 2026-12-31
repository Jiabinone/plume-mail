# Ticket: TempMail Hub 2.0 — Instant OTP Hero Banner, Lifecycle Filtering & Auto-Copy

## Goal
Upgrade `--view tempmail` with instant auto-copy on alias creation, alias search & lifecycle filtering (`All / Active / Expiring / Expired`), 1-click expired alias purge, live expiry countdowns, and a prominent Latest OTP Hero Banner in the detail pane.

## Scope & Owned Files
- New: `apple/Sources/PlumeModels/TempMailHubOrganizer.swift`
- New: `apple/Sources/PlumeModels/TempMailHubL10n.swift`
- New: `apple/Sources/PlumeApp/Views/TempMailHubControlsView.swift`
- New: `apple/Tests/PlumeModelsTests/TempMailHubOrganizerTests.swift`
- Edit (keep < 800 lines): `apple/Sources/PlumeApp/Views/TempMailView.swift`

## Acceptance Criteria
1. **Pure-Swift Organizer & Preferences**:
   - `TempMailHubOrganizer` accurately classifies `active` / `expiringSoon` (`<= 10m`) / `expired`, filters by query + lifecycle state, counts buckets, extracts the newest non-empty OTP message, and formats bilingual countdown strings.
   - `TempMailHubPreferencesStore` persists `autoCopyOnCreate` (default `true`) while remaining isolated in `--demo` mode.
2. **Atelier UI in `TempMailView`**:
   - Creation header includes a compact Auto-Copy toggle; when enabled, creating an alias automatically copies the newly created address and shows instant copied feedback.
   - Alias list includes search bar, lifecycle filter pills, live countdown updates, and a 1-click **Purge Expired** button when expired aliases exist.
   - `TempMailMessagesDetailView` pins a **Latest Verification Code** hero banner at the top whenever `store.tempMessages` contains an OTP code, with 1-click Copy and animated checkmark feedback.
   - Respects `accessibilityReduceMotion` and Light/Dark palettes cleanly in `--demo` mode.
3. **Localization & Verification**:
   - 100% EN/ZH key and format-placeholder parity verified by unit test in `TempMailHubOrganizerTests`.
   - `swift test --package-path apple --disable-xctest --filter TempMailHubOrganizerTests` passes.
   - `bash scripts/build-macos-app.sh --fast --install` builds cleanly and Zero-Hijack UI QA on `--view tempmail` passes `decision-gate`.
   - `bash scripts/check-file-lines.sh` passes with zero redline violations.
