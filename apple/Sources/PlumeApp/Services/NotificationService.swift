import AppKit
import Foundation
import PlumeModels
import UserNotifications

enum NotificationTestResult: Sendable, Equatable {
    case sent
    case denied
    case failed(String)
}

@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    var onOpenMessage: ((String) -> Void)?
    var onMailAction: ((String, MailNotificationAction) -> Void)?

    private var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func configure(localeCode: String = AppLanguage.system.resolveLocaleCode()) {
        guard isAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let pasteOtp = UNNotificationAction(
            identifier: NotificationActionIdentifier.pasteOtp,
            title: L10n.string("action.paste_code", localeCode: localeCode),
            options: []
        )
        let copyOtp = UNNotificationAction(
            identifier: NotificationActionIdentifier.copyOtp,
            title: L10n.string("action.copy_code", localeCode: localeCode),
            options: []
        )
        let otpCategory = UNNotificationCategory(
            identifier: NotificationCategoryIdentifier.otp,
            actions: [pasteOtp, copyOtp],
            intentIdentifiers: []
        )

        let mailMarkRead = UNNotificationAction(
            identifier: NotificationActionIdentifier.mailMarkRead,
            title: MenuBarNotificationL10n.string("notification.action.mark_read", localeCode: localeCode),
            options: []
        )
        let mailArchive = UNNotificationAction(
            identifier: NotificationActionIdentifier.mailArchive,
            title: MenuBarNotificationL10n.string("notification.action.archive", localeCode: localeCode),
            options: []
        )
        let mailStar = UNNotificationAction(
            identifier: NotificationActionIdentifier.mailStar,
            title: MenuBarNotificationL10n.string("notification.action.star", localeCode: localeCode),
            options: []
        )
        let mailCategory = UNNotificationCategory(
            identifier: NotificationCategoryIdentifier.mail,
            actions: [mailMarkRead, mailArchive, mailStar],
            intentIdentifiers: []
        )

        let snoozeOneHour = UNNotificationAction(
            identifier: NotificationActionIdentifier.reminderSnooze1h,
            title: MenuBarNotificationL10n.string("notification.action.snooze_1h", localeCode: localeCode),
            options: []
        )
        let reminderCategory = UNNotificationCategory(
            identifier: NotificationCategoryIdentifier.reminder,
            actions: [snoozeOneHour],
            intentIdentifiers: []
        )

        center.setNotificationCategories([otpCategory, mailCategory, reminderCategory])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    private nonisolated static func fetchAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    private nonisolated static func removeDeliveredOtpNotifications(matchingCode trimmed: String) async {
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        let matching = delivered
            .filter { ($0.request.content.userInfo["otp_code"] as? String) == trimmed }
            .map(\.request.identifier)
        if !matching.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: matching)
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        guard isAppBundle else { return .notDetermined }
        return await Self.fetchAuthorizationStatus()
    }

    func requestAuthorization() async -> UNAuthorizationStatus {
        guard isAppBundle else { return .notDetermined }
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return await authorizationStatus()
    }

    func openSystemNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func sendTestNotification(localeCode: String) async -> NotificationTestResult {
        guard isAppBundle else {
            return .failed("Not running from .app bundle")
        }
        var status = await authorizationStatus()
        if status == .notDetermined {
            status = await requestAuthorization()
        }
        guard status == .authorized || status == .provisional else {
            return .denied
        }
        let content = UNMutableNotificationContent()
        content.title = L10n.string("settings.notifications.test_title", localeCode: localeCode)
        content.body = L10n.string("settings.notifications.test_body", localeCode: localeCode)
        content.sound = .default
        let req = UNNotificationRequest(identifier: "test-\(UUID().uuidString)", content: content, trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(req)
            return .sent
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func notifyOtp(
        code: String,
        service: String?,
        subject: String,
        messageId: String? = nil,
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        let decision = FocusModeController.shared.shouldDeliverNotification(isVip: false, isOtp: true)
        if case .hold = decision {
            let resolvedSender: String
            if let trimmed = service?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                resolvedSender = trimmed
            } else {
                resolvedSender = L10n.string("otp.title", localeCode: localeCode)
            }
            FocusModeController.shared.recordHeldNotification(
                messageId: messageId ?? "otp-\(code)",
                senderName: resolvedSender,
                subject: subject
            )
            return
        }
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = service.map { L10n.format("otp.banner_service", localeCode: localeCode, $0) }
            ?? L10n.string("otp.title", localeCode: localeCode)
        content.subtitle = code
        content.body = subject
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryIdentifier.otp
        content.userInfo = ["otp_code": code]
        let req = UNNotificationRequest(identifier: "otp-\(code)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func dismissOtpNotifications(forCode code: String) {
        guard isAppBundle else { return }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: ["otp-\(trimmed)"])
        Task.detached(priority: .utility) {
            await Self.removeDeliveredOtpNotifications(matchingCode: trimmed)
        }
    }

    func notifyNewMail(
        messageId: String,
        from: String,
        subject: String,
        snippet: String,
        isVip: Bool = false,
        isOtp: Bool = false
    ) {
        let decision = FocusModeController.shared.shouldDeliverNotification(isVip: isVip, isOtp: isOtp)
        if case .hold = decision {
            FocusModeController.shared.recordHeldNotification(
                messageId: messageId,
                senderName: from,
                subject: subject
            )
            return
        }
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = from
        content.subtitle = subject
        content.body = snippet
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryIdentifier.mail
        content.threadIdentifier = "plume-inbox"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "mail-\(messageId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func notifySnoozeExpired(
        messageId: String,
        subject: String?,
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        let title = L10n.string("notification.snooze_expired.title", localeCode: localeCode)
        let resolvedSubject: String
        if let trimmed = subject?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            resolvedSubject = trimmed
        } else {
            resolvedSubject = L10n.string("common.no_subject", localeCode: localeCode)
        }
        let decision = FocusModeController.shared.shouldDeliverNotification(isVip: false, isOtp: false)
        if case .hold = decision {
            FocusModeController.shared.recordHeldNotification(
                messageId: messageId,
                senderName: title,
                subject: resolvedSubject
            )
            return
        }
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = resolvedSubject
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryIdentifier.reminder
        content.threadIdentifier = "plume-reminders"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "snooze-\(messageId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func notifyFollowUpDue(
        messageId: String,
        subject: String,
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        let title = L10n.string("notification.follow_up_due.title", localeCode: localeCode)
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSubject = trimmedSubject.isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : trimmedSubject
        let decision = FocusModeController.shared.shouldDeliverNotification(isVip: false, isOtp: false)
        if case .hold = decision {
            FocusModeController.shared.recordHeldNotification(
                messageId: messageId,
                senderName: title,
                subject: resolvedSubject
            )
            return
        }
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = L10n.format("notification.follow_up_due.body", localeCode: localeCode, resolvedSubject)
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryIdentifier.reminder
        content.threadIdentifier = "plume-reminders"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "followup-\(messageId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    private func dispatchRoute(_ route: NotificationRouteResult, notificationIdentifier: String) {
        switch route {
        case .otpPaste(let code):
            Task { @MainActor in
                let result = await OtpAutoPasteService.shared.pasteCodeIntoActiveApp(
                    code,
                    restoreClipboard: true,
                    waitForModifierRelease: false,
                    initialDelayMs: 140
                )
                if result == .needsAccessibilityPermission {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    OtpAutoPasteService.shared.requestAccessibilityPrompt()
                }
            }

        case .otpCopy(let code):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)

        case .mail(let messageId, let action):
            if !action.activatesApplication && isAppBundle {
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [notificationIdentifier])
            }
            if let onMailAction {
                onMailAction(messageId, action)
            } else if action == .open {
                onOpenMessage?(messageId)
            }

        case .none:
            break
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let route = NotificationActionRouter.resolve(
            actionIdentifier: response.actionIdentifier,
            userInfo: response.notification.request.content.userInfo
        )
        let notificationIdentifier = response.notification.request.identifier
        Task { @MainActor in
            NotificationService.shared.dispatchRoute(route, notificationIdentifier: notificationIdentifier)
        }
        completionHandler()
    }
}
