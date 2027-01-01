import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func cleanDraftAndEmptyBodyProduceHiddenReport() {
    let emptyReport = OutboundLinkSanitizerEngine.analyze(in: "   \n\n ")
    #expect(emptyReport.items.isEmpty)
    #expect(emptyReport.trackedCount == 0)
    #expect(emptyReport.totalStrippedParams == 0)
    #expect(emptyReport.insecureCount == 0)
    #expect(emptyReport.punycodeCount == 0)
    #expect(emptyReport.shouldDisplay == false)

    let cleanDraft = """
    Hi Alex,

    Please review [Release Notes](https://docs.example.com/releases/q4) and
    https://status.example.com/uptime?env=prod.

    -- 
    Jiabin
    """
    let cleanReport = OutboundLinkSanitizerEngine.analyze(in: cleanDraft)
    #expect(cleanReport.items.isEmpty)
    #expect(cleanReport.shouldDisplay == false)
}

@Test func analyzeExtractsTrackedUrlsPreservingPunctuationAndBalancedParens() {
    let body = """
    Check https://example.com/post?utm_source=x&id=42&fbclid=abc123.
    Also see (https://en.wikipedia.org/wiki/Swift_(programming_language)?si=999),
    [Release](https://example.org/docs?gclid=xyz&page=2)
    请看 https://news.example.net/item?utm_medium=social，谢谢！
    """

    let report = OutboundLinkSanitizerEngine.analyze(in: body)
    #expect(report.shouldDisplay == true)
    #expect(report.trackedCount == 4)
    #expect(report.totalStrippedParams == 5)
    #expect(report.items.count == 4)

    #expect(report.items[0].rawUrl == "https://example.com/post?utm_source=x&id=42&fbclid=abc123")
    #expect(report.items[0].cleanUrl == "https://example.com/post?id=42")
    #expect(report.items[0].strippedParams == ["utm_source", "fbclid"])
    #expect(report.items[0].risks.contains(.trackingParams))

    #expect(report.items[1].rawUrl == "https://en.wikipedia.org/wiki/Swift_(programming_language)?si=999")
    #expect(report.items[1].cleanUrl == "https://en.wikipedia.org/wiki/Swift_(programming_language)")
    #expect(report.items[1].strippedParams == ["si"])

    #expect(report.items[2].rawUrl == "https://example.org/docs?gclid=xyz&page=2")
    #expect(report.items[2].cleanUrl == "https://example.org/docs?page=2")
    #expect(report.items[2].strippedParams == ["gclid"])

    #expect(report.items[3].rawUrl == "https://news.example.net/item?utm_medium=social")
    #expect(report.items[3].cleanUrl == "https://news.example.net/item")
    #expect(report.items[3].strippedParams == ["utm_medium"])
}

@Test func analyzeDetectsHttpPunycodeExcessiveLengthAndDuplicates() {
    let longSuffix = String(repeating: "a", count: 130)
    let longUrl = "https://docs.example.com/guide/\(longSuffix)"
    let body = """
    http://staging.example.com/login
    https://xn--bcher-kva.example/shop?utm_source=mail
    https://xn--bcher-kva.example/shop?utm_source=mail
    \(longUrl)
    """

    let report = OutboundLinkSanitizerEngine.analyze(in: body)
    #expect(report.shouldDisplay == true)
    #expect(report.items.count == 3)
    #expect(report.insecureCount == 1)
    #expect(report.punycodeCount == 1)
    #expect(report.trackedCount == 1)
    #expect(report.totalStrippedParams == 1)

    let httpItem = report.items[0]
    #expect(httpItem.risks == [.insecureHttp])
    #expect(httpItem.strippedParams.isEmpty)
    #expect(httpItem.occurrenceCount == 1)

    let punyItem = report.items[1]
    #expect(punyItem.host == "xn--bcher-kva.example")
    #expect(punyItem.cleanUrl == "https://xn--bcher-kva.example/shop")
    #expect(punyItem.risks.contains(.trackingParams))
    #expect(punyItem.risks.contains(.punycodeHost))
    #expect(punyItem.occurrenceCount == 2)

    let longItem = report.items[2]
    #expect(longItem.risks == [.excessiveLength])
    #expect(longItem.rawUrl.count > 140)
}

