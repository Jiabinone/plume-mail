import Foundation
import Testing
import UserNotifications
import PlumeModels
@testable import PlumeAppCore
import PlumeTriageKit
@testable import PlumeApp

private enum MockNotificationError: LocalizedError {
    case deliveryFailed

    var errorDescription: String? {
        "Simulated notification delivery failure"
    }
}

private final class MockNotificationCenterClient: NotificationCenterClient, @unchecked Sendable {
    private let lock = NSLock()

    private weak var _delegate: (any UNUserNotificationCenterDelegate)?
    private var _categories: Set<UNNotificationCategory> = []
    private var _completionAuthOptions: [UNAuthorizationOptions] = []
    private var _asyncAuthOptions: [UNAuthorizationOptions] = []
    private var _authStatus: UNAuthorizationStatus = .notDetermined
    private var _nextAuthStatusAfterRequest: UNAuthorizationStatus?
    private var _requestAuthResult: Bool = true
    private var _requestAuthError: Error?
    private var _addedRequests: [UNNotificationRequest] = []
    private var _addError: Error?
    private var _deliveredSnapshots: [DeliveredNotificationSnapshot] = []
    private var _removedIdentifierBatches: [[String]] = []
    private var _totalCalls: Int = 0

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    var assignedDelegate: (any UNUserNotificationCenterDelegate)? {
        withLock { _delegate }
    }

    var registeredCategories: Set<UNNotificationCategory> {
        withLock { _categories }
    }

    var completionAuthOptions: [UNAuthorizationOptions] {
        withLock { _completionAuthOptions }
    }

    var asyncAuthOptions: [UNAuthorizationOptions] {
        withLock { _asyncAuthOptions }
    }

    var addedRequests: [UNNotificationRequest] {
        withLock { _addedRequests }
    }

    var removedIdentifierBatches: [[String]] {
        withLock { _removedIdentifierBatches }
    }

    var allRemovedIdentifiers: [String] {
        withLock { _removedIdentifierBatches.flatMap { $0 } }
    }

    var totalCalls: Int {
        withLock { _totalCalls }
    }

    func configureAuth(
        initialStatus: UNAuthorizationStatus,
        nextStatusAfterRequest: UNAuthorizationStatus? = nil,
        requestResult: Bool = true,
        requestError: Error? = nil
    ) {
        withLock {
            _authStatus = initialStatus
            _nextAuthStatusAfterRequest = nextStatusAfterRequest
            _requestAuthResult = requestResult
            _requestAuthError = requestError
        }
    }

    func setAddError(_ error: Error?) {
        withLock { _addError = error }
    }

    func setDeliveredSnapshots(_ snapshots: [DeliveredNotificationSnapshot]) {
        withLock { _deliveredSnapshots = snapshots }
    }

    func setDelegate(_ delegate: (any UNUserNotificationCenterDelegate)?) {
        withLock {
            _totalCalls += 1
            _delegate = delegate
        }
    }

    func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {
        withLock {
            _totalCalls += 1
            _categories = categories
        }
    }

    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool {
        let errorToThrow: Error? = withLock {
            _totalCalls += 1
            _asyncAuthOptions.append(options)
            if let next = _nextAuthStatusAfterRequest {
                _authStatus = next
            }
            return _requestAuthError
        }
        if let errorToThrow {
            throw errorToThrow
        }
        return withLock { _requestAuthResult }
    }

    func requestAuthorization(
        options: UNAuthorizationOptions,
        completionHandler: @escaping @Sendable (Bool, Error?) -> Void
    ) {
        let result: (Bool, Error?) = withLock {
            _totalCalls += 1
            _completionAuthOptions.append(options)
            if let next = _nextAuthStatusAfterRequest {
                _authStatus = next
            }
            return (_requestAuthResult, _requestAuthError)
        }
        completionHandler(result.0, result.1)
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        withLock {
            _totalCalls += 1
            return _authStatus
        }
    }

    func add(_ request: UNNotificationRequest) async throws {
        let errorToThrow: Error? = withLock {
            _totalCalls += 1
            _addedRequests.append(request)
            return _addError
        }
        if let errorToThrow {
            throw errorToThrow
        }
    }

    func add(_ request: UNNotificationRequest) {
        withLock {
            _totalCalls += 1
            _addedRequests.append(request)
        }
    }

