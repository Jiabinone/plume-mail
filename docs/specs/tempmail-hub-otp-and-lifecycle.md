# TempMail Hub 2.0: Instant OTP Hero Banner, Lifecycle Filtering, Auto-Copy & Expired Sweep

## Problem Statement

Plume Mail's built-in TempMail Hub (`--view tempmail`) lets users generate disposable Cloudflare Email Worker aliases directly inside the native app. However, during real-world signup and verification flows, users still hit four daily friction points:
1. Creating an alias requires a second click to copy the newly generated email address before pasting it into a signup form.
2. Users with many aliases cannot search by address/note or filter by lifecycle state (`Active`, `Expiring Soon`, `Expired`), nor purge expired aliases in one click.
3. Expiry badges do not refresh live while the view stays open.
4. When a verification email arrives at a disposable alias, users must scan down the message cards instead of seeing the latest OTP code highlighted at the top with a 1-click Copy action.

## Solution

Upgrade `TempMailView` with a zero-dependency pure-Swift organizer (`TempMailHubOrganizer`), self-contained EN/ZH localization (`TempMailHubL10n`), and cohesive Atelier controls (`TempMailHubControlsView`):
1. **Auto-Copy on Create**: Compact toggle in the creation header (persisted in `UserDefaults`, isolated in `--demo` mode) that immediately copies the newly generated alias address to the clipboard and shows a crisp copied confirmation pill.
2. **Search, Lifecycle Filter & Expired Sweep**: Compact search input (matching alias address or note case-insensitively) plus lifecycle filter pills (`All`, `Active`, `Expiring`, `Expired`) with live counts, and a 1-click **Purge Expired** button that deletes all expired aliases cleanly when present.
3. **Live Ticking Countdown**: Periodic `TimelineView(.periodic(from: .now, by: 30))` refresh so remaining time (`42m left`, `3m left`, `Expired`) and urgency styling stay accurate without manual reload.
4. **Latest OTP Hero Banner**: At the top of `TempMailMessagesDetailView`, whenever any message under the selected alias has an extracted `otpCode`, render an Atelier OTP Hero Card displaying the newest verification code in bold monospaced digits, sender/subject context, and a 1-click **Copy Code** button with instant checkmark feedback.

## User Stories

1. As a user signing up for a new service, I want generating a temporary alias to automatically copy the new address to my clipboard so I can immediately `⌘V` into the website form.
2. As a user managing multiple disposable aliases, I want to search aliases by note or address and filter by `All / Active / Expiring / Expired` so I can find the right alias instantly.
3. As a user keeping my TempMail list tidy, I want a 1-click **Purge Expired** action that removes all expired aliases in one step.
4. As a user waiting for a signup verification code, I want the newest OTP code for the selected alias pinned in a prominent hero banner at the top of the detail pane with 1-click copy.
5. As a bilingual user inspecting `--view tempmail` in Light/Dark and EN/ZH, I want all controls, filter pills, countdown labels, and OTP hero text to have 100% EN/ZH parity with zero clipping.

## Implementation Decisions

- **Pure-Swift Organizer (`apple/Sources/PlumeModels/TempMailHubOrganizer.swift`)**:
  - Define `TempAliasLifecycleState` (`active`, `expiringSoon` for `0 < remaining <= 600s`, `expired` for `remaining <= 0`) and `TempAliasFilter` (`all`, `active`, `expiringSoon`, `expired`).
  - Implement pure `TempMailHubOrganizer.lifecycleState(for:nowTs:)`, `filter(_:query:filter:nowTs:)` (case-insensitive match on `address` and `note`, sorted active-first then `createdAtTs DESC`), `expiredAliases(in:nowTs:)`, `counts(for:nowTs:)`, `latestOtpMessage(in:)` (picks newest message with non-empty trimmed `otpCode`), and `countdownText(expiresAtTs:nowTs:localeCode:)`.
  - Implement `TempMailHubPreferencesStore` (injectable `UserDefaults`, defaulting `autoCopyOnCreate = true`, never writing to `.standard` when `demoMode` is active).
- **Self-Contained L10n (`apple/Sources/PlumeModels/TempMailHubL10n.swift`)**:
  - 100% EN/ZH key and format-specifier parity without modifying `Localizable.strings`.
- **Atelier UI (`apple/Sources/PlumeApp/Views/TempMailHubControlsView.swift` + `TempMailView.swift`)**:
  - Add `TempMailSearchAndFilterBar` (search capsule, lifecycle filter pills, expired sweep button) and `TempMailLatestOtpBanner` (monospaced OTP hero card with 1-click Copy & checkmark feedback).
  - Keep `TempMailView.swift` well under the 800-line redline by delegating all new UI sections to `TempMailHubControlsView.swift`.
  - Respect `accessibilityReduceMotion` and Light/Dark `PlumePalette`.

## Testing Decisions

- **Swift Unit Tests (`apple/Tests/PlumeModelsTests/TempMailHubOrganizerTests.swift`)**:
  - Test `lifecycleState` boundaries (`601s` active, `600s` expiringSoon, `1s` expiringSoon, `0s` and `-5s` expired).
  - Test search filtering (by address, by note, case-insensitive, CJK notes) combined with lifecycle filters and deterministic ordering.
  - Test `expiredAliases` and `counts` aggregation.
  - Test `latestOtpMessage` picking the newest non-empty OTP and ignoring whitespace-only or nil codes.
  - Test `TempMailHubPreferencesStore` persistence with isolated `UserDefaults` and `--demo` isolation.
  - Test `TempMailHubL10n` 100% EN/ZH key & placeholder parity.
- **Visual QA**: Zero-Hijack Peekaboo capture of `--view tempmail` in `--demo` mode across Light/Dark & EN/ZH, scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Modifying Rust daemon `tempmail.*` RPCs or Cloudflare Worker script.
- Editing `AppStore.swift` or `Localizable.strings`.
