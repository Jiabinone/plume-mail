import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func quoteCleanupOptionsClampsMaxQuoteDepth() {
    var options = QuoteCleanupOptions(maxQuoteDepth: 0)
    #expect(options.maxQuoteDepth == 1)

    options.maxQuoteDepth = 7
    #expect(options.maxQuoteDepth == 3)

    options.maxQuoteDepth = 2
    #expect(options.maxQuoteDepth == 2)
}

@Test func findQuoteBoundaryDetectsStandardMarkersAndIgnoresPlainDraft() {
    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "Hi team,",
        "Here is my update for tomorrow.",
    ]) == nil)

    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "Sounds good!",
        "",
        "On Mon, Jan 1, 2027 at 9:00 AM Alice <alice@example.com> wrote:",
        "> Let's ship today.",
    ]) == 2)

    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "收到，明早同步。",
        "在 2027年1月1日 09:00，张三 <zhangsan@example.com> 写道：",
        "> 请确认版本。",
    ]) == 1)

    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "Approved.",
        "-----Original Message-----",
        "From: Bob",
    ]) == 1)

    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "请查收。",
        "----- 原始邮件 -----",
        "发件人: 李四",
    ]) == 1)

    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "Thanks!",
        "________________________________",
        "From: Carol",
    ]) == 1)

    #expect(ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: [
        "Looks right.",
        "  > Direct quote without attribution",
    ]) == 1)
}

@Test func noOpWhenDraftHasNoQuoteBoundary() {
    let draft = """
    Hi Alex,

    CONFIDENTIALITY NOTICE: This is part of my own drafted text.


    Sent from my iPhone
    """
    let result = ComposeQuoteCleanerEngine.analyze(text: draft, localeCode: "en")
    #expect(!result.hasQuoteBoundary)
    #expect(result.quoteBoundaryLineIndex == nil)
    #expect(!result.hasChanges)
    #expect(result.cleanedText == draft)
    #expect(result.removedLineCount == 0)
    #expect(result.removedCharCount == 0)
    #expect(result.findings.isEmpty)
}

@Test func replyTextAboveBoundaryIsPreservedByteForByte() {
    let freshReplyPrefix = [
        "Hi Alex,",
        "",
        "CONFIDENTIALITY NOTICE: Do not delete this line in my own reply.",
        "",
        "",
        "",
        "Sent from my iPhone — kept intentionally above boundary.",
        "",
    ].joined(separator: "\n")

    let quotedTail = [
        "On Mon, Jan 1, 2027 at 9:00 AM Alice <alice@example.com> wrote:",
        "> Sounds good, let's proceed.",
        "> > Level 2 nested text",
        "> > > Level 3 nested text",
        ">",
        "> CONFIDENTIALITY NOTICE: This email and any attachments are privileged and confidential and intended solely for the addressee.",
        ">",
        "> Sent from my iPhone",
    ].joined(separator: "\n")

    let fullText = freshReplyPrefix + "\n" + quotedTail
    let result = ComposeQuoteCleanerEngine.analyze(text: fullText, localeCode: "en")

    #expect(result.hasQuoteBoundary)
    #expect(result.hasChanges)
    #expect(result.cleanedText.hasPrefix(freshReplyPrefix + "\nOn Mon, Jan 1, 2027"))
    #expect(result.cleanedText.contains("CONFIDENTIALITY NOTICE: Do not delete this line in my own reply."))
    #expect(result.cleanedText.contains("\n\n\n\nSent from my iPhone — kept intentionally above boundary."))
}

