# 01: Menu Bar Quick Triage Actions & Interactive macOS Notification Center Actions

**What to build:** End-to-end native macOS quick triage in `MenuBarView` (persisted Unread / VIP / Needs Reply tabs, inline Mark Read / Archive / Star hover actions, and Mark All Read) paired with interactive macOS Notification Center categories and background action routing in `NotificationService` and `MainSplitView`, backed by `PlumeModels` and self-contained EN/ZH localization.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `MenuBarTriageModels` in `PlumeModels` provides `MenuBarFilterTab`, `UserDefaults`-backed `MenuBarTriagePreferences`, deterministic `MenuBarTriageFilter`, and testable `MailNotificationAction` / `NotificationActionRouter` helpers.
- [ ] `MenuBarView` renders the compact Atelier segmented filter strip (`Unread` / `VIP` / `Needs Reply`), inline hover quick-triage actions (`Mark Read`, `Archive`, `Star`) on each row, a `Mark All Read` button for visible unread items, and localized empty states—working immediately in `--demo` mode.
- [ ] `NotificationService` registers localized `PLUME_MAIL` (`Mark as Read`, `Archive`, `Star`) and `PLUME_REMINDER` (`Snooze 1h`) `UNNotificationCategory` action sets, tags `notifyNewMail`, `notifySnoozeExpired`, and `notifyFollowUpDue`, and routes action responses through `NotificationActionRouter` to `onMailAction`.
- [ ] `MainSplitView` wires `NotificationService.shared.onMailAction` to existing `AppStore` actions (`toggleRead`, `archiveMessage`, `toggleStar`, `snoozeMessage`, `openMessageInInbox`) without hijacking foreground focus on background triage actions.
- [ ] `MenuBarNotificationL10n` provides 100% EN/ZH localization parity verified by unit tests.
- [ ] Swift unit tests (`MenuBarAndNotificationTests.swift`) and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass.
