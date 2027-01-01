import PlumeModels
import Testing
@testable import PlumeApp

@Suite("Reader Toolbar Status")
struct ReaderToolbarStatusTests {
    @Test func collapsedActionsReportHiddenStatesInBothLanguages() {
        let message = activeMessage()

        let english = ReaderToolbarStatus(message, isDraft: false, isExpanded: false, localeCode: "en")
        #expect(english.showsStatusIndicator)
        #expect(english.name == "Expand more actions")
        #expect(english.value == "Collapsed. Snoozed, Follow-up, Pinned, Needs Reply, Muted, Updates, Labels (Review, Work)")
        #expect(english.help == "Expand more actions\nSnoozed, Follow-up, Pinned, Needs Reply, Muted, Updates, Labels (Review, Work)")

        let chinese = ReaderToolbarStatus(message, isDraft: false, isExpanded: false, localeCode: "zh-Hans")
        #expect(chinese.showsStatusIndicator)
        #expect(chinese.name == "展开更多操作")
        #expect(chinese.value == "已收起。已推迟、跟进提醒、已置顶、待回复、已静音、通知动态、标签（Review、Work）")
        #expect(chinese.help == "展开更多操作\n已推迟、跟进提醒、已置顶、待回复、已静音、通知动态、标签（Review、Work）")
    }

    @Test(arguments: ["en", "zh-Hans"])
    func expandedActionsNameTheirGroupWithoutRepeatingVisibleStates(locale: String) {
        let status = ReaderToolbarStatus(activeMessage(), isDraft: false, isExpanded: true, localeCode: locale)

        #expect(!status.showsStatusIndicator)
        #expect(status.name == (locale == "zh-Hans" ? "收起更多操作" : "Collapse more actions"))
        #expect(status.value == (locale == "zh-Hans" ? "已展开" : "Expanded"))
        #expect(status.help == status.name)
    }

    @Test func draftOnlyReportsActionsThatItsSecondRowRenders() {
        var message = activeMessage()
        message.isDraft = true

        let status = ReaderToolbarStatus(message, isDraft: true, isExpanded: false, localeCode: "en")
        #expect(status.showsStatusIndicator)
        #expect(status.value == "Collapsed. Pinned, Labels (Review, Work)")
    }

    @Test func switchingToAStarredMessageClearsHiddenStatus() {
        var message = activeMessage()
        #expect(ReaderToolbarStatus(message, isDraft: false, isExpanded: false, localeCode: "en").showsStatusIndicator)

        message = MessageSummary(
            id: "other", accountId: "test", folderPath: "INBOX", uid: 2, threadId: "other",
            subject: "Another message", from: EmailAddress(name: nil, address: "sender@example.com"),
            to: [], dateTs: 0, snippet: "", isRead: true, isStarred: true, isDraft: false,
            hasAttachments: false, needsReply: false
        )
        let status = ReaderToolbarStatus(message, isDraft: false, isExpanded: false, localeCode: "en")
        #expect(!status.showsStatusIndicator)
        #expect(status.name == "Expand more actions")
        #expect(status.value == "Collapsed")
        #expect(status.help == status.name)
    }

    private func activeMessage() -> MessageSummary {
        MessageSummary(
            id: "active", accountId: "test", folderPath: "INBOX", uid: 1, threadId: "active",
            subject: "Active message", from: EmailAddress(name: nil, address: "sender@example.com"),
            to: [], dateTs: 0, snippet: "", isRead: true, isStarred: true, isDraft: false,
            hasAttachments: false, needsReply: true, snoozeUntilTs: 100, followUpAtTs: 200,
            category: .updates, isPinned: true, isMuted: true,
            labels: [MailLabel(id: "review", name: "Review"), MailLabel(id: "work", name: "Work")]
        )
    }
}
