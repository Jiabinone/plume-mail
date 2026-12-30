# Frequent Contact Autocomplete & Crash-Safe Offline Draft Recovery in Compose

## Problem Statement

Heavy email users spend significant time in the Compose window addressing frequent collaborators and drafting long messages:
1. Currently, typing into the `To`, `Cc`, or `Bcc` recipient chip fields in Compose offers no contact autocomplete—users must remember and manually type full email addresses every time.
2. While Compose autosaves drafts to the daemon every 2.5 seconds, if the daemon is temporarily unreachable, the app crashes, or a compose window closes unexpectedly before remote draft persistence completes, unsent text can be lost or collide silently with a newer remote draft.

## Solution

Deliver two tightly cohesive Compose productivity upgrades built purely in Swift (`PlumeModels` + Compose SwiftUI views, zero third-party dependencies):
1. **Frequent Contact Autocomplete**: A local, privacy-preserving contact index (`ContactAutocompleteStore`) that mines contacts from loaded mailbox messages and remembers sent recipients with recency-weighted frequency and favorite pinning. Typing in `To`, `Cc`, or `Bcc` opens a fast, keyboard-first Atelier autocomplete popover (`↑`/`↓`, `↩`/`Tab`, `Esc`, click, pin toggle).
2. **Crash-Safe Offline Draft Recovery & Conflict Guard**: A local snapshot store (`LocalDraftRecoveryStore`, respecting `PLUME_HOME` for clean isolation) that persists active unsent compose drafts locally, clears snapshots on send/discard, and presents a clean Atelier recovery banner (`DraftRecoveryBannerView`) when an unrecovered local snapshot or remote-draft timestamp conflict is detected.

## User Stories

1. As a daily email user, I want typing a partial name, email prefix, or domain in `To`/`Cc`/`Bcc` to show matching frequent contacts immediately, so that I never have to type full email addresses manually.
2. As a keyboard-first user, I want to navigate autocomplete suggestions with `↑`/`↓`, accept with `Return` or `Tab`, and dismiss with `Esc`, so that addressing recipients never requires lifting my hands from the keyboard.
3. As a user with recurring key collaborators, I want to pin favorite contacts in the autocomplete popover so they always rank at the top of matching suggestions.
4. As a user corresponding in both Chinese and English, I want contact search to match both ASCII email addresses and CJK/Unicode display names case-insensitively.
5. As a user who already added a recipient chip, I want already-selected addresses to be excluded from the autocomplete dropdown, so that I do not accidentally duplicate recipients.
6. As a user drafting an important email when my Mac restarts or the daemon disconnects, I want my unsent draft (recipients, subject, body, account) to be automatically snapshotted locally, so that my writing is never lost.
7. As a user reopening Compose after an interrupted session, I want a clear non-blocking recovery banner showing when the snapshot was saved and a concise preview/character count, with one-click **Restore** or **Discard** actions.
8. As a user editing a draft whose remote version was updated more recently on another device, I want the recovery banner to warn me of the conflict before overwriting, so that I can make an informed choice.
9. As a bilingual user (English / Simplified Chinese), I want every autocomplete hint, empty state, and draft recovery message localized cleanly in both languages.
10. As a user or QA tester running `--demo`, I want contact autocomplete to populate immediately from demo messages and draft recovery to work cleanly inside the isolated `PLUME_HOME` directory without touching real user data.

## Implementation Decisions

- **Local Contact Autocomplete Engine (`ContactAutocompleteStore` in `PlumeModels`)**:
  - Model `ContactSuggestion` (`email`, `displayName`, `interactionCount`, `lastUsedTs`, `isPinned`, `source`).
  - Normalize emails (lowercased, trimmed) and deduplicate while preserving the richest non-empty display name.
  - Ingestion: `ingestMessages(_ messages: [MessageSummary])` mines `from` and `to`/`cc` addresses; `recordSentRecipients(_ addresses: [String], now:)` increments interaction counts and updates `lastUsedTs`.
  - Ranking: `search(query:excluding:limit:)` ranks `isPinned` first, then exact/prefix email or display-name matches, then substring/domain matches, tie-breaking by recency-weighted frequency (`interactionCount` + recency boost).
  - Persistence: stores learned/pinned contact stats in a `PLUME_HOME`-aware JSON file (falling back to Application Support) so tests and `--demo` runs stay completely isolated.
- **Crash-Safe Local Draft Recovery (`LocalDraftRecoveryStore` in `PlumeModels`)**:
  - Model `LocalDraftSnapshot` (`sessionKey`, `accountId`, `to`, `cc`, `bcc`, `subject`, `body`, `updatedAtTs`, `remoteDraftId`, `remoteDraftUpdatedAtTs`).
  - Debounced local snapshot save on compose edits (only when draft has meaningful content: non-empty recipients, subject, or body).
  - Conflict detection helper: compares `snapshot.updatedAtTs` against `remoteDraftUpdatedAtTs` to classify `.recoverable` vs `.remoteNewerConflict`.
  - Automatically clears snapshot upon successful send or explicit user discard.
  - Respects `PLUME_HOME` environment variable for storage path so isolated QA/test runs never touch real user drafts.
- **Compose UI Integration (`ComposeWindowView`, `ContactAutocompletePopoverView`, `DraftRecoveryBannerView`)**:
  - Upgrade `PlumeRecipientField` to display `ContactAutocompletePopoverView` inline/anchored when typing a non-empty recipient query, supporting keyboard selection (`↑`/`↓`/`↩`/`Tab`/`Esc`), hover highlight, avatar initials, interaction badge, and favorite pin toggle.
  - Render `DraftRecoveryBannerView` at the top of the compose body area whenever a recoverable snapshot or conflict is present, with Restore and Discard buttons and accessible dark/light contrast.
  - Ensure Compose footer controls (including the Follow-up checkbox) stay cleanly single-line with `fixedSize(horizontal: true, vertical: false)` so they do not wrap vertically at default 660px window width.
- **Self-Contained EN/ZH Localization (`ComposeProductivityL10n` in `PlumeModels`)**:
  - Dedicated EN/ZH localization table with 100% key and format-specifier parity verified by unit tests, avoiding edits to shared `Localizable.strings`.

## Testing Decisions

- **Swift Unit Tests (`ComposeProductivityTests.swift`)**:
  - Verify contact ingestion, email deduplication, display-name preservation, CJK + ASCII prefix/domain matching, exclusion of already-added recipients, pinned-contact priority, and frequency/recency ranking.
  - Verify `LocalDraftRecoveryStore` save/load/clear round-trips in a temporary `PLUME_HOME`, empty-draft suppression, and `.remoteNewerConflict` detection.
  - Verify 100% EN/ZH key and format-specifier parity in `ComposeProductivityL10n`.
- **Visual UI QA**:
  - Verify Compose window in Light/Dark and EN/ZH via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Syncing contacts with macOS Contacts.app / CardDAV or Google/Microsoft People APIs.
- Server-side Send-As alias verification workflows (deferred to a future backend spec).
- Rich HTML WYSIWYG editor replacement.

## Further Notes

- Zero third-party Swift dependencies; pure SwiftUI + Foundation + AppKit.
- Must never pollute user `UserDefaults` or `~/Library/Application Support` when `PLUME_HOME` is set.