    func deliveredNotifications() async -> [DeliveredNotificationSnapshot] {
        withLock {
            _totalCalls += 1
            return _deliveredSnapshots
        }
    }

    func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        withLock {
            _totalCalls += 1
            _removedIdentifierBatches.append(identifiers)
        }
    }
}

@Suite("Notification Service Tests", .serialized)
struct NotificationServiceTests {
    @MainActor
    private func withIsolatedSharedNotificationState(_ body: () -> Void) {
        let focus = FocusModeController.shared
        let savedFocusConfig = focus.config
        let savedSession = focus.activeSession
        let savedHeld = focus.heldNotifications

        let rulesStore = NotificationRulesStore.shared
        let savedRulesConfig = rulesStore.config

        defer {
            focus.config = savedFocusConfig
            focus.activeSession = savedSession
            focus.clearHeldNotifications()
            for item in savedHeld {
                focus.recordHeldNotification(
                    messageId: item.id,
                    senderName: item.senderName,
                    subject: item.subject,
                    receivedAt: item.receivedAt
                )
            }
            rulesStore.config = savedRulesConfig
        }

        focus.activeSession = nil
        focus.config.quietHoursEnabled = false
        focus.config.quietWeekendsAllDay = false
        focus.clearHeldNotifications()
        rulesStore.config = .default

        body()
    }

