# Menu Bar Quick Triage Actions & Interactive macOS Notification Center Actions

## Problem Statement

Plume Mail's native macOS presence—its Menu Bar popover (`MenuBarView`) and macOS Notification Center banners (`NotificationService`)—currently only supports passive previewing for regular mail:
1. In `MenuBarView`, unread mail rows only allow opening the main window. Users cannot triage incoming messages (Mark Read, Archive, Star) directly from the menu bar, nor switch between focused slices (Unread / VIP / Needs Reply) or mark all visible unread items read in one click.
2. In `NotificationService`, interactive notification actions (`UNNotificationAction`) are registered only for OTP codes (`PLUME_OTP`). Incoming mail notifications (`notifyNewMail`) and reminder notifications (`notifySnoozeExpired`, `notifyFollowUpDue`) have no action buttons, forcing users to switch context into the full app just to mark a newsletter read or archive a notification.

## Solution

Upgrade both native macOS touchpoints into full interactive triage surfaces without adding any third-party dependencies:
1. **Menu Bar Quick Triage (`MenuBarView` + `MenuBarTriageModels`)**: Add a segmented quick-filter bar (**Unread** / **VIP** / **Needs Reply**) with persisted user preference, inline hover/quick action buttons on each message row (**Mark Read**, **Archive**, **Star**), an instant **Mark All Read** action for the visible unread slice, and subtle confirmation feedback—all working seamlessly in `--demo` mode.
2. **Interactive macOS Notification Center Actions (`NotificationService` + `MainSplitView`)**: Register native `UNNotificationCategory` action sets for incoming mail (`PLUME_MAIL`: **Mark as Read**, **Archive**, **Star**) and reminders (`PLUME_REMINDER`: **Open**, **Snooze 1h**), attach them to `notifyNewMail`, `notifySnoozeExpired`, and `notifyFollowUpDue`, and wire deterministic background action dispatch in `MainSplitView` via `NotificationService.shared.onMailAction`.

## User Stories

1. As a busy macOS user, I want to hover over an unread email in the Plume Menu Bar popover and click **Mark Read**, **Archive**, or **Star** without opening the main window, so that I can clear quick items in 1 second.
2. As a power user, I want to switch the Menu Bar popover between **Unread**, **VIP**, and **Needs Reply** tabs (remembered across popover reopens), so that I can glance at high-priority mail from anywhere on my Mac.
3. As a user clearing a burst of notifications from the Menu Bar, I want a one-click **Mark All Read** button when unread items are visible, so that I can clear routine updates effortlessly.
4. As a user receiving a macOS Notification Center banner for a new email, I want native **Mark as Read**, **Archive**, and **Star** actions right on the notification banner, so that I can triage mail without losing focus in my editor or browser.
5. As a user receiving a Snooze Expired or Follow-Up Due reminder notification, I want a native **Snooze 1h** quick action right on the banner in addition to opening the thread, so that I can defer reminders cleanly.
6. As a user clicking an interactive notification action when the message is not currently in the active list filter, I want the action handler to safely resolve the message and execute the action (or gracefully no-op if already deleted) without crashing or activating the window unnecessarily.
7. As a bilingual user (English / Simplified Chinese), I want all Menu Bar triage tabs, tooltips, empty states, and Notification Center action button titles to be 100% localized in both languages.
8. As a developer or QA tester running `--demo`, I want the Menu Bar quick triage filters and actions to work immediately on demo messages in both Light and Dark modes.

## Implementation Decisions

