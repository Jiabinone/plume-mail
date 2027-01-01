import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

private func makeDigestReport(
    windowDays: Int = 30,
    accountId: String? = "work",
    totalReceived: Int,
    unreadCount: Int,
    starredCount: Int = 2,
    needsReplyCount: Int = 0,
    readRatePct: Double? = nil,
    categories: [CategoryBreakdownItem] = [],
    topSenders: [TopSenderInsight] = []
) -> InboxInsightsReport {
    let computedReadRate = readRatePct ?? (
        totalReceived > 0
            ? Double(max(0, totalReceived - unreadCount)) / Double(totalReceived) * 100.0
            : 0.0
    )
    let avgPerDay = Double(totalReceived) / Double(max(1, windowDays))
    return InboxInsightsReport(
        generatedAtTs: 1_798_718_400, // 2026-12-31T12:00:00Z
        accountId: accountId,
        overview: InboxInsightsOverview(
            windowDays: windowDays,
            totalReceived: totalReceived,
            unreadCount: unreadCount,
            starredCount: starredCount,
            needsReplyCount: needsReplyCount,
            readRatePct: computedReadRate,
            avgPerDay: avgPerDay,
            peakHourUtc: totalReceived > 0 ? 14 : nil
        ),
        dailyVolume: [],
        categories: categories,
        hourlyDistribution: (0..<24).map { HourlyBucket(hour: $0, count: 0) },
        topSenders: topSenders
    )
}

@Test func inboxHealthGradeMapsBoundaryScores() {
    #expect(InboxHealthGrade.from(score: 100) == .a)
    #expect(InboxHealthGrade.from(score: 90) == .a)
    #expect(InboxHealthGrade.from(score: 89) == .b)
    #expect(InboxHealthGrade.from(score: 80) == .b)
    #expect(InboxHealthGrade.from(score: 79) == .c)
    #expect(InboxHealthGrade.from(score: 70) == .c)
    #expect(InboxHealthGrade.from(score: 69) == .d)
    #expect(InboxHealthGrade.from(score: 55) == .d)
    #expect(InboxHealthGrade.from(score: 54) == .f)
    #expect(InboxHealthGrade.from(score: 0) == .f)
}

@Test func assessHandlesEmptyCleanModerateAndNoisyReports() {
    let emptyReport = makeDigestReport(totalReceived: 0, unreadCount: 0)
    let emptyAssessment = InboxInsightsDigestEngine.assess(report: emptyReport)
    #expect(emptyAssessment.score == 100)
    #expect(emptyAssessment.grade == .a)
    #expect(emptyAssessment.unreadRatio == 0.0)
    #expect(emptyAssessment.automatedNoiseRatio == 0.0)
    #expect(emptyAssessment.lowReadNoisySenderCount == 0)
    #expect(emptyAssessment.noisySenders.isEmpty)
    #expect(!emptyAssessment.recommendations.isEmpty)

    let cleanReport = makeDigestReport(
        totalReceived: 50,
        unreadCount: 2,
        needsReplyCount: 1,
        categories: [
            CategoryBreakdownItem(category: "primary", count: 44, sharePct: 88.0),
            CategoryBreakdownItem(category: "updates", count: 4, sharePct: 8.0),
            CategoryBreakdownItem(category: "newsletters", count: 2, sharePct: 4.0),
        ],
        topSenders: [
            TopSenderInsight(senderAddr: "lead@acme.io", senderName: "Team Lead", totalCount: 14, unreadCount: 1, readRatePct: 92.9),
        ]
    )
    let cleanAssessment = InboxInsightsDigestEngine.assess(report: cleanReport)
    #expect(cleanAssessment.score >= 90)
    #expect(cleanAssessment.grade == .a)
    #expect(cleanAssessment.noisySenders.isEmpty)
    #expect((1...3).contains(cleanAssessment.recommendations.count))

    let moderateReport = makeDigestReport(
        totalReceived: 50,
        unreadCount: 12,
        needsReplyCount: 3,
        categories: [
            CategoryBreakdownItem(category: "primary", count: 25, sharePct: 50.0),
            CategoryBreakdownItem(category: "updates", count: 10, sharePct: 20.0),
            CategoryBreakdownItem(category: "newsletters", count: 10, sharePct: 20.0),
            CategoryBreakdownItem(category: "promotions", count: 5, sharePct: 10.0),
        ],
        topSenders: [
            TopSenderInsight(senderAddr: "digest@news.dev", senderName: "Weekly Dev", totalCount: 6, unreadCount: 4, readRatePct: 33.3),
        ]
    )
    let moderateAssessment = InboxInsightsDigestEngine.assess(report: moderateReport)
    #expect((65...85).contains(moderateAssessment.score))
    #expect(moderateAssessment.grade == .b || moderateAssessment.grade == .c)
    #expect(moderateAssessment.lowReadNoisySenderCount == 1)
    #expect(moderateAssessment.noisySenders.count == 1)
    #expect((1...3).contains(moderateAssessment.recommendations.count))

    let overloadedReport = makeDigestReport(
        totalReceived: 100,
        unreadCount: 72,
        needsReplyCount: 15,
        categories: [
            CategoryBreakdownItem(category: "primary", count: 20, sharePct: 20.0),
            CategoryBreakdownItem(category: "newsletters", count: 40, sharePct: 40.0),
            CategoryBreakdownItem(category: "promotions", count: 40, sharePct: 40.0),
        ],
        topSenders: [
            TopSenderInsight(senderAddr: "deals@shop.example", senderName: "Mega Deals", totalCount: 18, unreadCount: 17, readRatePct: 5.6),
            TopSenderInsight(senderAddr: "promo@ads.example", senderName: "Ad Blast", totalCount: 14, unreadCount: 12, readRatePct: 14.3),
            TopSenderInsight(senderAddr: "news@spam.example", senderName: "Daily Buzz", totalCount: 10, unreadCount: 8, readRatePct: 20.0),
        ]
    )
    let overloadedAssessment = InboxInsightsDigestEngine.assess(report: overloadedReport)
    #expect(overloadedAssessment.score < 55)
    #expect(overloadedAssessment.grade == .f)
    #expect(overloadedAssessment.lowReadNoisySenderCount == 3)
    #expect(overloadedAssessment.noisySenders.count == 3)
    #expect((1...3).contains(overloadedAssessment.recommendations.count))
}

