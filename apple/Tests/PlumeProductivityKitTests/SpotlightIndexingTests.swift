import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

private func makeSampleSummary(
    id: String = "msg-42",
    accountId: String = "acct-work",
    subject: String = "Q4 Architecture Review",
    fromName: String? = "Alice Chen",
    fromAddress: String = "alice@example.com",
    dateTs: Int64 = 1_767_100_000,
    snippet: String = "Please review the attached RFC before Friday afternoon.",
    labels: [MailLabel] = [
        MailLabel(id: "lbl-1", name: "Engineering", color: "indigo"),
        MailLabel(id: "lbl-2", name: "Urgent", color: "red"),
    ]
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: accountId,
        folderPath: "INBOX",
        uid: 101,
        threadId: "thr-\(id)",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: false,
        isStarred: true,
        isDraft: false,
        hasAttachments: false,
        needsReply: true,
        labels: labels
    )
}

@Test func spotlightPreferencesDefaultsClampingCodableAndDemoIsolation() throws {
    let defaults = SpotlightIndexingPreferences()
    #expect(defaults.isEnabled == true)
    #expect(defaults.privacySubjectAndSenderOnly == false)
    #expect(defaults.maxIndexedItems == 500)

    let lowClamped = SpotlightIndexingPreferences(
        isEnabled: false,
        privacySubjectAndSenderOnly: true,
        maxIndexedItems: 10
    )
    #expect(lowClamped.maxIndexedItems == SpotlightIndexingPreferences.minIndexedItems)
    #expect(lowClamped.maxIndexedItems == 50)

    let highClamped = SpotlightIndexingPreferences(maxIndexedItems: 9999)
    #expect(highClamped.maxIndexedItems == SpotlightIndexingPreferences.maxIndexedItemsLimit)
    #expect(highClamped.maxIndexedItems == 2000)

    let encoded = try JSONEncoder().encode(lowClamped)
    let decoded = try JSONDecoder().decode(SpotlightIndexingPreferences.self, from: encoded)
    #expect(decoded == lowClamped)

    let partial = try JSONDecoder().decode(
        SpotlightIndexingPreferences.self,
        from: Data("{\"privacySubjectAndSenderOnly\":true,\"maxIndexedItems\":5}".utf8)
    )
    #expect(partial.isEnabled == true)
    #expect(partial.privacySubjectAndSenderOnly == true)
    #expect(partial.maxIndexedItems == 50)

    let suiteName = "plume.spotlight.test.\(UUID().uuidString)"
    let suiteDefaults = UserDefaults(suiteName: suiteName)!
    defer { suiteDefaults.removePersistentDomain(forName: suiteName) }

    // Demo mode must never persist to or load from UserDefaults
    SpotlightIndexingPreferences.save(lowClamped, to: suiteDefaults, isDemoMode: true)
    #expect(suiteDefaults.data(forKey: SpotlightIndexingPreferences.defaultsKey) == nil)

    SpotlightIndexingPreferences.save(lowClamped, to: suiteDefaults, isDemoMode: false)
    #expect(SpotlightIndexingPreferences.load(from: suiteDefaults, isDemoMode: false) == lowClamped)
    #expect(SpotlightIndexingPreferences.load(from: suiteDefaults, isDemoMode: true) == SpotlightIndexingPreferences())
}