@Test func sanitizeAllAndSinglePreserveMarkdownWhitespaceSignaturesAndPrefixSimilarUrls() {
    let empty = OutboundLinkSanitizerEngine.sanitizeAll(in: "")
    #expect(empty.body == "")
    #expect(empty.replacedCount == 0)
    #expect(empty.removedParams == 0)

    let body = """
    Hi Alex,

    Read [Release](https://example.com/a?utm_source=x&fbclid=1) first,
    then check https://example.com/a?utm_source=x&fbclid=1&ref=2,
    and bare https://example.com/a?utm_source=x&fbclid=1.

    -- 
    Jiabin
    https://clean.example.com/sig
    """

    let single = OutboundLinkSanitizerEngine.sanitizeSingle(
        rawUrl: "https://example.com/a?utm_source=x&fbclid=1",
        cleanUrl: "https://example.com/a",
        in: body
    )
    #expect(single.replacedCount == 2)
    #expect(single.body.contains("[Release](https://example.com/a)"))
    #expect(single.body.contains("https://example.com/a."))
    #expect(single.body.contains("https://example.com/a?utm_source=x&fbclid=1&ref=2,"))
    #expect(single.body.contains("\n-- \nJiabin\nhttps://clean.example.com/sig"))

    let all = OutboundLinkSanitizerEngine.sanitizeAll(in: body)
    #expect(all.replacedCount == 3)
    #expect(all.removedParams == 6)
    #expect(all.body.contains("[Release](https://example.com/a)"))
    #expect(all.body.contains("https://example.com/a?ref=2,"))
    #expect(all.body.contains("https://example.com/a."))
    #expect(all.body.contains("\n-- \nJiabin\nhttps://clean.example.com/sig"))

    let nonMatch = OutboundLinkSanitizerEngine.sanitizeSingle(
        rawUrl: "https://not-present.example/x?utm_source=1",
        cleanUrl: "https://not-present.example/x",
        in: body
    )
    #expect(nonMatch.replacedCount == 0)
    #expect(nonMatch.body == body)
}

@Test func convertToMarkdownLinkWrapsBareUrlsWithoutDoubleWrappingMarkdown() {
    let longSuffix = String(repeating: "segment/", count: 16) + "guide"
    let longUrl = "https://docs.example.com/\(longSuffix)?utm_source=share"
    let cleanLongUrl = "https://docs.example.com/\(longSuffix)"

    let body = """
    Already linked: [Guide](\(longUrl))
    Bare link: \(longUrl).
    """

    let converted = OutboundLinkSanitizerEngine.convertToMarkdownLink(url: longUrl, in: body)
    #expect(converted.convertedCount == 1)
    #expect(converted.body.contains("Already linked: [Guide](\(longUrl))"))
    #expect(converted.body.contains("Bare link: [docs.example.com](\(cleanLongUrl))."))
}

@Test func demoSampleTriggersActionableFindingsInBothLocales() {
    for locale in ["en", "zh-Hans"] {
        let sample = OutboundLinkSanitizerEngine.demoSample(localeCode: locale)
        let report = OutboundLinkSanitizerEngine.analyze(in: sample)
        #expect(report.shouldDisplay == true)
        #expect(report.trackedCount >= 2)
        #expect(report.insecureCount >= 1)

        let cleaned = OutboundLinkSanitizerEngine.sanitizeAll(in: sample)
        #expect(cleaned.replacedCount >= 2)
        #expect(cleaned.removedParams >= 3)
        let after = OutboundLinkSanitizerEngine.analyze(in: cleaned.body)
        #expect(after.trackedCount == 0)
    }
}

@Test func preferencesRoundTripAndDemoIsolation() {
    let suiteName = "plume.tests.outbound_link_sanitizer.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(OutboundLinkSanitizerPreferences.load(from: defaults, isDemoMode: false).autoCleanOnSend == false)

    OutboundLinkSanitizerPreferences(autoCleanOnSend: true).save(to: defaults, isDemoMode: false)
    #expect(OutboundLinkSanitizerPreferences.load(from: defaults, isDemoMode: false).autoCleanOnSend == true)

    // In --demo mode, load always returns false and save never mutates UserDefaults.
    #expect(OutboundLinkSanitizerPreferences.load(from: defaults, isDemoMode: true).autoCleanOnSend == false)
    OutboundLinkSanitizerPreferences(autoCleanOnSend: false).save(to: defaults, isDemoMode: true)
    #expect(OutboundLinkSanitizerPreferences.load(from: defaults, isDemoMode: false).autoCleanOnSend == true)
}

@Test func outboundLinkSanitizerL10nHasCompleteEnAndZhParity() {
    let enKeys = Set(OutboundLinkSanitizerL10n.enTable.keys)
    let zhKeys = Set(OutboundLinkSanitizerL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = OutboundLinkSanitizerL10n.enTable[key]!
        let zhVal = OutboundLinkSanitizerL10n.zhHansTable[key]!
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