@Test func noisySendersFiltersAndSortsDeterministically() {
    let report = makeDigestReport(
        totalReceived: 60,
        unreadCount: 25,
        topSenders: [
            // Excluded: totalCount < 3
            TopSenderInsight(senderAddr: "small@example.com", senderName: "Small", totalCount: 2, unreadCount: 2, readRatePct: 0.0),
            // Excluded: readRatePct >= 45.0
            TopSenderInsight(senderAddr: "read@example.com", senderName: "Read Often", totalCount: 10, unreadCount: 5, readRatePct: 50.0),
            // Excluded: boundary exactly 45.0
            TopSenderInsight(senderAddr: "edge@example.com", senderName: "Edge", totalCount: 10, unreadCount: 5, readRatePct: 45.0),
            // Included candidates (5 total, should keep top 4 sorted by unread desc then total desc)
            TopSenderInsight(senderAddr: "c@example.com", senderName: "C Sender", totalCount: 10, unreadCount: 6, readRatePct: 40.0),
            TopSenderInsight(senderAddr: "a@example.com", senderName: "A Sender", totalCount: 8, unreadCount: 7, readRatePct: 12.5),
            TopSenderInsight(senderAddr: "b@example.com", senderName: "B Sender", totalCount: 12, unreadCount: 7, readRatePct: 41.7),
            TopSenderInsight(senderAddr: "d@example.com", senderName: "D Sender", totalCount: 5, unreadCount: 4, readRatePct: 20.0),
            TopSenderInsight(senderAddr: "e@example.com", senderName: "E Sender", totalCount: 4, unreadCount: 3, readRatePct: 25.0),
        ]
    )

    let noisy = InboxInsightsDigestEngine.noisySenders(from: report)
    #expect(noisy.count == 4)
    #expect(noisy.map(\.senderAddr) == [
        "b@example.com", // unread 7, total 12
        "a@example.com", // unread 7, total 8
        "c@example.com", // unread 6, total 10
        "d@example.com", // unread 4, total 5
    ])
    #expect(noisy[0].searchFilterQuery == "from:b@example.com")
}

