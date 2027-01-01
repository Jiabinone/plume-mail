import AppKit
import Foundation
import PlumeModels
import PlumeTriageKit
import UserNotifications

package enum NotificationTestResult: Sendable, Equatable {
    case sent
    case denied
    case failed(String)
}

package struct DeliveredNotificationSnapshot: Sendable, Equatable {
    package let identifier: String
    package let otpCode: String?

    package init(
        identifier: String,
        otpCode: String?
    ) {
        self.identifier = identifier
        self.otpCode = otpCode
    }
}

package protocol NotificationCenterClient: AnyObject, Sendable {
    func setDelegate(_ delegate: UNUserNotificationCenterDelegate?)
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func requestAuthorization(
        options: UNAuthorizationOptions,
        completionHandler: @escaping @Sendable (Bool, Error?) -> Void
    )
    func authorizationStatus() async -> UNAuthorizationStatus
    func add(_ request: UNNotificationRequest) async throws
    func add(_ request: UNNotificationRequest)
    func deliveredNotifications() async -> [DeliveredNotificationSnapshot]
    func removeDeliveredNotifications(withIdentifiers identifiers: [String])
}

private final class SystemNotificationCenterClient: NotificationCenterClient, Sendable {
    func setDelegate(_ delegate: UNUserNotificationCenterDelegate?) {
        UNUserNotificationCenter.current().delegate = delegate
    }