    @Test @MainActor func configureRegistersExpectedCategoriesAssignsDelegateAndRequestsAuth() {
        let mock = MockNotificationCenterClient()
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        service.configure(localeCode: "en")

        #expect(mock.assignedDelegate === service)
        #expect(mock.completionAuthOptions == [[.alert, .sound, .badge]])

        let categoriesById = Dictionary(uniqueKeysWithValues: mock.registeredCategories.map { ($0.identifier, $0) })
        #expect(Set(categoriesById.keys) == [
            NotificationCategoryIdentifier.otp,
            NotificationCategoryIdentifier.mail,
            NotificationCategoryIdentifier.reminder,
        ])

        let otpActions = categoriesById[NotificationCategoryIdentifier.otp]?.actions.map { ($0.identifier, $0.title) } ?? []
        #expect(otpActions.map(\.0) == [NotificationActionIdentifier.pasteOtp, NotificationActionIdentifier.copyOtp])
        #expect(otpActions.map(\.1) == ["Auto-Paste", "Copy Code"])

        let mailActions = categoriesById[NotificationCategoryIdentifier.mail]?.actions.map { ($0.identifier, $0.title) } ?? []
        #expect(mailActions.map(\.0) == [
            NotificationActionIdentifier.mailMarkRead,
            NotificationActionIdentifier.mailArchive,
            NotificationActionIdentifier.mailStar,
        ])
        #expect(mailActions.map(\.1) == ["Mark as Read", "Archive", "Star"])

        let reminderActions = categoriesById[NotificationCategoryIdentifier.reminder]?.actions.map { ($0.identifier, $0.title) } ?? []
        #expect(reminderActions.map(\.0) == [NotificationActionIdentifier.reminderSnooze1h])
        #expect(reminderActions.map(\.1) == ["Snooze 1h"])
    }

    @Test @MainActor func nonBundleModeShortCircuitsAllDeliveryAndAuthCalls() async {
        let mock = MockNotificationCenterClient()
        mock.configureAuth(initialStatus: .authorized)
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { false })

        service.configure(localeCode: "en")
        let status = await service.authorizationStatus()
        let requested = await service.requestAuthorization()
        let testResult = await service.sendTestNotification(localeCode: "en")

        #expect(status == .notDetermined)
        #expect(requested == .notDetermined)
        #expect(testResult == .failed("Not running from .app bundle"))

        withIsolatedSharedNotificationState {
            service.notifyOtp(code: "123456", service: "Acme", subject: "Code 123456", localeCode: "en")
            service.notifyNewMail(
                messageId: "m-nonbundle",
                from: "Alice",
                subject: "Hello",
                snippet: "World",
                localeCode: "en"
            )
            service.notifySnoozeExpired(messageId: "m-snz", subject: "Snooze", localeCode: "en")
            service.notifyFollowUpDue(messageId: "m-fu", subject: "Follow-up", localeCode: "en")
            service.dismissOtpNotifications(forCode: "123456")

            var routed: (String, MailNotificationAction)?
            service.onMailAction = { messageId, action in
                routed = (messageId, action)
            }
            service.dispatchRoute(.mail(messageId: "m-nonbundle", action: .markRead), notificationIdentifier: "mail-m-nonbundle")
            #expect(routed?.0 == "m-nonbundle")
            #expect(routed?.1 == .markRead)
        }

        #expect(mock.totalCalls == 0)
    }

    @Test @MainActor func authorizationStatusAndRequestAuthorizationForwardToClient() async {
        let mock = MockNotificationCenterClient()
        mock.configureAuth(initialStatus: .notDetermined, nextStatusAfterRequest: .provisional)
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        #expect(await service.authorizationStatus() == .notDetermined)

        let updated = await service.requestAuthorization()
        #expect(updated == .provisional)
        #expect(mock.asyncAuthOptions == [[.alert, .sound, .badge]])
    }

    @Test @MainActor func sendTestNotificationCoversUpgradeDeniedAndFailure() async {
        // 1. .notDetermined -> upgrades to .authorized -> .sent
        let upgradeMock = MockNotificationCenterClient()
        upgradeMock.configureAuth(initialStatus: .notDetermined, nextStatusAfterRequest: .authorized)
        let upgradeService = NotificationService(centerClient: upgradeMock, isAppBundleProvider: { true })

        let sentResult = await upgradeService.sendTestNotification(localeCode: "en")
        #expect(sentResult == .sent)
        #expect(upgradeMock.addedRequests.count == 1)
        let req = upgradeMock.addedRequests.first
        #expect(req?.identifier.hasPrefix("test-") == true)
        #expect(req?.content.title == "Plume Mail Test Notification")
        #expect(req?.content.body == "macOS notifications are working properly.")
        #expect(req?.content.sound != nil)

        // 2. .denied -> .denied without adding
        let deniedMock = MockNotificationCenterClient()
        deniedMock.configureAuth(initialStatus: .denied)
        let deniedService = NotificationService(centerClient: deniedMock, isAppBundleProvider: { true })

        #expect(await deniedService.sendTestNotification(localeCode: "en") == .denied)
        #expect(deniedMock.addedRequests.isEmpty)

        // 3. .authorized + add throws -> .failed
        let failingMock = MockNotificationCenterClient()
        failingMock.configureAuth(initialStatus: .authorized)
        failingMock.setAddError(MockNotificationError.deliveryFailed)
        let failingService = NotificationService(centerClient: failingMock, isAppBundleProvider: { true })

        let failResult = await failingService.sendTestNotification(localeCode: "en")
        #expect(failResult == .failed(MockNotificationError.deliveryFailed.localizedDescription))
    }

    @Test @MainActor func notifyOtpRespectsRuleMatrixSoundSuppressionAndFocusHold() {
        let mock = MockNotificationCenterClient()
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        withIsolatedSharedNotificationState {
            // 1. Normal delivery with custom service name
            service.notifyOtp(
                code: "482910",
                service: "GitHub",
                subject: "Your GitHub verification code is 482910",
                messageId: "msg-otp-1",
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 1)
            let otpReq = mock.addedRequests[0]
            #expect(otpReq.identifier == "otp-482910")
            #expect(otpReq.content.categoryIdentifier == NotificationCategoryIdentifier.otp)
            #expect(otpReq.content.userInfo["otp_code"] as? String == "482910")
            #expect(otpReq.content.sound != nil)

            // 2. Blank service uses localized OTP title + silentBanner removes sound
            NotificationRulesStore.shared.setDeliveryMode(.silentBanner, for: .otp)
            service.notifyOtp(
                code: "918273",
                service: "   ",
                subject: "Login code",
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 2)
            let silentReq = mock.addedRequests[1]
            #expect(silentReq.identifier == "otp-918273")
            #expect(silentReq.content.sound == nil)
            #expect(silentReq.content.title.contains("Verification Code"))

            // 3. Rule matrix .off suppresses delivery
            NotificationRulesStore.shared.setDeliveryMode(.off, for: .otp)
            service.notifyOtp(code: "000111", service: "Acme", subject: "Code", localeCode: "en")
            #expect(mock.addedRequests.count == 2)

            // 4. Focus Mode hold prevents enqueueing and records held item
            NotificationRulesStore.shared.setDeliveryMode(.bannerAndSound, for: .otp)
            FocusModeController.shared.config.allowOtpBreakthrough = false
            FocusModeController.shared.startSession(.minutes25)
            service.notifyOtp(
                code: "555666",
                service: "Bank",
                subject: "OTP 555666",
                messageId: "msg-otp-held",
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 2)
            #expect(FocusModeController.shared.heldNotifications.contains(where: { $0.id == "msg-otp-held" }))
        }
    }

    @Test @MainActor func notifyNewMailAttachesMetadataAndRespectsRulesAndFocusMode() {
        let mock = MockNotificationCenterClient()
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        withIsolatedSharedNotificationState {
            // 1. Standard primary mail
            service.notifyNewMail(
                messageId: "mail-101",
                from: "Alex Chen",
                subject: "Design review",
                snippet: "Please check the updated spec.",
                isVip: false,
                isOtp: false,
                senderAddress: "alex@example.com",
                category: .primary,
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 1)
            let req = mock.addedRequests[0]
            #expect(req.identifier == "mail-mail-101")
            #expect(req.content.categoryIdentifier == NotificationCategoryIdentifier.mail)
            #expect(req.content.threadIdentifier == "plume-inbox")
            #expect(req.content.userInfo["message_id"] as? String == "mail-101")
            #expect(req.content.sound != nil)
            #expect(req.content.body == "Please check the updated spec.")

            // 2. Silent delivery + minimal privacy redacts sender/subject/snippet
            NotificationRulesStore.shared.setDeliveryMode(.silentBanner, for: .primary)
            NotificationRulesStore.shared.setContentPrivacy(.minimal)
            service.notifyNewMail(
                messageId: "mail-102",
                from: "Alex Chen",
                subject: "Confidential",
                snippet: "Secret body",
                senderAddress: "alex@example.com",
                category: .primary,
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 2)
            let silentRedacted = mock.addedRequests[1]
            #expect(silentRedacted.content.sound == nil)
            #expect(silentRedacted.content.title == "Plume Mail")
            #expect(silentRedacted.content.subtitle.isEmpty)
            #expect(!silentRedacted.content.body.contains("Secret body"))

            // 3. Muted sender suppresses notification
            NotificationRulesStore.shared.upsertSenderRule(pattern: "muted@example.com", action: .muted)
            service.notifyNewMail(
                messageId: "mail-103",
                from: "Muted Sender",
                subject: "Noise",
                snippet: "Skip me",
                senderAddress: "muted@example.com",
                category: .primary,
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 2)

            // 4. Focus Mode holds non-VIP mail
            NotificationRulesStore.shared.setDeliveryMode(.bannerAndSound, for: .primary)
            FocusModeController.shared.startSession(.minutes25)
            service.notifyNewMail(
                messageId: "mail-104",
                from: "Bob",
                subject: "Later",
                snippet: "Held during focus",
                isVip: false,
                senderAddress: "bob@example.com",
                category: .primary,
                localeCode: "en"
            )
            #expect(mock.addedRequests.count == 2)
            #expect(FocusModeController.shared.heldNotifications.contains(where: { $0.id == "mail-104" }))
        }
    }

    @Test @MainActor func notifyRemindersHandleBlankSubjectsAndFocusModeHold() {
        let mock = MockNotificationCenterClient()
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        withIsolatedSharedNotificationState {
            service.notifySnoozeExpired(messageId: "snz-1", subject: "   ", localeCode: "en")
            service.notifyFollowUpDue(messageId: "fu-1", subject: "  Q4 Budget  ", localeCode: "en")
            service.notifyFollowUpDue(messageId: "fu-2", subject: "", localeCode: "en")

            #expect(mock.addedRequests.count == 3)

            let snoozeReq = mock.addedRequests[0]
            #expect(snoozeReq.identifier == "snooze-snz-1")
            #expect(snoozeReq.content.title == "Snoozed Email Returned")
            #expect(snoozeReq.content.body == "(No Subject)")
            #expect(snoozeReq.content.categoryIdentifier == NotificationCategoryIdentifier.reminder)
            #expect(snoozeReq.content.threadIdentifier == "plume-reminders")
            #expect(snoozeReq.content.userInfo["message_id"] as? String == "snz-1")
            #expect(snoozeReq.content.sound != nil)

            let followUpReq = mock.addedRequests[1]
            #expect(followUpReq.identifier == "followup-fu-1")
            #expect(followUpReq.content.title == "Follow-up Reminder")
            #expect(followUpReq.content.body == "No reply yet on \"Q4 Budget\"")
            #expect(followUpReq.content.categoryIdentifier == NotificationCategoryIdentifier.reminder)
            #expect(followUpReq.content.threadIdentifier == "plume-reminders")
            #expect(followUpReq.content.userInfo["message_id"] as? String == "fu-1")
            #expect(followUpReq.content.sound != nil)

            let blankFollowUpReq = mock.addedRequests[2]
            #expect(blankFollowUpReq.content.body == "No reply yet on \"(No Subject)\"")

            // Focus Mode holds both reminders
            FocusModeController.shared.startSession(.minutes25)
            service.notifySnoozeExpired(messageId: "snz-held", subject: "Resume", localeCode: "en")
            service.notifyFollowUpDue(messageId: "fu-held", subject: "Invoice", localeCode: "en")

            #expect(mock.addedRequests.count == 3)
            #expect(FocusModeController.shared.heldNotifications.contains(where: { $0.id == "snz-held" }))
            #expect(FocusModeController.shared.heldNotifications.contains(where: { $0.id == "fu-held" }))
        }
    }

    @Test @MainActor func dismissOtpNotificationsTrimsIgnoresBlankAndCleansMatchingDelivered() async {
        let mock = MockNotificationCenterClient()
        mock.setDeliveredSnapshots([
            DeliveredNotificationSnapshot(identifier: "otp-482910", otpCode: "482910"),
            DeliveredNotificationSnapshot(identifier: "mail-extra-otp", otpCode: "482910"),
            DeliveredNotificationSnapshot(identifier: "otp-999999", otpCode: "999999"),
        ])
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        service.dismissOtpNotifications(forCode: "   \n\t ")
        #expect(mock.totalCalls == 0)

        service.dismissOtpNotifications(forCode: " 482910 ")
        #expect(mock.removedIdentifierBatches.first == ["otp-482910"])

        // Wait briefly for detached Task to finish matching-code cleanup on mock center
        for _ in 0..<50 {
            if mock.removedIdentifierBatches.count >= 2 {
                break
            }
            try? await Task.sleep(for: .milliseconds(10))
        }

        #expect(mock.removedIdentifierBatches.count == 2)
        #expect(Set(mock.removedIdentifierBatches[1]) == ["otp-482910", "mail-extra-otp"])
        #expect(!mock.allRemovedIdentifiers.contains("otp-999999"))
    }

    @Test @MainActor func dispatchRouteRemovesDeliveredOnlyForNonActivatingMailActions() {
        let mock = MockNotificationCenterClient()
        let service = NotificationService(centerClient: mock, isAppBundleProvider: { true })

        var receivedMailActions: [(String, MailNotificationAction)] = []
        var openedMessageIds: [String] = []
        service.onMailAction = { messageId, action in
            receivedMailActions.append((messageId, action))
        }
        service.onOpenMessage = { messageId in
            openedMessageIds.append(messageId)
        }

        // Non-activating action removes delivered notification and notifies onMailAction
        service.dispatchRoute(
            .mail(messageId: "m-1", action: .markRead),
            notificationIdentifier: "mail-m-1"
        )
        #expect(mock.removedIdentifierBatches == [["mail-m-1"]])
        #expect(receivedMailActions.count == 1)
        #expect(receivedMailActions[0].0 == "m-1")
        #expect(receivedMailActions[0].1 == .markRead)

        // Activating .open does NOT remove delivered notification
        service.dispatchRoute(
            .mail(messageId: "m-2", action: .open),
            notificationIdentifier: "mail-m-2"
        )
        #expect(mock.removedIdentifierBatches.count == 1)
        #expect(receivedMailActions.count == 2)
        #expect(receivedMailActions[1].1 == .open)
        #expect(openedMessageIds.isEmpty)

        // When onMailAction is nil, .open falls back to onOpenMessage
        service.onMailAction = nil
        service.dispatchRoute(
            .mail(messageId: "m-3", action: .open),
            notificationIdentifier: "mail-m-3"
        )
        #expect(mock.removedIdentifierBatches.count == 1)
        #expect(openedMessageIds == ["m-3"])

        // .none is a no-op
        service.dispatchRoute(.none, notificationIdentifier: "ignored-id")
        #expect(mock.removedIdentifierBatches.count == 1)
    }
}
