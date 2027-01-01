import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeTriageKit

// MARK: - Test Fixtures

private func makeMessage(
    id: String,
    fromName: String = "Sender",
    fromAddress: String = "sender@example.com",
    subject: String = "Subject",
    dateTs: Int64 = 1_735_276_800,
    isRead: Bool = false,
    isStarred: Bool = false,
    isDraft: Bool = false,
    needsReply: Bool = false,
    isVip: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acc-1",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thr-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Me", address: "me@example.com")],
        dateTs: dateTs,
        snippet: "Snippet for \(id)",
        isRead: isRead,
        isStarred: isStarred,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: needsReply,
        isVip: isVip
    )
}

// MARK: - MenuBarFilterTab & Preferences Tests

@Test func menuBarFilterTabMetadataAndParsing() {
    #expect(MenuBarFilterTab.allCases == [.unread, .vip, .needsReply])
    #expect(MenuBarFilterTab.unread.id == "unread")
    #expect(MenuBarFilterTab.vip.id == "vip")
    #expect(MenuBarFilterTab.needsReply.id == "needs_reply")

    #expect(MenuBarFilterTab.parseStrict("unread") == .unread)
    #expect(MenuBarFilterTab.parseStrict(" VIP ") == .vip)
    #expect(MenuBarFilterTab.parseStrict("needs_reply") == .needsReply)
    #expect(MenuBarFilterTab.parseStrict("invalid") == nil)

    #expect(MenuBarFilterTab.resolve("vip") == .vip)
    #expect(MenuBarFilterTab.resolve("unknown") == .unread)
    #expect(MenuBarFilterTab.resolve(nil) == .unread)

    for tab in MenuBarFilterTab.allCases {
        #expect(!tab.systemImage.isEmpty)
        #expect(!tab.activeSystemImage.isEmpty)
        for locale in ["en", "zh-Hans"] {
            #expect(!tab.localizedTitle(localeCode: locale).isEmpty)
            #expect(!tab.emptyTitle(localeCode: locale).isEmpty)
            #expect(!tab.emptySubtitle(localeCode: locale).isEmpty)
        }
    }
}

@Test func menuBarTriagePreferencesRoundTripWithIsolatedSuite() {
    let suiteName = "com.plume.tests.menubar.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(MenuBarTriagePreferences.loadSelectedTab(defaults: defaults) == .unread)

    MenuBarTriagePreferences.saveSelectedTab(.vip, defaults: defaults)
    #expect(MenuBarTriagePreferences.loadSelectedTab(defaults: defaults) == .vip)

    MenuBarTriagePreferences.saveSelectedTab(.needsReply, defaults: defaults)
    #expect(MenuBarTriagePreferences.loadSelectedTab(defaults: defaults) == .needsReply)

    defaults.set("corrupt_value", forKey: MenuBarTriagePreferences.selectedTabKey)
    #expect(MenuBarTriagePreferences.loadSelectedTab(defaults: defaults) == .unread)
}

// MARK: - MenuBarTriageFilter Tests

@Test func menuBarTriageFilterUnreadSlicesRecentUnreadAndCapsLimit() {
    let recent = (1...7).map { idx in
        makeMessage(
            id: "u-\(idx)",
            dateTs: Int64(1000 + idx),
            isRead: false
        )
    }
    let readInMessages = makeMessage(id: "r-1", dateTs: 9999, isRead: true)
    let draftInRecent = makeMessage(id: "d-1", dateTs: 9998, isRead: false, isDraft: true)

    let filtered = MenuBarTriageFilter.filter(
        messages: [readInMessages],
        recentUnread: recent + [draftInRecent],
        tab: .unread,
        limit: 5
    )

    #expect(filtered.count == 5)
    #expect(filtered.map(\.id) == ["u-7", "u-6", "u-5", "u-4", "u-3"])
    #expect(MenuBarTriageFilter.filter(messages: recent, recentUnread: recent, tab: .unread, limit: 0).isEmpty)
}