@Test func deepQuoteTrimmingRespectsDepthLevelsAndOmissionMarker() {
    let thread = [
        "Got it, thanks!",
        "",
        "On Mon, Alice wrote:",
        "> Level 1 reply",
        "> > Level 2 reply",
        "> > > Level 3 reply",
        "> > > > Level 4 reply",
    ].joined(separator: "\n")

    // Depth 1 with omission marker
    let depth1WithMarker = ComposeQuoteCleanerEngine.analyze(
        text: thread,
        options: QuoteCleanupOptions(
            trimDeepQuotes: true,
            maxQuoteDepth: 1,
            insertOmissionMarker: true
        ),
        localeCode: "en"
    )
    #expect(depth1WithMarker.hasChanges)
    #expect(depth1WithMarker.cleanedText.contains("> Level 1 reply"))
    #expect(!depth1WithMarker.cleanedText.contains("Level 2 reply"))
    #expect(!depth1WithMarker.cleanedText.contains("Level 3 reply"))
    #expect(!depth1WithMarker.cleanedText.contains("Level 4 reply"))
    #expect(depth1WithMarker.cleanedText.contains("[3 deeper quote lines omitted]"))
    #expect(depth1WithMarker.findings.contains { $0.kind == .deepQuote && $0.removedLineCount == 3 })

    // Depth 1 without omission marker
    let depth1NoMarker = ComposeQuoteCleanerEngine.analyze(
        text: thread,
        options: QuoteCleanupOptions(
            trimDeepQuotes: true,
            maxQuoteDepth: 1,
            insertOmissionMarker: false
        ),
        localeCode: "en"
    )
    #expect(!depth1NoMarker.cleanedText.contains("omitted"))
    #expect(depth1NoMarker.removedLineCount == 3)

    // Depth 2 keeps level 1 & 2, trims 3 & 4
    let depth2 = ComposeQuoteCleanerEngine.analyze(
        text: thread,
        options: QuoteCleanupOptions(
            trimDeepQuotes: true,
            maxQuoteDepth: 2,
            insertOmissionMarker: true
        ),
        localeCode: "zh-Hans"
    )
    #expect(depth2.cleanedText.contains("> Level 1 reply"))
    #expect(depth2.cleanedText.contains("> > Level 2 reply"))
    #expect(!depth2.cleanedText.contains("Level 3 reply"))
    #expect(!depth2.cleanedText.contains("Level 4 reply"))
    #expect(depth2.cleanedText.contains("[已省略 2 行深层引用]"))

    // Depth 3 keeps level 1, 2, 3, trims 4
    let depth3 = ComposeQuoteCleanerEngine.analyze(
        text: thread,
        options: QuoteCleanupOptions(
            trimDeepQuotes: true,
            maxQuoteDepth: 3,
            insertOmissionMarker: true
        ),
        localeCode: "en"
    )
    #expect(depth3.cleanedText.contains("> > > Level 3 reply"))
    #expect(!depth3.cleanedText.contains("Level 4 reply"))
    #expect(depth3.cleanedText.contains("[1 deeper quote line omitted]"))
}

@Test func stripsEnglishAndChineseLegalDisclaimersInQuotedTailOnly() {
    let text = [
        "Agreed, let's finalize on Friday.",
        "",
        "-----Original Message-----",
        "From: Legal <legal@corp.example>",
        "Please find the signed PDF attached.",
        "",
        "CONFIDENTIALITY NOTICE: This email and any attachments are privileged and confidential and intended solely for the addressee. If you are not the intended recipient, unauthorized review, use, disclosure, or distribution is strictly prohibited.",
        "",
        "保密声明：本邮件及附件含有机密信息，仅供指定收件人查阅，请勿转发或复制。如您误收本邮件，请立即通知发件人并删除。",
    ].joined(separator: "\n")

    let result = ComposeQuoteCleanerEngine.analyze(text: text, localeCode: "en")
    #expect(result.hasChanges)
    #expect(result.cleanedText.contains("Agreed, let's finalize on Friday."))
    #expect(result.cleanedText.contains("Please find the signed PDF attached."))
    #expect(!result.cleanedText.contains("CONFIDENTIALITY NOTICE"))
    #expect(!result.cleanedText.contains("保密声明"))
    let disclaimerFindings = result.findings.filter { $0.kind == .legalDisclaimer }
    #expect(disclaimerFindings.count == 2)
}