@Test func markdownDigestFormatsEnZhAndEscapesPipes() {
    let report = makeDigestReport(
        windowDays: 30,
        accountId: nil,
        totalReceived: 20,
        unreadCount: 8,
        needsReplyCount: 2,
        categories: [
            CategoryBreakdownItem(category: "primary", count: 12, sharePct: 60.0),
            CategoryBreakdownItem(category: "newsletters", count: 8, sharePct: 40.0),
        ],
        topSenders: [
            TopSenderInsight(
                senderAddr: "news|team@acme.io",
                senderName: "Acme | Weekly",
                totalCount: 6,
                unreadCount: 5,
                readRatePct: 16.7
            ),
        ]
    )
    let fixedDate = Date(timeIntervalSince1970: 1_798_718_400) // 2026-12-31T12:00:00Z

    let enAssessment = InboxInsightsDigestEngine.assess(report: report, localeCode: "en")
    let mdEn = InboxInsightsDigestEngine.renderMarkdownDigest(
        report: report,
        assessment: enAssessment,
        localeCode: "en",
        generatedAt: fixedDate
    )
    #expect(mdEn.contains("Plume Mail"))
    #expect(mdEn.contains("\(enAssessment.score)/100"))
    #expect(mdEn.contains("Grade \(enAssessment.grade.rawValue)"))
    #expect(mdEn.contains("Acme \\| Weekly"))
    #expect(mdEn.contains("news\\|team@acme.io"))
    #expect(mdEn.contains("2026-12-31"))

    let zhAssessment = InboxInsightsDigestEngine.assess(report: report, localeCode: "zh-Hans")
    let mdZh = InboxInsightsDigestEngine.renderMarkdownDigest(
        report: report,
        assessment: zhAssessment,
        localeCode: "zh-Hans",
        generatedAt: fixedDate
    )
    #expect(mdZh.contains("收件箱效能洞察简报"))
    #expect(mdZh.contains("\(zhAssessment.score)/100"))
    #expect(mdZh.contains("Acme \\| Weekly"))
    #expect(mdZh.contains("高噪发件人"))
}

@Test func jsonDigestIsValidAndRoundTrips() throws {
    let report = makeDigestReport(
        windowDays: 7,
        accountId: "personal",
        totalReceived: 15,
        unreadCount: 5,
        needsReplyCount: 1,
        categories: [
            CategoryBreakdownItem(category: "primary", count: 10, sharePct: 66.7),
            CategoryBreakdownItem(category: "promotions", count: 5, sharePct: 33.3),
        ],
        topSenders: [
            TopSenderInsight(senderAddr: "promo@brand.io", senderName: "Brand Deals", totalCount: 5, unreadCount: 4, readRatePct: 20.0),
        ]
    )
    let assessment = InboxInsightsDigestEngine.assess(report: report, localeCode: "en")
    let fixedDate = Date(timeIntervalSince1970: 1_798_718_400) // 2026-12-31T12:00:00Z

    let json = try InboxInsightsDigestEngine.renderJSONDigest(
        report: report,
        assessment: assessment,
        generatedAt: fixedDate
    )
    let decoded = try JSONDecoder().decode(InboxDigestJSONDocument.self, from: Data(json.utf8))
    #expect(decoded.schemaVersion == 1)
    #expect(decoded.accountId == "personal")
    #expect(decoded.overview == report.overview)
    #expect(decoded.assessment == assessment)
    #expect(decoded.generatedAtIso == "2026-12-31T12:00:00Z")
}

@Test func suggestedFilenameProducesSanitizedDeterministicNames() {
    let fixedDate = Date(timeIntervalSince1970: 1_798_718_400) // 2026-12-31T12:00:00Z
    let mdName = InboxInsightsDigestEngine.suggestedFilename(
        windowDays: 30,
        format: .markdown,
        generatedAt: fixedDate
    )
    let jsonName = InboxInsightsDigestEngine.suggestedFilename(
        windowDays: 7,
        format: .json,
        generatedAt: fixedDate
    )
    let clampedName = InboxInsightsDigestEngine.suggestedFilename(
        windowDays: -5,
        format: .markdown,
        generatedAt: fixedDate
    )

    #expect(mdName == "plume-inbox-digest-30d-2026-12-31.md")
    #expect(jsonName == "plume-inbox-digest-7d-2026-12-31.json")
    #expect(clampedName == "plume-inbox-digest-1d-2026-12-31.md")
    #expect(!mdName.contains("/"))
    #expect(!mdName.contains(":"))
}

@Test func digestL10nEnAndZhParityAndPlaceholdersMatch() throws {
    let enKeys = Set(InboxInsightsDigestL10n.enTable.keys)
    let zhKeys = Set(InboxInsightsDigestL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = InboxInsightsDigestL10n.enTable[key]!
        let zhVal = InboxInsightsDigestL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}
