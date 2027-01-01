import AppKit
import PlumeModels
import PlumeReaderUI
import SwiftUI
import Testing

@Suite struct SubscriptionSenderActionTests {
    @Test func readingStaysAvailableDuringManagementAndAfterUnsubscribing() {
        var sender = makeSender()
        sender.unsubscribedAtTs = 1
        let actions = SubscriptionSenderActionAvailability(
            sender: sender, busySender: sender.senderAddr, creatingRuleFor: nil
        )

        #expect(actions.latestMessageID == "message-1")
        #expect(!actions.showsUnsubscribe)
        #expect(!actions.canManage)
    }

    @Test(arguments: ["", " \n\t "])
    func missingLatestMessageDoesNotBlockSenderManagement(messageID: String) {
        let actions = SubscriptionSenderActionAvailability(
            sender: makeSender(messageID: messageID), busySender: nil, creatingRuleFor: nil
        )

        #expect(actions.latestMessageID == nil)
        #expect(actions.showsUnsubscribe)
        #expect(actions.canManage)
    }

    @Test func ruleInProgressOnlyLocksRuleCreationAcrossSenders() {
        let actions = SubscriptionSenderActionAvailability(
            sender: makeSender(), busySender: nil, creatingRuleFor: "another@example.com"
        )

        #expect(actions.canManage)
        #expect(!actions.canUseRuleAction)
        #expect(!actions.isCreatingRule)
    }

    @Test(arguments: ["en", "zh-Hans"])
    @MainActor func managementButtonsWrapInNarrowDetail(locale: String) {
        let sender = makeSender()
        let actions = SubscriptionSenderActions(
            sender: sender,
            availability: SubscriptionSenderActionAvailability(sender: sender, busySender: nil, creatingRuleFor: nil),
            hasRule: false,
            localeCode: locale,
            unsubscribe: { _ in },
            archive: {},
            autoArchive: {}
        )
        let compact = NSHostingView(rootView: actions.frame(width: 220)).fittingSize
        let regular = NSHostingView(rootView: actions.frame(width: 680)).fittingSize

        #expect(regular.height > 0)
        #expect(compact.height > regular.height)
    }

    private func makeSender(messageID: String = "message-1") -> SubscriptionSenderSummary {
        SubscriptionSenderSummary(
            senderAddr: "newsletter@example.com",
            accountId: "account-1",
            totalCount: 3,
            recent30dCount: 2,
            unreadCount: 1,
            readRatePct: 66,
            isInactive: false,
            latestMessageId: messageID,
            latestSubject: "Weekly news",
            latestDateTs: 1,
            unsubscribeOneClick: true
        )
    }
}
