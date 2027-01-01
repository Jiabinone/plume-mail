import Foundation
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import Testing
@testable import PlumeApp

@MainActor
struct OtpListClockTests {
    private let boundary = Date(timeIntervalSince1970: 2_000_000)

    @Test func crossingFifteenMinutesUpdatesRowsCountsAndHeroTogether() {
        let unread = message("unread", age: 900)
        let read = message("read", age: 900, isRead: true)
        let messages = [unread, read]
        let before = OtpListClock(now: boundary)
        let after = OtpListClock(now: boundary.addingTimeInterval(1))

        #expect(before.rows(in: messages, filter: .active, sort: .activeFirst).map(\.id) == ["unread", "read"])
        #expect(after.rows(in: messages, filter: .active, sort: .activeFirst).map(\.id) == ["unread"])
        #expect(before.counts(in: messages) == OtpBucketCounts(total: 2, fresh: 1, recent: 1, expired: 0))
        #expect(after.counts(in: messages) == OtpBucketCounts(total: 2, fresh: 0, recent: 1, expired: 1))
        #expect(before.hero(in: messages, filter: .active)?.bucket == .fresh)
        #expect(after.hero(in: messages, filter: .active)?.bucket == .recent)
        #expect(before.presentation(for: unread, localeCode: "en").isEmphasized)
        #expect(!after.presentation(for: unread, localeCode: "en").isEmphasized)
        #expect(after.presentation(for: read, localeCode: "en").label ==
            OtpVaultL10n.string("otp.vault.row.older", localeCode: "en"))
    }

    @Test func crossingAnHourRemovesHiddenSelectionWithoutOpeningTheRemainingMail() {
        let aging = message("aging", age: 3_600)
        let remaining = message("remaining", age: 3_500)
        let store = AppStore()
        store.selection = .smart(.verificationCodes)
        store.messages = [aging, remaining]
        store.selectedMessageIds = [aging.id, remaining.id]
        let before = OtpListClock(now: boundary)
        let after = OtpListClock(now: boundary.addingTimeInterval(1))

        let recent = after.rows(in: store.messages, filter: .active, sort: .activeFirst)
        #expect(before.counts(in: store.messages).active == 2)
        #expect(after.counts(in: store.messages).active == 1)
        #expect(after.rows(in: store.messages, filter: .expired, sort: .activeFirst).map(\.id) == [aging.id])
        #expect(after.hero(in: store.messages, filter: .active)?.message.id == remaining.id)
        OtpFilterContext.reconcileVisibleSelection(in: store, visibleIds: Set(recent.map(\.id)))

        // 多选退化为单行时与手动切换分组保持一致，不能在空详情下留下可删除的单选。
        #expect(store.selectedMessageIds.isEmpty)
        #expect(store.selectedMessageId == nil)
        #expect(store.selectedMessages.isEmpty)
        #expect(store.selectedDetail == nil)
        #expect(store.suppressNextMultiSelectLoadForId == nil)
        #expect(store.threadMessages.isEmpty)
    }

    @Test func crossingAnHourKeepsTheVisibleMultiSelection() {
        let store = AppStore()
        store.selection = .smart(.verificationCodes)
        store.messages = [message("aging", age: 3_600), message("first", age: 60), message("second", age: 120)]
        store.selectedMessageIds = ["aging", "first", "second"]
        let after = OtpListClock(now: boundary.addingTimeInterval(1))
        let rows = after.rows(in: store.messages, filter: .active, sort: .activeFirst)
        OtpFilterContext.reconcileVisibleSelection(in: store, visibleIds: Set(rows.map(\.id)))
        #expect(store.selectedMessageIds == ["first", "second"])
        #expect(store.selectedMessageId == nil)
        #expect(store.selectedDetail == nil)
    }

    @Test func newlyOlderMailChangesActiveFirstOrderWhileNewestOrderStaysStable() {
        let read = message("read", age: 900, isRead: true)
        let unread = message("unread", age: 1_000)
        let messages = [read, unread]
        let before = OtpListClock(now: boundary)
        let after = OtpListClock(now: boundary.addingTimeInterval(1))

        #expect(before.rows(in: messages, filter: .all, sort: .activeFirst).map(\.id) == ["read", "unread"])
        #expect(after.rows(in: messages, filter: .all, sort: .activeFirst).map(\.id) == ["unread", "read"])
        #expect(after.rows(in: messages, filter: .all, sort: .newest).map(\.id) == ["read", "unread"])
    }

    @Test func crossingAnHourClearsOnlyTheHiddenSingleSelection() {
        let aging = message("aging", age: 3_600)
        let remaining = message("remaining", age: 3_500)
        let store = AppStore()
        store.selection = .smart(.verificationCodes)
        store.messages = [aging, remaining]
        let after = OtpListClock(now: boundary.addingTimeInterval(1))
        let recent = after.rows(in: store.messages, filter: .active, sort: .activeFirst)
        let visibleIds = Set(recent.map(\.id))

        store.selectSingleMessage(aging.id)
        store.selectedDetail = MessageDetail(summary: aging, cc: [], textBody: "")
        store.threadMessages = [aging]
        OtpFilterContext.reconcileVisibleSelection(in: store, visibleIds: visibleIds)
        #expect(store.selectedMessageIds.isEmpty)
        #expect(store.selectedMessageId == nil)
        #expect(store.selectedDetail == nil)
        #expect(store.threadMessages.isEmpty)

        store.selectSingleMessage(remaining.id)
        store.selectedDetail = MessageDetail(summary: remaining, cc: [], textBody: "")
        store.threadMessages = [remaining]
        OtpFilterContext.reconcileVisibleSelection(in: store, visibleIds: visibleIds)
        #expect(store.selectedMessageIds == [remaining.id])
        #expect(store.selectedDetail?.summary == remaining)
        #expect(store.threadMessages == [remaining])
    }

    private func message(_ id: String, age: Int64, isRead: Bool = false) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "test",
            folderPath: "INBOX",
            uid: 1,
            threadId: id,
            subject: "Verification code",
            from: EmailAddress(name: "GitHub", address: "noreply@github.com"),
            to: [],
            dateTs: Int64(boundary.timeIntervalSince1970) - age,
            snippet: "",
            isRead: isRead,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false,
            otpCode: "482910"
        )
    }
}