    func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: options)
    }

    func requestAuthorization(
        options: UNAuthorizationOptions,
        completionHandler: @escaping @Sendable (Bool, Error?) -> Void
    ) {
        UNUserNotificationCenter.current().requestAuthorization(
            options: options,
            completionHandler: completionHandler
        )
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }

    func add(_ request: UNNotificationRequest) {
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    func deliveredNotifications() async -> [DeliveredNotificationSnapshot] {
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        return delivered.map {
            DeliveredNotificationSnapshot(
                identifier: $0.request.identifier,
                otpCode: $0.request.content.userInfo["otp_code"] as? String
            )
        }
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}

@MainActor
package final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    package static let shared = NotificationService()

    package var onOpenMessage: ((String) -> Void)?
    package var onMailAction: ((String, MailNotificationAction) -> Void)?

    private let injectedCenterClient: (any NotificationCenterClient)?
    private let isAppBundleProvider: @Sendable () -> Bool
    private var systemCenterClient: SystemNotificationCenterClient?

    package init(
        centerClient: (any NotificationCenterClient)? = nil,
        isAppBundleProvider: @escaping @Sendable () -> Bool = {
            Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
        }
    ) {
        self.injectedCenterClient = centerClient
        self.isAppBundleProvider = isAppBundleProvider
        super.init()
    }

    private func activeCenter() -> (any NotificationCenterClient)? {
        guard isAppBundleProvider() else { return nil }
        if let injectedCenterClient {
            return injectedCenterClient
        }
        let system = systemCenterClient ?? SystemNotificationCenterClient()
        systemCenterClient = system
        return system
    }

    package func configure(localeCode: String = AppLanguage.system.resolveLocaleCode()) {
        guard let center = activeCenter() else { return }
        center.setDelegate(self)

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

    private nonisolated static func removeDeliveredOtpNotifications(
        matchingCode trimmed: String,
        center: any NotificationCenterClient
    ) async {
        let delivered = await center.deliveredNotifications()
        let matching = delivered
            .filter { $0.otpCode == trimmed }
            .map(\.identifier)
        if !matching.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: matching)
        }
    }

    package func authorizationStatus() async -> UNAuthorizationStatus {
        guard let center = activeCenter() else { return .notDetermined }
        return await center.authorizationStatus()
    }

    package func requestAuthorization() async -> UNAuthorizationStatus {
        guard let center = activeCenter() else { return .notDetermined }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        return await authorizationStatus()
    }

    package func openSystemNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    package func sendTestNotification(localeCode: String) async -> NotificationTestResult {
        guard let center = activeCenter() else {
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
            try await center.add(req)
            return .sent
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    package func notifyOtp(
        code: String,
        service: String?,
        subject: String,
        messageId: String? = nil,
        localeCode: String = AppLanguage.system.resolveLocaleCode(),
        accountId: String? = nil,
        senderAddress: String? = nil,
        category: MailCategory = .primary
    ) {
        let decision = FocusModeController.shared.shouldDeliverNotification(isVip: false, isOtp: true)
        let resolvedSender: String
        if let trimmed = service?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
            resolvedSender = trimmed
        } else {
            resolvedSender = L10n.string("otp.title", localeCode: localeCode)
        }
        let evalInput = NotificationEvalInput(
            accountId: accountId,
            senderAddress: senderAddress,
            senderName: resolvedSender,
            subject: subject,
            snippet: subject,
            category: category,
            isVip: false,
            isOtp: true,
            otpCode: code,
            localeCode: localeCode
        )
        let eval = NotificationRulesStore.shared.evaluate(evalInput, focusDecision: decision)
        if eval.shouldHoldInFocus {
            FocusModeController.shared.recordHeldNotification(
                messageId: messageId ?? "otp-\(code)",
                senderName: resolvedSender,
                subject: subject
            )
            return
        }
        guard eval.shouldNotify else { return }
        guard let center = activeCenter() else { return }
        let content = UNMutableNotificationContent()
        content.title = eval.rendered.title
        content.subtitle = eval.rendered.subtitle
        content.body = eval.rendered.body
        content.sound = eval.shouldPlaySound ? .default : nil
        content.categoryIdentifier = NotificationCategoryIdentifier.otp
        content.userInfo = ["otp_code": code]
        let req = UNNotificationRequest(identifier: "otp-\(code)", content: content, trigger: nil)
        center.add(req)
    }

    package func dismissOtpNotifications(forCode code: String) {
        guard let center = activeCenter() else { return }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: ["otp-\(trimmed)"])
        Task.detached(priority: .utility) {
            await Self.removeDeliveredOtpNotifications(matchingCode: trimmed, center: center)
        }
    }

    package func notifyNewMail(
        messageId: String,
        from: String,
        subject: String,
        snippet: String,
        isVip: Bool = false,
        isOtp: Bool = false,
        accountId: String? = nil,
        senderAddress: String? = nil,
        category: MailCategory = .primary,
        localeCode: String = AppLanguage.system.resolveLocaleCode()
    ) {
        let decision = FocusModeController.shared.shouldDeliverNotification(isVip: isVip, isOtp: isOtp)
        let evalInput = NotificationEvalInput(
            accountId: accountId,
            senderAddress: senderAddress,
            senderName: from,
            subject: subject,
            snippet: snippet,
            category: category,
            isVip: isVip,
            isOtp: isOtp,
            otpCode: nil,
            localeCode: localeCode
        )
        let eval = NotificationRulesStore.shared.evaluate(evalInput, focusDecision: decision)
        if eval.shouldHoldInFocus {
            FocusModeController.shared.recordHeldNotification(
                messageId: messageId,
                senderName: from,
                subject: subject
            )
            return
        }
        guard eval.shouldNotify else { return }
        guard let center = activeCenter() else { return }
        let content = UNMutableNotificationContent()
        content.title = eval.rendered.title
        content.subtitle = eval.rendered.subtitle
        content.body = eval.rendered.body
        content.sound = eval.shouldPlaySound ? .default : nil
        content.categoryIdentifier = NotificationCategoryIdentifier.mail
        content.threadIdentifier = "plume-inbox"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "mail-\(messageId)", content: content, trigger: nil)
        center.add(req)
    }

    package func notifySnoozeExpired(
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
        guard let center = activeCenter() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = resolvedSubject
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryIdentifier.reminder
        content.threadIdentifier = "plume-reminders"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "snooze-\(messageId)", content: content, trigger: nil)
        center.add(req)
    }

    package func notifyFollowUpDue(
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
        guard let center = activeCenter() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = L10n.format("notification.follow_up_due.body", localeCode: localeCode, resolvedSubject)
        content.sound = .default
        content.categoryIdentifier = NotificationCategoryIdentifier.reminder
        content.threadIdentifier = "plume-reminders"
        content.userInfo = ["message_id": messageId]
        let req = UNNotificationRequest(identifier: "followup-\(messageId)", content: content, trigger: nil)
        center.add(req)
    }

    package func dispatchRoute(_ route: NotificationRouteResult, notificationIdentifier: String) {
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
            if !action.activatesApplication, let center = activeCenter() {
                center.removeDeliveredNotifications(withIdentifiers: [notificationIdentifier])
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

    package nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    package nonisolated func userNotificationCenter(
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