@Test func menuBarTriageFilterPrefersFresherStateFromMessagesOnDuplicateId() {
    let staleRecent = makeMessage(id: "m-1", dateTs: 2000, isRead: false, isStarred: false)
    let staleRecentTwo = makeMessage(id: "m-2", dateTs: 1900, isRead: false, isStarred: false)
    let freshMarkedRead = makeMessage(id: "m-1", dateTs: 2000, isRead: true, isStarred: false)
    let freshStarred = makeMessage(id: "m-2", dateTs: 1900, isRead: false, isStarred: true)

    let filtered = MenuBarTriageFilter.filter(
        messages: [freshMarkedRead, freshStarred],
        recentUnread: [staleRecent, staleRecentTwo],
        tab: .unread,
        limit: 5
    )

    #expect(filtered.map(\.id) == ["m-2"])
    #expect(filtered.first?.isStarred == true)
}

@Test func menuBarTriageFilterVipMatchesIsVipAndVipAddressesAndOrdersUnreadFirst() {
    let vipReadNewer = makeMessage(
        id: "vip-read",
        fromAddress: "zhiyao.lin@studio.example.com",
        dateTs: 5000,
        isRead: true,
        isVip: true
    )
    let vipUnreadViaAddress = makeMessage(
        id: "vip-addr-unread",
        fromAddress: "Alex.Chen@gmail.com",
        dateTs: 3000,
        isRead: false,
        isVip: false
    )
    let nonVipUnread = makeMessage(
        id: "non-vip",
        fromAddress: "newsletter@example.com",
        dateTs: 6000,
        isRead: false,
        isVip: false
    )
    let vipDraft = makeMessage(
        id: "vip-draft",
        fromAddress: "zhiyao.lin@studio.example.com",
        dateTs: 7000,
        isRead: false,
        isDraft: true,
        isVip: true
    )

    let filtered = MenuBarTriageFilter.filter(
        messages: [vipReadNewer, nonVipUnread, vipDraft],
        recentUnread: [vipUnreadViaAddress, nonVipUnread],
        tab: .vip,
        limit: 5,
        vipAddresses: ["alex.chen@gmail.com"]
    )

    #expect(filtered.map(\.id) == ["vip-addr-unread", "vip-read"])
}

@Test func menuBarTriageFilterNeedsReplyDeduplicatesAndOrdersCorrectly() {
    let nrUnread = makeMessage(id: "nr-1", dateTs: 2000, isRead: false, needsReply: true)
    let nrRead = makeMessage(id: "nr-2", dateTs: 4000, isRead: true, needsReply: true)
    let normalUnread = makeMessage(id: "norm", dateTs: 5000, isRead: false, needsReply: false)
    let nrDraft = makeMessage(id: "nr-draft", dateTs: 6000, isRead: false, isDraft: true, needsReply: true)

    let filtered = MenuBarTriageFilter.filter(
        messages: [nrRead, nrUnread, normalUnread, nrDraft],
        recentUnread: [nrUnread, normalUnread],
        tab: .needsReply,
        limit: 5
    )

    #expect(filtered.map(\.id) == ["nr-1", "nr-2"])
}

@Test func menuBarTriageFilterTabCountsAndEmptyInputs() {
    #expect(MenuBarTriageFilter.filter(messages: [], recentUnread: [], tab: .unread).isEmpty)
    #expect(MenuBarTriageFilter.filter(messages: [], recentUnread: [], tab: .vip).isEmpty)
    #expect(MenuBarTriageFilter.filter(messages: [], recentUnread: [], tab: .needsReply).isEmpty)

    let m1 = makeMessage(id: "1", fromAddress: "vip@example.com", isRead: false, needsReply: true, isVip: true)
    let m2 = makeMessage(id: "2", fromAddress: "other@example.com", isRead: false, needsReply: false, isVip: false)
    let m3 = makeMessage(id: "3", fromAddress: "vip@example.com", isRead: true, needsReply: true, isVip: true)

    let counts = MenuBarTriageFilter.counts(
        messages: [m1, m2, m3],
        recentUnread: [m1, m2]
    )
    #expect(counts.unread == 2)
    #expect(counts.vip == 2)
    #expect(counts.needsReply == 2)
}