@Test func spotlightRecordMappingPrivacyRedactionAndTruncation() {
    let summary = makeSampleSummary()
    let standardPrefs = SpotlightIndexingPreferences(isEnabled: true, privacySubjectAndSenderOnly: false)
    let standardRecord = SpotlightSearchableRecord.from(
        summary: summary,
        preferences: standardPrefs,
        localeCode: "en"
    )

    #expect(standardRecord.uniqueIdentifier == "plume.message.msg-42")
    #expect(standardRecord.domainIdentifier == "plume.account.acct-work")
    #expect(standardRecord.messageId == "msg-42")
    #expect(standardRecord.title == "Q4 Architecture Review")
    #expect(standardRecord.contentDescription.contains("Alice Chen"))
    #expect(standardRecord.contentDescription.contains("Please review the attached RFC"))
    #expect(standardRecord.keywords.contains("Alice Chen"))
    #expect(standardRecord.keywords.contains("alice@example.com"))
    #expect(standardRecord.keywords.contains("Engineering"))
    #expect(standardRecord.keywords.contains("Urgent"))
    #expect(standardRecord.keywords.contains("Plume Mail"))
    #expect(standardRecord.contentModificationDate == summary.date)

    // Privacy mode redacts snippet completely
    let privacyPrefs = SpotlightIndexingPreferences(isEnabled: true, privacySubjectAndSenderOnly: true)
    let privateRecord = SpotlightSearchableRecord.from(
        summary: summary,
        preferences: privacyPrefs,
        localeCode: "en"
    )
    #expect(privateRecord.contentDescription.contains("Alice Chen"))
    #expect(privateRecord.contentDescription.contains("alice@example.com"))
    #expect(!privateRecord.contentDescription.contains("Please review"))
    #expect(!privateRecord.contentDescription.contains("RFC"))

    // Long snippet truncation (200-char cap on snippet)
    let longToken = String(repeating: "A", count: 260)
    let longSummary = makeSampleSummary(snippet: longToken)
    let longRecord = SpotlightSearchableRecord.from(
        summary: longSummary,
        preferences: standardPrefs,
        localeCode: "en"
    )
    #expect(!longRecord.contentDescription.contains(longToken))
    #expect(longRecord.contentDescription.count <= 260)

    // Empty subject falls back to localized no-subject title
    let emptySubjectSummary = makeSampleSummary(subject: "   \n ")
    let enFallback = SpotlightSearchableRecord.from(
        summary: emptySubjectSummary,
        preferences: standardPrefs,
        localeCode: "en"
    )
    let zhFallback = SpotlightSearchableRecord.from(
        summary: emptySubjectSummary,
        preferences: standardPrefs,
        localeCode: "zh-Hans"
    )
    #expect(enFallback.title == "(No Subject)")
    #expect(zhFallback.title == "（无主题）")

    // Empty snippet + nil sender name should not produce trailing separator
    let minimalSummary = makeSampleSummary(
        fromName: nil,
        fromAddress: "noreply@example.com",
        snippet: "   ",
        labels: [
            MailLabel(id: "l1", name: "Updates", color: "blue"),
            MailLabel(id: "l2", name: "Updates", color: "blue"),
        ]
    )
    let minimalRecord = SpotlightSearchableRecord.from(
        summary: minimalSummary,
        preferences: standardPrefs,
        localeCode: "en"
    )
    #expect(minimalRecord.contentDescription == "noreply@example.com")
    #expect(minimalRecord.keywords == ["noreply@example.com", "Updates", "Plume Mail"])
}

@Test func spotlightIdentifierParsingHandlesValidAndInvalidInputs() {
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "plume.message.msg-123") == "msg-123")
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "plume.message.a.b-c_9") == "a.b-c_9")

    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "plume.message.") == nil)
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "plume.message.   \n") == nil)
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "plume.message.msg\n1") == nil)
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "plume.account.acct-1") == nil)
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "msg-123") == nil)
    #expect(SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: "") == nil)
}

@Test func spotlightBuildRecordsSortsNewestFirstDeduplicatesAndCaps() {
    let older = makeSampleSummary(id: "old", dateTs: 100)
    let newer = makeSampleSummary(id: "new", dateTs: 300)
    let middle = makeSampleSummary(id: "mid", dateTs: 200)
    let duplicateNewer = makeSampleSummary(id: "new", dateTs: 300)

    let prefs = SpotlightIndexingPreferences(maxIndexedItems: 50)
    let records = SpotlightSearchableRecord.buildRecords(
        from: [older, newer, duplicateNewer, middle],
        preferences: prefs,
        localeCode: "en"
    )
    #expect(records.map(\.messageId) == ["new", "mid", "old"])

    // Verify cap enforcement at minIndexedItems (50)
    let many = (0..<75).map { idx in
        makeSampleSummary(id: "m-\(idx)", dateTs: Int64(idx))
    }
    let capped = SpotlightSearchableRecord.buildRecords(
        from: many,
        preferences: prefs,
        localeCode: "en"
    )
    #expect(capped.count == 50)
    #expect(capped.first?.messageId == "m-74")
    #expect(capped.last?.messageId == "m-25")
}

