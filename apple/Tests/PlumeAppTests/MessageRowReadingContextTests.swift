import Foundation
import PlumeModels
import Testing
@testable import PlumeApp

@Suite("Message Row Reading Context")
struct MessageRowReadingContextTests {
    @Test(arguments: ["", "  \t\n"])
    func blankSubjectsUseLocalizedPlaceholder(subject: String) {
        let message = makeMessage(subject: subject)

        #expect(MessageRowReadingContext(message: message, localeCode: "en").subject == "(No Subject)")
        #expect(MessageRowReadingContext(message: message, localeCode: "zh-Hans").subject == "（无主题）")
    }

    @Test func tooltipPreservesTheFullSubjectAndIncludesLocalDateAndTime() {
        let subject = "  Re: [设计] `v2` & <approved> — "
            + String(repeating: "Annual renewal / 年度续约 ", count: 10)
        let context = MessageRowReadingContext(
            message: makeMessage(subject: subject),
            localeCode: "en",
            timeZone: .gmt
        )

        #expect(context.subject == subject)
        #expect(context.tooltip.hasSuffix("\n" + subject))
        #expect(context.accessibilityText == subject + " · " + context.absoluteTime)
        #expect(context.tooltip.contains("Dec 31, 2025"))
        #expect(context.tooltip.contains("11:07"))
    }

    @Test func localTimeZoneCanRollTheSameMessageIntoTheNextYear() {
        let message = makeMessage(subject: "跨年邮件")
        let context = MessageRowReadingContext(
            message: message,
            localeCode: "zh-Hans",
            timeZone: TimeZone(secondsFromGMT: 8 * 3600)!
        )

        #expect(context.absoluteTime.contains("2026年1月1日"))
        #expect(context.absoluteTime.contains("7:07"))
        #expect(context.accessibilityText.hasPrefix("跨年邮件 · "))
        #expect(context.accessibilityText.hasSuffix(context.absoluteTime))
    }

    private func makeMessage(subject: String) -> MessageSummary {
        MessageSummary(
            id: "message-1",
            accountId: "account-1",
            folderPath: "INBOX",
            uid: 1,
            threadId: "thread-1",
            subject: subject,
            from: EmailAddress(address: "sender@example.com"),
            to: [],
            dateTs: 1_767_222_420, // 2025-12-31 23:07 UTC
            snippet: "",
            isRead: true,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false
        )
    }
}
