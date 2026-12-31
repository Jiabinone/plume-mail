# Focus Mode 2.0: Held Notifications Catch-Up & Batch Triage

## Problem Statement

When Focus Mode or Quiet Hours is active, Plume Mail defers non-breakthrough notifications into `FocusModeController.heldNotifications`. Today, the held-notifications section in `FocusModePopoverView` is a passive flat list: users can only click one item at a time to jump away from the popover, or click **Clear All** (which only empties the local queue without marking emails read or archiving them). After a 2-hour deep-work session or overnight Quiet Hours, heavy email users face a pile of mixed VIP, needs-reply, and routine updates with no fast way to triage them in place.

## Solution

Upgrade the Focus Mode popover's deferred queue into a tiered **Focus Catch-Up & Batch Triage** surface:

1. **Deterministic Tier Classification & Session Summary (`FocusCatchUpEngine`)**:
   - Classify each `HeldNotificationRecord` against VIP sender addresses and loaded `MessageSummary` metadata (`needsReply`, `isStarred`, `category`) into two actionable tiers:
     - **Priority** (`vip` sender, `needsReply`, or `isStarred`)
     - **Regular** (all other deferred notifications)
   - Sort deterministically: Priority first (newest first), then Regular (newest first).
   - Provide filter pills (`All`, `Priority`, `Regular`) with live counts and a compact catch-up summary badge (e.g. `4 held · 2 priority`).
   - Provide deterministic batch target helpers:
     - `markAllReadTargets(in:tier:)` — all visible held items in the active tier
     - `archiveRegularTargets(in:)` — all `.regular` held items (protecting `.priority` items from accidental batch archive)
   - Provide deterministic `--demo` held notifications (4 realistic bilingual items spanning VIP, Needs Reply, and regular updates) seeded strictly in memory when `--demo` is active and the queue is empty, never writing to `UserDefaults`.

2. **Inline Per-Row Triage & Batch Catch-Up UI (`FocusHeldTriageSectionView`)**:
   - Replace the flat held section in `FocusModePopoverView` with `FocusHeldTriageSectionView` (keeping `FocusModePopoverView.swift` well below the 800-line ceiling).
   - Each held row shows sender, tier badge (for Priority), subject, relative timestamp, and inline quick-action buttons on hover/focus:
     - **Mark Read** (`envelope.open`)
     - **Archive** (`archivebox`)
     - **Snooze 1h** (`clock`)
     - **Open** (`arrow.up.right`)
   - Executing any inline triage action calls the corresponding `AppStore` mutation (`setMessagesRead`, `archiveMessages`, `snoozeMessage`), removes the record from `FocusModeController`, and displays a brief inline confirmation pill.
   - Compact catch-up batch bar when items exist:
     - **Mark All Read** (marks visible tier items read via `AppStore` and removes them from held queue)
     - **Archive Regular** (archives `.regular` items only, keeping `.priority` items untouched)
     - **Clear** (dismisses held queue entries without mutating mailbox state)

3. **100% Bilingual Parity (`FocusCatchUpL10n`)**:
   - Self-contained EN / ZH-Hans localization table with unit-tested 100% key and format-placeholder parity.

## User Stories

1. As a deep-work user finishing a Focus session, I want held notifications separated into **Priority (VIP / Needs Reply)** and **Regular**, so I can handle urgent people first.
2. As a power user, I want inline **Mark Read**, **Archive**, and **Snooze 1h** buttons right on each held notification row, so I can clear routine interruptions without jumping out of my current context.
3. As a user returning from overnight Quiet Hours, I want a one-click **Archive Regular** button that clears non-priority notifications while protecting VIP and needs-reply emails.
4. As a reviewer inspecting `--demo` mode, I want realistic pre-seeded held notifications in memory so I can immediately test the catch-up deck without polluting real `UserDefaults`.

## Implementation Decisions

- **Pure-Swift Engine (`PlumeModels/FocusCatchUpEngine.swift`)**:
  - `FocusCatchUpTier`: `.priority`, `.regular`
  - `FocusCatchUpFilter`: `.all`, `.priority`, `.regular`
  - `FocusCatchUpItem`: wraps `HeldNotificationRecord` with `tier`, `isVip`, `needsReply`, `isStarred`, and optional `matchedSummary`
  - `FocusCatchUpSummary`: `totalCount`, `priorityCount`, `regularCount`
  - `FocusCatchUpEngine.classify(records:messages:vipAddresses:) -> [FocusCatchUpItem]`
  - `FocusCatchUpEngine.filter(_:by:) -> [FocusCatchUpItem]`
  - `FocusCatchUpEngine.summarize(_:) -> FocusCatchUpSummary`
  - `FocusCatchUpEngine.demoHeldNotifications(messages:now:) -> [HeldNotificationRecord]` (binds to real demo `MessageSummary` IDs when available so inline Mark Read / Archive / Open actions work end-to-end against the demo daemon!)
- **State Wiring (`PlumeApp/State/FocusModeController.swift`)**:
  - Add `removeHeldNotifications(ids: Set<String>)` and `seedDemoHeldIfNeeded(messages:isDemoMode:)` (in-memory only, gated by `isDemoMode`, never persisted to `UserDefaults`).
- **UI Architecture (`PlumeApp/Views/FocusHeldTriageSectionView.swift` + `FocusModePopoverView.swift`)**:
  - Extract the held section from `FocusModePopoverView.swift` into `FocusHeldTriageSectionView.swift`, passing `store: AppStore`, `controller: FocusModeController`, `localeCode: String`, and `onOpenMessage: (String) -> Void`.
  - Respect `accessibilityReduceMotion` and `PlumePalette` tokens (Light/Dark parity).
  - Zero third-party Swift dependencies.

## Testing Decisions

- **`FocusCatchUpEngineTests.swift`**:
  1. Tier classification: VIP sender, `needsReply`, and `isStarred` classify as `.priority`; normal notifications classify as `.regular`; deterministic ordering (priority first, newest first within tier).
  2. Filtering & summary counts across `.all`, `.priority`, and `.regular`.
  3. Batch target selection: `archiveRegularTargets` excludes `.priority` items; `markAllReadTargets` respects active filter.
  4. Demo seeding: binds to available demo message IDs deterministically and handles empty input gracefully.
  5. 100% EN / ZH-Hans `FocusCatchUpL10n` key and format-placeholder parity.
