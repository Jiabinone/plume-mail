import Foundation
import Testing
import PlumeModels
import PlumeAppCore
@testable import PlumeApp

@Suite("Message Row Correspondent")
struct MessageRowCorrespondentTests {
    @Test func outgoingRowsShowRecipientWithCountAndFullAccessibleDetails() {
        let message = makeMessage(to: [
            EmailAddress(name: "Alice", address: "alice@example.com"),
            EmailAddress(address: "team@example.com"),
        ])

        let presentation = MessageRowCorrespondent.presentation(
            for: message,
            isOutgoingView: true,
            localeCode: "en"
        )

        #expect(presentation.primaryLabel == "Alice")
        #expect(presentation.overflowLabel == "+1 more")
        #expect(presentation.isRecipient)
        #expect(presentation.accessibilityLabel.contains("Alice <alice@example.com>"))
        #expect(presentation.accessibilityLabel.contains("team@example.com"))
    }

    @Test func recipientPresentationLocalizesChineseAndUsesAddressWithoutName() {
        let message = makeMessage(to: [EmailAddress(address: "recipient@example.com")])

        let english = MessageRowCorrespondent.presentation(for: message, isOutgoingView: true, localeCode: "en")
        let chinese = MessageRowCorrespondent.presentation(for: message, isOutgoingView: true, localeCode: "zh-Hans")

        #expect(english.primaryLabel == "recipient@example.com")
        #expect(chinese.primaryLabel == "recipient@example.com")
        #expect(chinese.accessibilityLabel.hasPrefix("收件人："))
    }

    @Test func sentMailWithoutVisibleRecipientsDoesNotNameTheSenderAsTheRecipient() {
        let message = makeMessage(to: [])
        let en = MessageRowCorrespondent.presentation(for: message, isOutgoingView: true, localeCode: "en")
        let zh = MessageRowCorrespondent.presentation(for: message, isOutgoingView: true, localeCode: "zh-Hans")
        #expect(en.primaryLabel == "Recipients unavailable")
        #expect(zh.primaryLabel == "未显示收件人")
        #expect(en.overflowLabel == nil)
    }

    @Test func emptyDraftShowsLocalizedNoRecipientHint() {
        let message = makeMessage(to: [], isDraft: true)

        let english = MessageRowCorrespondent.presentation(for: message, isOutgoingView: true, localeCode: "en")
        let chinese = MessageRowCorrespondent.presentation(for: message, isOutgoingView: true, localeCode: "zh-Hans")

        #expect(english.primaryLabel == "No recipients yet")
        #expect(chinese.primaryLabel == "还没有收件人")
        #expect(english.isRecipient)
    }

    @Test func inboxRetainsSenderAndSmartFoldersUseOutgoingCorrespondent() {
        let message = makeMessage(to: [EmailAddress(name: "Alice", address: "alice@example.com")])
        let inbox = MessageRowCorrespondent.presentation(for: message, isOutgoingView: false, localeCode: "en")

        #expect(inbox.primaryLabel == "Me")
        #expect(!inbox.isRecipient)
        #expect(MessageRowCorrespondent.isOutgoingView(selection: .smart(.sent), folders: []))
        #expect(MessageRowCorrespondent.isOutgoingView(selection: .smart(.drafts), folders: []))
        #expect(!MessageRowCorrespondent.isOutgoingView(selection: .smart(.unifiedInbox), folders: []))
    }

    @Test func accountFolderSpecialUseControlsOutgoingCorrespondent() throws {
        let folders = try JSONDecoder().decode([FolderInfo].self, from: Data("""
        [
          {"account_id":"a","path":"[Gmail]/Sent","display_name":"Sent","special_use":"sent","unread_count":0,"total_count":1},
          {"account_id":"a","path":"Drafts","display_name":"Drafts","special_use":"drafts","unread_count":0,"total_count":1},
          {"account_id":"a","path":"INBOX","display_name":"Inbox","special_use":"inbox","unread_count":0,"total_count":1},
          {"account_id":"b","path":"Sent","display_name":"Sent","special_use":"sent","unread_count":0,"total_count":1}
        ]
        """.utf8))

        #expect(MessageRowCorrespondent.isOutgoingView(
            selection: .folder(accountId: "a", path: "[Gmail]/Sent", displayName: "Sent"),
            folders: folders
        ))
        #expect(MessageRowCorrespondent.isOutgoingView(
            selection: .folder(accountId: "a", path: "Drafts", displayName: "Drafts"),
            folders: folders
        ))
        #expect(!MessageRowCorrespondent.isOutgoingView(
            selection: .folder(accountId: "a", path: "INBOX", displayName: "Inbox"),
            folders: folders
        ))
        #expect(!MessageRowCorrespondent.isOutgoingView(
            selection: .folder(accountId: "a", path: "Sent", displayName: "Sent"),
            folders: folders
        ))
    }

    private func makeMessage(to: [EmailAddress], isDraft: Bool = false) -> MessageSummary {
        MessageSummary(
            id: "message-1",
            accountId: "account-1",
            folderPath: "INBOX",
            uid: 1,
            threadId: "thread-1",
            subject: "Subject",
            from: EmailAddress(name: "Me", address: "me@example.com"),
            to: to,
            dateTs: 1,
            snippet: "",
            isRead: true,
            isStarred: false,
            isDraft: isDraft,
            hasAttachments: false,
            needsReply: false,
            isVip: true
        )
    }
}