// MARK: - Notification Action Router Tests

@Test func notificationConstantsAndActionProperties() {
    #expect(NotificationCategoryIdentifier.otp == "PLUME_OTP")
    #expect(NotificationCategoryIdentifier.mail == "PLUME_MAIL")
    #expect(NotificationCategoryIdentifier.reminder == "PLUME_REMINDER")

    #expect(NotificationActionIdentifier.mailMarkRead == "MAIL_MARK_READ")
    #expect(NotificationActionIdentifier.mailArchive == "MAIL_ARCHIVE")
    #expect(NotificationActionIdentifier.mailStar == "MAIL_STAR")
    #expect(NotificationActionIdentifier.reminderSnooze1h == "REMINDER_SNOOZE_1H")

    #expect(MailNotificationAction.open.activatesApplication == true)
    #expect(MailNotificationAction.markRead.activatesApplication == false)
    #expect(MailNotificationAction.archive.activatesApplication == false)
    #expect(MailNotificationAction.star.activatesApplication == false)
    #expect(MailNotificationAction.snoozeOneHour.activatesApplication == false)
}

@Test func notificationActionRouterResolvesOtpMailReminderAndDefaultTap() {
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.pasteOtp,
            userInfo: ["otp_code": "482910"]
        ) == .otpPaste(code: "482910")
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.copyOtp,
            userInfo: ["otp_code": "991204"]
        ) == .otpCopy(code: "991204")
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.mailMarkRead,
            userInfo: ["message_id": "work:INBOX:201"]
        ) == .mail(messageId: "work:INBOX:201", action: .markRead)
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.mailArchive,
            userInfo: ["message_id": "work:INBOX:201"]
        ) == .mail(messageId: "work:INBOX:201", action: .archive)
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.mailStar,
            userInfo: ["message_id": "work:INBOX:201"]
        ) == .mail(messageId: "work:INBOX:201", action: .star)
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.reminderSnooze1h,
            userInfo: ["message_id": "work:INBOX:207"]
        ) == .mail(messageId: "work:INBOX:207", action: .snoozeOneHour)
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.defaultOpen,
            userInfo: ["message_id": "gmail:INBOX:101"]
        ) == .mail(messageId: "gmail:INBOX:101", action: .open)
    )
}

@Test func notificationActionRouterSafelyIgnoresDismissUnknownAndMalformedPayloads() {
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.dismiss,
            userInfo: ["message_id": "work:INBOX:201"]
        ) == .none
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: "UNKNOWN_CUSTOM_ACTION",
            userInfo: ["message_id": "work:INBOX:201"]
        ) == .none
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.mailArchive,
            userInfo: [:]
        ) == .none
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.mailMarkRead,
            userInfo: ["message_id": "   "]
        ) == .none
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.mailStar,
            userInfo: ["message_id": 12345]
        ) == .none
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.pasteOtp,
            userInfo: ["otp_code": ""]
        ) == .none
    )
    #expect(
        NotificationActionRouter.resolve(
            actionIdentifier: NotificationActionIdentifier.copyOtp,
            userInfo: [:]
        ) == .none
    )
}

// MARK: - MenuBarNotificationL10n Parity Tests

