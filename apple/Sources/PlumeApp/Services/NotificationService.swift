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

    private var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func configure(localeCode: String = AppLanguage.system.resolveLocaleCode()) {
        guard isAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let pasteOtp = UNNotificationAction(
            identifier: "PASTE_OTP",
            title: L10n.string("action.paste_code", localeCode: localeCode),
            options: []
        )
        let copyOtp = UNNotificationAction(
            identifier: "COPY_OTP",
            title: L10n.string("action.copy_code", localeCode: localeCode),
            options: []
        )
        let otpCategory = UNNotificationCategory(
            identifier: "PLUME_OTP",
            actions: [pasteOtp, copyOtp],
            intentIdentifiers: []
        )
        center.setNotificationCategories([otpCategory])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        guard isAppBundle else { return .notDetermined }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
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

    func notifyOtp(code: String, service: String?, subject: String, localeCode: String = AppLanguage.system.resolveLocaleCode()) {
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = service.map { L10n.format("otp.banner_service", localeCode: localeCode, $0) }
            ?? L10n.string("otp.title", localeCode: localeCode)
        content.subtitle = code
        content.body = subject
        content.sound = .default
        content.categoryIdentifier = "PLUME_OTP"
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
        Task { @MainActor in
            let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
            let matching = delivered
                .filter { ($0.request.content.userInfo["otp_code"] as? String) == trimmed }
                .map(\.request.identifier)
            if !matching.isEmpty {
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: matching)
            }
        }
    }

    func notifyNewMail(messageId: String, from: String, subject: String, snippet: String) {
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = from
        content.subtitle = subject
        content.body = snippet
        content.sound = .default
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
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = L10n.string("notification.snooze_expired.title", localeCode: localeCode)
        let resolvedSubject = (subject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? subject!
            : L10n.string("common.no_subject", localeCode: localeCode)
        content.body = resolvedSubject
        content.sound = .default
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
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = L10n.string("notification.follow_up_due.title", localeCode: localeCode)
        let resolvedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : subject
        content.body = L10n.format("notification.follow_up_due.body", localeCode: localeCode, resolvedSubject)
        content.sound = .default
        content.threadIdentifier = "plume-reminders"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "followup-\(messageId)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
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
        let userInfo = response.notification.request.content.userInfo
        if response.actionIdentifier == "PASTE_OTP",
           let code = userInfo["otp_code"] as? String {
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
        } else if response.actionIdentifier == "COPY_OTP",
           let code = userInfo["otp_code"] as? String {
            Task { @MainActor in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
            }
        } else if let msgId = userInfo["message_id"] as? String {
            Task { @MainActor in
                NotificationService.shared.onOpenMessage?(msgId)
            }
        }
        completionHandler()
    }
}