@Test func spotlightL10nHasCompleteEnZhKeyAndPlaceholderParity() throws {
    let en = SpotlightIndexingL10n.en
    let zh = SpotlightIndexingL10n.zhHans

    #expect(!en.isEmpty)
    #expect(Set(en.keys) == Set(zh.keys))

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
    for key in en.keys.sorted() {
        let enVal = en[key] ?? ""
        let zhVal = zh[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans value for \(key)")

        let enMatches = placeholderRegex.numberOfMatches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
        let zhMatches = placeholderRegex.numberOfMatches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
        #expect(enMatches == zhMatches, "Placeholder count mismatch for \(key)")
    }

    #expect(SpotlightIndexingL10n.resolvedLocaleCode(from: "zh_CN") == "zh-Hans")
    #expect(SpotlightIndexingL10n.resolvedLocaleCode(from: "en_US") == "en")
    #expect(SpotlightIndexingL10n.format("spotlight.status.indexed", localeCode: "en", Int64(42)) == "42 Indexed")
    #expect(SpotlightIndexingL10n.format("spotlight.status.indexed", localeCode: "zh-Hans", Int64(42)) == "已索引 42 封")
}

@Test func spotlightErrorFormattingMapsKnownCSIndexErrorsAndPreservesUnknown() {
    let remoteErr = NSError(domain: "CSIndexErrorDomain", code: -1003, userInfo: [NSLocalizedDescriptionKey: "raw -1003"])
    let zhRemote = SpotlightIndexingL10n.userFacingErrorMessage(for: remoteErr, localeCode: "zh-Hans")
    let enRemote = SpotlightIndexingL10n.userFacingErrorMessage(for: remoteErr, localeCode: "en")
    #expect(zhRemote.contains("-1003"))
    #expect(zhRemote.contains("Apple Development"))
    #expect(enRemote.contains("-1003"))
    #expect(enRemote.contains("Apple Development"))

    let unavailableErr = NSError(domain: "CSIndexErrorDomain", code: -1000, userInfo: [NSLocalizedDescriptionKey: "raw -1000"])
    #expect(SpotlightIndexingL10n.userFacingErrorMessage(for: unavailableErr, localeCode: "zh-Hans").contains("-1000"))
    #expect(SpotlightIndexingL10n.userFacingErrorMessage(for: unavailableErr, localeCode: "en").contains("-1000"))

    let quotaErr = NSError(domain: "CSIndexErrorDomain", code: -1004, userInfo: [NSLocalizedDescriptionKey: "raw -1004"])
    #expect(SpotlightIndexingL10n.userFacingErrorMessage(for: quotaErr, localeCode: "zh-Hans").contains("-1004"))

    let unsupportedErr = NSError(domain: "CSIndexErrorDomain", code: -1005, userInfo: [NSLocalizedDescriptionKey: "raw -1005"])
    #expect(SpotlightIndexingL10n.userFacingErrorMessage(for: unsupportedErr, localeCode: "en").contains("-1005"))

    let unknownCSErr = NSError(domain: "CSIndexErrorDomain", code: -9999, userInfo: [NSLocalizedDescriptionKey: "custom cs failure"])
    #expect(SpotlightIndexingL10n.userFacingErrorMessage(for: unknownCSErr, localeCode: "en") == "custom cs failure")

    let otherErr = NSError(domain: "NSPOSIXErrorDomain", code: 2, userInfo: [NSLocalizedDescriptionKey: "No such file"])
    #expect(SpotlightIndexingL10n.userFacingErrorMessage(for: otherErr, localeCode: "zh-Hans") == "No such file")
}
