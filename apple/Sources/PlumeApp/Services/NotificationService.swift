import AppKit
import Foundation
import PlumeModels
import UserNotifications

@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func configure(localeCode: String = AppLanguage.system.resolveLocaleCode()) {
        guard isAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let copyOtp = UNNotificationAction(
            identifier: "COPY_OTP",
            title: L10n.string("action.copy_code", localeCode: localeCode),
            options: []
        )
        let otpCategory = UNNotificationCategory(
            identifier: "PLUME_OTP",
            actions: [copyOtp],
            intentIdentifiers: []
        )
        center.setNotificationCategories([otpCategory])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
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
        let req = UNNotificationRequest(identifier: "otp-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func notifyNewMail(from: String, subject: String, snippet: String) {
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = from
        content.subtitle = subject
        content.body = snippet
        content.sound = .default
        let req = UNNotificationRequest(identifier: "mail-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.actionIdentifier == "COPY_OTP",
           let code = response.notification.request.content.userInfo["otp_code"] as? String {
            Task { @MainActor in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
            }
        }
        completionHandler()
    }
}
