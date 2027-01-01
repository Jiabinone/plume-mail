import Foundation
import Testing
@testable import PlumeModels

@Test func outOfOfficeConfigCodableRoundTripMatchesRustSnakeCase() throws {
    let original = OutOfOfficeConfig(
        accountId: "acct-work",
        enabled: true,
        startTs: 1_700_000_000,
        endTs: 1_700_500_000,
        subjectPrefix: "Out of Office:",
        bodyTemplate: "On annual leave until Monday.",
        onlyKnownSenders: true,
        replyOncePerSenderDays: 14,
        excludedDomains: ["alerts.example.com", "news.org"],
        updatedAtTs: 1_700_000_123
    )

    let data = try JSONEncoder().encode(original)
    let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    #expect(jsonObject?["account_id"] as? String == "acct-work")
    #expect(jsonObject?["subject_prefix"] as? String == "Out of Office:")
    #expect(jsonObject?["only_known_senders"] as? Bool == true)
    #expect(jsonObject?["reply_once_per_sender_days"] as? Int == 14)

    let decoded = try JSONDecoder().decode(OutOfOfficeConfig.self, from: data)
    #expect(decoded == original)
}

@Test func outOfOfficePreviewReportCodableRoundTrip() throws {
    let report = OutOfOfficePreviewReport(
        accountId: "acct-work",
        evaluatedAtTs: 1_700_200_000,
        eligibleCount: 1,
        skippedCount: 2,
        items: [
            OutOfOfficePreviewItem(
                messageId: "m1",
                senderName: "Alice",
                senderAddr: "alice@partner.io",
                subject: "Roadmap sync",
                dateTs: 1_700_199_000,
                eligible: true,
                skipReason: nil
            ),
            OutOfOfficePreviewItem(
                messageId: "m2",
                senderName: nil,
                senderAddr: "no-reply@github.com",
                subject: "PR merged",
                dateTs: 1_700_198_000,
                eligible: false,
                skipReason: .automatedOrList
            ),
            OutOfOfficePreviewItem(
                messageId: "m3",
                senderName: "Bob",
                senderAddr: "bob@client.io",
                subject: "Follow up",
                dateTs: 1_700_197_000,
                eligible: false,
                skipReason: .cooldownActive
            ),
        ]
    )

    let data = try JSONEncoder().encode(report)
    let decoded = try JSONDecoder().decode(OutOfOfficePreviewReport.self, from: data)
    #expect(decoded == report)
    #expect(decoded.items[1].skipReason == .automatedOrList)
    #expect(decoded.items[2].skipReason == .cooldownActive)
}

@Test func outOfOfficeScheduleStatusAndDomainNormalization() {
    let now: Int64 = 1_700_200_000

    let offCfg = OutOfOfficeConfig(accountId: "a", enabled: false, startTs: now - 100, endTs: now + 100)
    #expect(offCfg.scheduleStatus(nowTs: now) == .off)

    let activeCfg = OutOfOfficeConfig(accountId: "a", enabled: true, startTs: now - 100, endTs: now + 100)
    #expect(activeCfg.scheduleStatus(nowTs: now) == .active)
    #expect(!activeCfg.hasInvertedSchedule)

    let scheduledCfg = OutOfOfficeConfig(accountId: "a", enabled: true, startTs: now + 100, endTs: now + 500)
    #expect(scheduledCfg.scheduleStatus(nowTs: now) == .scheduled)

    let expiredCfg = OutOfOfficeConfig(accountId: "a", enabled: true, startTs: now - 500, endTs: now - 100)
    #expect(expiredCfg.scheduleStatus(nowTs: now) == .expired)

    let invertedCfg = OutOfOfficeConfig(accountId: "a", enabled: true, startTs: now + 500, endTs: now + 100)
    #expect(invertedCfg.hasInvertedSchedule)

    // Cooldown clamping
    let clampedLow = OutOfOfficeConfig(accountId: "a", replyOncePerSenderDays: 0)
    #expect(clampedLow.replyOncePerSenderDays == 1)
    let clampedHigh = OutOfOfficeConfig(accountId: "a", replyOncePerSenderDays: 99)
    #expect(clampedHigh.replyOncePerSenderDays == 30)

    // Domain normalization
    #expect(OutOfOfficeConfig.normalizeExcludedDomain("  @Alerts.Example.COM. ") == "alerts.example.com")
    #expect(OutOfOfficeConfig.normalizeExcludedDomain("*.news.org") == "news.org")
    #expect(OutOfOfficeConfig.normalizeExcludedDomain("localhost") == nil)
    #expect(OutOfOfficeConfig.normalizeExcludedDomain("bad domain.com") == nil)
}

@Test func outOfOfficeBilingualPresetsArePopulatedInEnAndZh() {
    for preset in OutOfOfficePresetKind.allCases {
        let enTitle = preset.title(localeCode: "en")
        let zhTitle = preset.title(localeCode: "zh-Hans")
        #expect(!enTitle.isEmpty)
        #expect(!zhTitle.isEmpty)
        #expect(enTitle != zhTitle)

        #expect(!preset.subjectPrefix(localeCode: "en").isEmpty)
        #expect(!preset.subjectPrefix(localeCode: "zh-Hans").isEmpty)
        #expect(!preset.bodyTemplate(localeCode: "en").isEmpty)
        #expect(!preset.bodyTemplate(localeCode: "zh-Hans").isEmpty)
    }
}

@Test func outOfOfficeL10nHas100PercentEnZhKeyAndFormatParity() throws {
    let enKeys = Set(OutOfOfficeL10n.enTable.keys)
    let zhKeys = Set(OutOfOfficeL10n.zhHansTable.keys)

    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let formatRegex = try NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|ld|d|@|f|\\.\\d+f)")

    for key in enKeys.sorted() {
        let enVal = try #require(OutOfOfficeL10n.enTable[key])
        let zhVal = try #require(OutOfOfficeL10n.zhHansTable[key])
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enSpecs = formatRegex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal)).map {
            String(enVal[Range($0.range, in: enVal)!])
        }
        let zhSpecs = formatRegex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal)).map {
            String(zhVal[Range($0.range, in: zhVal)!])
        }
        #expect(enSpecs == zhSpecs, "Format specifier mismatch for key \(key): EN=\(enSpecs) ZH=\(zhSpecs)")
    }

    // Verify all skip reasons localize cleanly in both languages
    for reason in OutOfOfficeSkipReason.allCases {
        let en = reason.localizedLabel(localeCode: "en")
        let zh = reason.localizedLabel(localeCode: "zh-Hans")
        #expect(!en.hasPrefix("ooo."))
        #expect(!zh.hasPrefix("ooo."))
    }
}

@Test func outOfOfficeReplyLogEntryCodableRoundTripMatchesRustSnakeCase() throws {
    let entry = OutOfOfficeReplyLogEntry(
        accountId: "gmail",
        senderAddr: "david@partner.dev",
        lastRepliedTs: 1_700_123_456
    )
    let data = try JSONEncoder().encode(entry)
    let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    #expect(jsonObject?["account_id"] as? String == "gmail")
    #expect(jsonObject?["sender_addr"] as? String == "david@partner.dev")
    #expect((jsonObject?["last_replied_ts"] as? NSNumber)?.int64Value == 1_700_123_456)

    let decoded = try JSONDecoder().decode(OutOfOfficeReplyLogEntry.self, from: data)
    #expect(decoded == entry)
    #expect(decoded.id == "gmail:david@partner.dev")
}