- **Pure Swift Triage Filter & Action Models (`MenuBarTriageModels` in `PlumeModels`)**:
  - Define `MenuBarFilterTab` (`unread`, `vip`, `needsReply`) with persisted preference via `UserDefaults` (with injectable `UserDefaults` suite for clean unit testing).
  - Define pure helper `MenuBarTriageFilter.filter(messages:recentUnread:tab:limit:)` that deterministically slices messages for each tab (`unread` from `recentUnread`, `vip` where sender is VIP and unread/recent, `needsReply` where `needsReply == true`) and caps to 5 rows for compact popover ergonomics.
  - Define `MailNotificationAction` enum (`markRead`, `archive`, `star`, `snoozeOneHour`, `open`) and category/action identifier constants (`PLUME_MAIL`, `PLUME_REMINDER`, `MAIL_MARK_READ`, `MAIL_ARCHIVE`, `MAIL_STAR`, `REMINDER_SNOOZE_1H`) so routing logic is 100% unit-testable without requiring a live `UNUserNotificationCenter` bundle.
- **Interactive Notification Center (`NotificationService`)**:
  - Register three `UNNotificationCategory` entries in `configure(localeCode:)`: `PLUME_OTP` (existing), `PLUME_MAIL` (`MAIL_MARK_READ`, `MAIL_ARCHIVE`, `MAIL_STAR`), and `PLUME_REMINDER` (`REMINDER_SNOOZE_1H`).
  - Set `content.categoryIdentifier = "PLUME_MAIL"` in `notifyNewMail` and `"PLUME_REMINDER"` in `notifySnoozeExpired` / `notifyFollowUpDue`.
  - Add `var onMailAction: ((String, MailNotificationAction) -> Void)?` callback on `NotificationService` and route `didReceive response:` through a pure `NotificationActionRouter.resolve(actionIdentifier:userInfo:)` helper.
  - Wire `NotificationService.shared.onMailAction` in `MainSplitView` alongside `onOpenMessage`, dispatching to existing `AppStore` methods (`toggleRead`, `archiveMessage`, `toggleStar`, `snoozeMessage`, `openMessageInInbox`) without activating the main window for background triage actions.
- **Menu Bar Quick Triage UI (`MenuBarView`)**:
  - Add a compact Atelier segmented filter strip (`Unread` / `VIP` / `Needs Reply`) with per-tab counts and persisted selection.
  - Upgrade `MenuBarUnreadRow` with crisp inline hover action buttons (**Mark Read**, **Archive**, **Star**) using SF Symbols and accessible tooltips, while keeping the row click target opening the message in the main window.
  - Add a subtle inline "Mark All Read" header button when the `Unread` tab has visible items.
  - Display a clean localized empty state per tab when a slice is caught up.
- **Self-Contained EN/ZH Localization (`MenuBarNotificationL10n` in `PlumeModels`)**:
  - Dedicated EN/ZH localization table for all new Menu Bar triage and Notification Center action strings with 100% key and format-specifier parity verified by unit tests, avoiding edits to shared `Localizable.strings`.

## Testing Decisions

- **Swift Unit Tests (`MenuBarAndNotificationTests.swift`)**:
  - Test `MenuBarTriageFilter` across `unread`, `vip`, and `needsReply` tabs, ordering, limit capping, and empty inputs.
  - Test `MenuBarTriagePreferences` persistence using an isolated `UserDefaults(suiteName:)`.
  - Test `NotificationActionRouter.resolve` for all OTP, Mail (`MAIL_MARK_READ`, `MAIL_ARCHIVE`, `MAIL_STAR`), Reminder (`REMINDER_SNOOZE_1H`), default-tap (`UNNotificationDefaultActionIdentifier`), and malformed/missing `userInfo` cases.
  - Test 100% EN/ZH key and format-specifier parity in `MenuBarNotificationL10n`.
- **Visual UI QA**:
  - Verify Main window and Menu Bar / Atelier styling consistency in Light/Dark and EN/ZH via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Inline text-input reply inside macOS Notification Center (`UNTextInputNotificationAction` requiring full SMTP reply threading).
- Customizing notification sounds per account or per VIP sender.
- Menubar icon custom badge drawing beyond existing system symbol/count.

## Further Notes

- Zero third-party Swift dependencies; pure SwiftUI + UserNotifications + AppKit.
- Background notification actions (`Mark Read`, `Archive`, `Star`, `Snooze 1h`) must NOT call `NSApplication.shared.activate` so the user's current foreground app is never hijacked.
