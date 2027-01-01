import PlumeModels
import Testing
@testable import PlumeApp

struct ReaderRecipientDisclosureTests {
    @Test func singleRecipientCanBeInspectedInInboxAndSent() {
        let primary = EmailAddress(name: "Alex", address: "alex@example.com")
        for folder in ["INBOX", "Sent"] {
            let recipients = disclosure(to: [primary], folder: folder)
            #expect(recipients.summary == "To: Alex")
            #expect(recipients.groups.map(\.label) == ["To"])
            #expect(recipients.groups.flatMap(\.fullAddresses) == ["Alex <alex@example.com>"])
        }
    }

    @Test func copiesRemainVisibleWhenPrimaryAddressesAreBlank() {
        let recipients = disclosure(
            to: [EmailAddress(name: "Incomplete", address: " \n")],
            cc: [EmailAddress(name: " Review ", address: " review@example.com ")]
        )
        #expect(recipients.summary == "Cc: Review")
        #expect(recipients.groups.map(\.label) == ["Cc"])
        #expect(recipients.groups.flatMap(\.fullAddresses) == ["Review <review@example.com>"])
        #expect(disclosure(cc: [EmailAddress(address: " \t")]).groups.isEmpty)
    }

    @Test func sameNameStillExposesEachFullAddress() {
        let longAddress = String(repeating: "a", count: 60) + "@engineering.example.com"
        let recipients = disclosure(
            to: [
                EmailAddress(name: "Alex", address: longAddress),
                EmailAddress(name: "Alex", address: "alex@example.org"),
                EmailAddress(name: "TEAM@EXAMPLE.COM", address: "team@example.com"),
            ],
            cc: [EmailAddress(name: " ", address: "copy@example.com")]
        )
        #expect(recipients.groups.map(\.label) == ["To", "Cc"])
        #expect(recipients.groups.flatMap(\.fullAddresses) == [
            "Alex <\(longAddress)>", "Alex <alex@example.org>", "team@example.com", "copy@example.com",
        ])
    }

    @Test(arguments: ["en", "zh-Hans"])
    func groupAndToggleCopyFollowAppLanguage(_ localeCode: String) {
        let recipients = disclosure(
            to: [EmailAddress(name: "Alex", address: "alex@example.com")],
            cc: [EmailAddress(name: "Sam", address: "sam@example.com")],
            localeCode: localeCode
        )
        if localeCode == "en" {
            #expect(recipients.groups.map(\.label) == ["To", "Cc"])
            #expect(recipients.summary == "To: Alex · Cc: Sam")
            #expect(recipients.actionLabel(isExpanded: false) == "Show recipients")
            #expect(recipients.actionLabel(isExpanded: true) == "Hide recipients")
        } else {
            #expect(recipients.groups.map(\.label) == ["主送", "抄送"])
            #expect(recipients.summary == "主送：Alex · 抄送：Sam")
            #expect(recipients.actionLabel(isExpanded: false) == "展开收件人")
            #expect(recipients.actionLabel(isExpanded: true) == "收起收件人")
        }
    }

    private func disclosure(
        to: [EmailAddress] = [],
        cc: [EmailAddress] = [],
        folder: String = "INBOX",
        localeCode: String = "en"
    ) -> ReaderRecipientDisclosure {
        let summary = MessageSummary(
            id: "message", accountId: "account", folderPath: folder, uid: 1, threadId: "thread",
            subject: "Release notes", from: EmailAddress(address: "sender@example.com"), to: to, dateTs: 0,
            snippet: "", isRead: true, isStarred: false, isDraft: false, hasAttachments: false, needsReply: false
        )
        return ReaderRecipientDisclosure(
            detail: MessageDetail(summary: summary, cc: cc, textBody: ""),
            localeCode: localeCode
        )
    }
}
