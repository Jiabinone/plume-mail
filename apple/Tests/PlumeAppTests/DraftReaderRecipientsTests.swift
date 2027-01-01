import PlumeModels
import PlumeTriageKit
import Testing
@testable import PlumeApp

struct DraftReaderRecipientsTests {
    @Test(arguments: ["en", "zh-Hans"])
    func noRecipientsUsesLocalizedMissingPrimaryMessage(_ localeCode: String) {
        let fields = DraftReaderRecipients(detail: Self.draft(), localeCode: localeCode)
        #expect(fields.to.addresses.isEmpty)
        #expect(fields.to.summary == (localeCode == "en" ? "None added" : "未填写"))
        #expect(fields.cc == nil)
    }

    @Test func ccOnlyDoesNotCountAsPrimaryRecipient() {
        let copy = EmailAddress(name: "Review", address: "review@example.com")
        let fields = DraftReaderRecipients(
            detail: Self.draft(to: [EmailAddress(name: "Incomplete", address: " ")], cc: [copy]),
            localeCode: "en"
        )
        #expect(fields.to.addresses.isEmpty)
        #expect(fields.to.summary == "None added")
        #expect(fields.cc?.label == "Cc")
        #expect(fields.cc?.addresses == [copy])
        #expect(fields.cc?.fullAddresses == ["Review <review@example.com>"])
    }

    @Test func multipleRecipientsKeepTheirGroupsAndFullAddresses() {
        let first = EmailAddress(name: "Alex", address: "alex@example.com")
        let second = EmailAddress(address: "sam@example.com")
        let third = EmailAddress(name: "Team", address: "team@example.com")
        let copy = EmailAddress(address: "copy@example.com")
        let fields = DraftReaderRecipients(
            detail: Self.draft(to: [first, second, third], cc: [copy]), localeCode: "en"
        )
        #expect(fields.to.label == "To")
        #expect(fields.to.summary == "Alex, sam@example.com, Team")
        #expect(fields.to.addresses == [first, second, third])
        #expect(fields.to.fullAddresses == ["Alex <alex@example.com>", "sam@example.com", "Team <team@example.com>"])
        #expect(fields.cc?.addresses == [copy])
    }

    @Test(arguments: ["en", "zh-Hans"])
    func blankSubjectUsesExistingLocalizedFallback(_ localeCode: String) {
        let detail = Self.draft(subject: " \n")
        let subject = detail.summary.readerSubject(localeCode: localeCode)
        #expect(subject == (localeCode == "en" ? "(No Subject)" : "（无主题）"))
        #expect(Self.draft(subject: "Release notes").summary.readerSubject(localeCode: localeCode) == "Release notes")
    }

    @Test func recipientCopyHasMatchingLocalizationKeys() {
        let en = DraftsTriageL10n.enTable.keys.filter { $0.hasPrefix("drafts.reader.") }
        let zh = DraftsTriageL10n.zhHansTable.keys.filter { $0.hasPrefix("drafts.reader.") }
        #expect(Set(en) == Set(zh))
        #expect(!en.isEmpty)
    }

    private static func draft(
        subject: String = "",
        to: [EmailAddress] = [],
        cc: [EmailAddress] = []
    ) -> MessageDetail {
        let summary = MessageSummary(
            id: "draft", accountId: "account", folderPath: "Drafts", uid: 1, threadId: "draft-thread",
            subject: subject, from: EmailAddress(address: "sender@example.com"), to: to, dateTs: 0,
            snippet: "", isRead: true, isStarred: false, isDraft: true, hasAttachments: false, needsReply: false
        )
        return MessageDetail(summary: summary, cc: cc, textBody: "")
    }
}