@Test func stripsMobileFootersAndCollapsesExcessBlankLinesInQuotedTailOnly() {
    let text = [
        "See you at 2pm.",
        "",
        "在 2027年1月1日，李明 写道：",
        "> 好的，下午两点见。",
        "",
        "",
        "",
        "",
        "> 补充资料我稍后发群里。",
        "> --",
        "> 发自我的 iPhone",
        "Sent from Outlook for iOS",
    ].joined(separator: "\n")

    let result = ComposeQuoteCleanerEngine.analyze(text: text, localeCode: "zh-Hans")
    #expect(result.hasChanges)
    #expect(result.cleanedText.contains("好的，下午两点见。"))
    #expect(result.cleanedText.contains("补充资料我稍后发群里。"))
    #expect(!result.cleanedText.contains("发自我的 iPhone"))
    #expect(!result.cleanedText.contains("Sent from Outlook for iOS"))
    #expect(!result.cleanedText.contains("\n\n\n"))
    #expect(result.findings.contains { $0.kind == .mobileFooter })
    #expect(result.findings.contains { $0.kind == .excessBlankLines && $0.removedLineCount == 3 })
}

@Test func demoSampleThreadReplyProducesMultiKindFindingsInEnAndZh() {
    for locale in ["en", "zh-Hans"] {
        let sample = ComposeQuoteCleanerEngine.demoSampleThreadReply(localeCode: locale)
        #expect(!sample.isEmpty)
        let result = ComposeQuoteCleanerEngine.analyze(text: sample, localeCode: locale)
        #expect(result.hasQuoteBoundary)
        #expect(result.hasChanges)
        let kinds = Set(result.findings.map(\.kind))
        #expect(kinds.contains(.deepQuote))
        #expect(kinds.contains(.legalDisclaimer))
        #expect(kinds.contains(.mobileFooter))
        #expect(kinds.contains(.excessBlankLines))
    }
}

@Test func quoteCleanerL10nEnAndZhHansKeysAndPlaceholdersMatch() {
    let enKeys = Set(ComposeQuoteCleanerL10n.enTable.keys)
    let zhKeys = Set(ComposeQuoteCleanerL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ComposeQuoteCleanerL10n.enTable[key] ?? ""
        let zhVal = ComposeQuoteCleanerL10n.zhHansTable[key] ?? ""
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty ZH value for \(key)")

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Format placeholder mismatch for key: \(key)")
    }
}

@Test func allRulesDisabledProducesNoChangesEvenWithQuoteBoundary() {
    let sample = ComposeQuoteCleanerEngine.demoSampleThreadReply(localeCode: "en")
    let disabled = QuoteCleanupOptions(
        trimDeepQuotes: false,
        stripLegalDisclaimers: false,
        stripMobileFooters: false,
        collapseExcessBlankLines: false
    )
    let result = ComposeQuoteCleanerEngine.analyze(text: sample, options: disabled, localeCode: "en")
    #expect(result.hasQuoteBoundary)
    #expect(!result.hasChanges)
    #expect(result.cleanedText == sample)
    #expect(result.findings.isEmpty)
}

@Test func disclaimerHeaderMidBlockPreservesPrecedingQuotedSentence() {
    let text = [
        "Confirmed.",
        "",
        "________________________________",
        "See you at Monday's kickoff.",
        "CONFIDENTIALITY NOTICE: This email is privileged and confidential and intended solely for the addressee.",
    ].joined(separator: "\n")

    let result = ComposeQuoteCleanerEngine.analyze(text: text, localeCode: "en")
    #expect(result.hasQuoteBoundary)
    #expect(result.hasChanges)
    #expect(result.cleanedText.contains("See you at Monday's kickoff."))
    #expect(!result.cleanedText.contains("CONFIDENTIALITY NOTICE"))
}
