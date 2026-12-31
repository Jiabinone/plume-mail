import Foundation
import Testing
@testable import PlumeModels

@Test func inboxInsightsReportDecodesRustSnakeCasePayload() throws {
    let rawJson = """
    {
      "generated_at_ts": 1768921200,
      "account_id": "work",
      "overview": {
        "window_days": 30,
        "total_received": 42,
        "unread_count": 7,
        "starred_count": 3,
        "needs_reply_count": 4,
        "read_rate_pct": 83.3,
        "avg_per_day": 1.4,
        "peak_hour_utc": 14
      },
      "daily_volume": [
        { "day_key": "2026-01-19", "received": 12, "unread": 2 },
        { "day_key": "2026-01-20", "received": 30, "unread": 5 }
      ],
      "categories": [
        { "category": "primary", "count": 25, "share_pct": 59.5 },
        { "category": "updates", "count": 17, "share_pct": 40.5 }
      ],
      "hourly_distribution": [
        { "hour": 0, "count": 0 },
        { "hour": 14, "count": 18 }
      ],
      "top_senders": [
        {
          "sender_addr": "founder@acme.io",
          "sender_name": "Acme Founder",
          "total_count": 11,
          "unread_count": 2,
          "read_rate_pct": 81.8
        },
        {
          "sender_addr": "alerts@service.dev",
          "sender_name": null,
          "total_count": 6,
          "unread_count": 0,
          "read_rate_pct": 100.0
        }
      ]
    }
    """

    let report = try JSONDecoder().decode(InboxInsightsReport.self, from: Data(rawJson.utf8))
    #expect(report.generatedAtTs == 1_768_921_200)
    #expect(report.accountId == "work")
    #expect(!report.isEmpty)
    #expect(report.overview.windowDays == 30)
    #expect(report.overview.totalReceived == 42)
    #expect(report.overview.formattedReadRate == "83.3%")
    #expect(report.overview.formattedAvgPerDay == "1.4")
    #expect(report.maxDailyReceived == 30)
    #expect(report.maxHourlyCount == 18)
    #expect(report.dailyVolume[0].shortDateLabel == "01-19")
    #expect(report.topSenders[0].displayTitle == "Acme Founder")
    #expect(report.topSenders[0].searchFilterQuery == "from:founder@acme.io")
    #expect(report.topSenders[1].displayTitle == "alerts@service.dev")
    #expect(report.topSenders[1].formattedReadRate == "100%")
}

@Test func inboxInsightsHelpersHandleEmptyStateAndFormatting() {
    let emptyReport = InboxInsightsReport(
        generatedAtTs: 1_768_921_200,
        accountId: nil,
        overview: InboxInsightsOverview(
            windowDays: 7,
            totalReceived: 0,
            unreadCount: 0,
            starredCount: 0,
            needsReplyCount: 0,
            readRatePct: 0.0,
            avgPerDay: 0.0,
            peakHourUtc: nil
        ),
        dailyVolume: [],
        categories: [],
        hourlyDistribution: (0..<24).map { HourlyBucket(hour: $0, count: 0) },
        topSenders: []
    )

    #expect(emptyReport.isEmpty)
    #expect(emptyReport.maxDailyReceived == 0)
    #expect(emptyReport.maxHourlyCount == 0)
    #expect(emptyReport.overview.formattedReadRate == "0%")
    #expect(emptyReport.overview.formattedAvgPerDay == "0")
    #expect(emptyReport.overview.formattedPeakHourLocal() == nil)

    #expect(InboxInsightsReport.formatPercent(-5.0) == "0%")
    #expect(InboxInsightsReport.formatPercent(105.0) == "100%")
    #expect(InboxInsightsReport.formatPercent(50.0) == "50%")
    #expect(InboxInsightsReport.formatPercent(50.25) == "50.3%")
    #expect(InboxInsightsReport.formatDecimal(-1.0) == "0")
    #expect(InboxInsightsReport.formatDecimal(3.0) == "3")
    #expect(InboxInsightsReport.formatDecimal(3.46) == "3.5")

    // UTC+8 shifts hour 14 -> 22 and hour 20 -> 04
    let utcPlus8 = TimeZone(secondsFromGMT: 8 * 3600)!
    #expect(InboxInsightsReport.localHour(fromUtcHour: 14, timeZone: utcPlus8) == 22)
    #expect(InboxInsightsReport.localHour(fromUtcHour: 20, timeZone: utcPlus8) == 4)
    let shifted = InboxInsightsReport(
        generatedAtTs: 0,
        accountId: nil,
        overview: InboxInsightsOverview(
            windowDays: 7,
            totalReceived: 5,
            unreadCount: 1,
            starredCount: 0,
            needsReplyCount: 0,
            readRatePct: 80.0,
            avgPerDay: 0.7,
            peakHourUtc: 14
        ),
        dailyVolume: [],
        categories: [],
        hourlyDistribution: [HourlyBucket(hour: 14, count: 5)],
        topSenders: []
    )
    let localDist = shifted.localHourlyDistribution(timeZone: utcPlus8)
    #expect(localDist.count == 24)
    #expect(localDist[22].count == 5)
    #expect(shifted.overview.formattedPeakHourLocal(timeZone: utcPlus8) == "22:00")
}

@Test func inboxInsightsL10nEnAndZhParity() {
    let enKeys = Set(InboxInsightsL10n.enTable.keys)
    let zhKeys = Set(InboxInsightsL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        #expect(!InboxInsightsL10n.string(key, localeCode: "en").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!InboxInsightsL10n.string(key, localeCode: "zh-Hans").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    for window in InboxInsightsWindow.allCases {
        #expect(!window.shortLabel(localeCode: "en").isEmpty)
        #expect(!window.shortLabel(localeCode: "zh-Hans").isEmpty)
    }
}
