import Foundation
import PlumeModels
import PlumeProductivityUI
import Testing

@Suite
struct BriefingRowPresentationTests {
    @Test(arguments: ["en_US", "zh_Hans"])
    func sameDayShowsTimeWithFullDateAvailable(_ localeID: String) throws {
        let date = try #require(presentation(
            timestamp: 1_798_795_800, relativeTo: 1_798_797_600, localeID: localeID
        ).date)
        #expect(date.compact.contains(":30"))
        #expect(!date.compact.contains("2027"))
        #expect(date.full.contains("2027"))
        #expect(date.full.contains(":30"))
    }

    @Test(arguments: ["en_US", "zh_Hans"])
    func adjacentDayUsesMonthAndDayAndYearWhenNeeded(_ localeID: String) throws {
        let sameYear = try #require(presentation(
            timestamp: 1_798_795_800, relativeTo: 1_798_884_000, localeID: localeID
        ).date)
        let previousYear = try #require(presentation(
            timestamp: 1_798_709_400, relativeTo: 1_798_797_600, localeID: localeID
        ).date)

        #expect(sameYear.compact.contains(localeID == "en_US" ? "Jan" : "1月"))
        #expect(!sameYear.compact.contains("2027"))
        #expect(previousYear.compact.contains(localeID == "en_US" ? "Dec" : "12月"))
        #expect(previousYear.compact.contains("2026"))
        #expect(previousYear.full.contains(":30"))
    }

    @Test(arguments: [Int64(0), Int64(-1)])
    func missingTimestampOmitsShortAndFullDate(_ timestamp: Int64) {
        #expect(presentation(timestamp: timestamp, relativeTo: 1_798_797_600, localeID: "en_US").date == nil)
    }

    @Test func fullSubjectAndLocalizedFallbackAreAvailable() {
        let english = "Release readiness review for the new mailbox migration and rollout across managed accounts"
        let chinese = "关于新邮箱迁移、分批上线以及多账号兼容性验收的跨团队评审议程，请提前确认负责事项"
        #expect(presentation(subject: english, localeID: "en_US").subject == english)
        #expect(presentation(subject: chinese, localeID: "zh_Hans").subject == chinese)
        #expect(presentation(subject: "", localeID: "en_US").subject == "(No Subject)")
        #expect(presentation(subject: "", localeID: "zh_Hans").subject == "（无主题）")
    }

    private func presentation(
        subject: String = "Subject",
        timestamp: Int64 = 0,
        relativeTo referenceTimestamp: TimeInterval = 1_798_797_600,
        localeID: String
    ) -> BriefingRowPresentation {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return BriefingRowPresentation(
            item: BriefingItem(
                messageId: "message",
                senderName: "Sender",
                subject: subject,
                summary: "Summary",
                dateTs: timestamp
            ),
            noSubjectLabel: localeID == "en_US" ? "(No Subject)" : "（无主题）",
            locale: Locale(identifier: localeID),
            now: Date(timeIntervalSince1970: referenceTimestamp),
            calendar: calendar
        )
    }
}