@Test func menuBarNotificationL10nKeyAndFormatSpecifierParity() throws {
    let en = MenuBarNotificationL10n.en
    let zh = MenuBarNotificationL10n.zhHans

    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(zh.keys))

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in en.keys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

        let enMatches = placeholderRegex.numberOfMatches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.numberOfMatches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches == zhMatches, "Placeholder count mismatch for \(key)")
    }

    #expect(MenuBarNotificationL10n.string("notification.action.mark_read", localeCode: "en") == "Mark as Read")
    #expect(MenuBarNotificationL10n.string("notification.action.mark_read", localeCode: "zh-CN") == "标为已读")
    #expect(MenuBarNotificationL10n.format("menubar.feedback.marked_all_read", localeCode: "en", Int64(3)) == "Marked 3 as read")
    #expect(MenuBarNotificationL10n.format("menubar.feedback.marked_all_read", localeCode: "zh-Hans", Int64(3)) == "已将 3 封标为已读")
}

@Test func menuBarTriageFilterUnreadMergesNewlyMarkedUnreadFromMessages() {
    let existingRecent = makeMessage(id: "u-recent", dateTs: 2000, isRead: false)
    let newlyMarkedUnreadInMessages = makeMessage(id: "u-fresh-in-list", dateTs: 3000, isRead: false)
    let readInMessages = makeMessage(id: "r-read", dateTs: 4000, isRead: true)
    let draftInMessages = makeMessage(id: "d-draft", dateTs: 5000, isRead: false, isDraft: true)

    let filtered = MenuBarTriageFilter.filter(
        messages: [newlyMarkedUnreadInMessages, readInMessages, draftInMessages],
        recentUnread: [existingRecent],
        tab: .unread,
        limit: 5
    )

    #expect(filtered.map(\.id) == ["u-fresh-in-list", "u-recent"])

    let counts = MenuBarTriageFilter.counts(
        messages: [newlyMarkedUnreadInMessages, readInMessages, draftInMessages],
        recentUnread: [existingRecent]
    )
    #expect(counts.unread == 2)
}

@Test func menuBarSnapshotRefreshTriggerRespondsToConnectionWithZeroUnreadAndTabSwitch() {
    let disconnectedZero = MenuBarSnapshotRefreshTrigger(isConnected: false, totalUnread: 0)
    let connectedZero = MenuBarSnapshotRefreshTrigger(isConnected: true, totalUnread: 0)
    let connectedOne = MenuBarSnapshotRefreshTrigger(isConnected: true, totalUnread: 1)

    // Connection transition with totalUnread == 0 must change the .task(id:) identity
    #expect(disconnectedZero != connectedZero)
    // Unread count changes while connected must also change the .task(id:) identity
    #expect(connectedZero != connectedOne)

    // Tab switch should refresh on-demand only when snapshot is empty and store is connected
    #expect(MenuBarSnapshotRefreshTrigger.shouldRefreshOnTabSwitch(inboxSnapshotIsEmpty: true, isConnected: true) == true)
    #expect(MenuBarSnapshotRefreshTrigger.shouldRefreshOnTabSwitch(inboxSnapshotIsEmpty: false, isConnected: true) == false)
    #expect(MenuBarSnapshotRefreshTrigger.shouldRefreshOnTabSwitch(inboxSnapshotIsEmpty: true, isConnected: false) == false)
    #expect(MenuBarSnapshotRefreshTrigger.shouldRefreshOnTabSwitch(inboxSnapshotIsEmpty: false, isConnected: false) == false)

    // Verify VIP and Needs Reply tabs populate from snapshot even when recentUnread is empty (totalUnread == 0)
    let readVip = makeMessage(id: "vip-read", fromAddress: "ceo@acme.com", dateTs: 5000, isRead: true, isVip: true)
    let readNeedsReply = makeMessage(id: "reply-read", fromAddress: "pm@acme.com", dateTs: 4000, isRead: true, needsReply: true)

    let vipItems = MenuBarTriageFilter.filter(
        messages: [readVip, readNeedsReply],
        recentUnread: [],
        tab: .vip
    )
    let needsReplyItems = MenuBarTriageFilter.filter(
        messages: [readVip, readNeedsReply],
        recentUnread: [],
        tab: .needsReply
    )
    #expect(vipItems.map(\.id) == ["vip-read"])
    #expect(needsReplyItems.map(\.id) == ["reply-read"])
}
