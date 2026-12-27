import AppKit
import Foundation
import UserNotifications

@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private var isAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func configure() {
        guard isAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let copyOtp = UNNotificationAction(
            identifier: "COPY_OTP",
            title: "Copy Code",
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

    func notifyOtp(code: String, service: String?, subject: String) {
        guard isAppBundle else { return }
        let content = UNMutableNotificationContent()
        content.title = service.map { "\($0) Verification Code" } ?? "Verification Code"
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
