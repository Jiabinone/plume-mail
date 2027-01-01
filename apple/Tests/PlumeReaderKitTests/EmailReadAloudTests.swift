import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Test func speedPersistenceAndRateMapping() {
    let suiteName = "plume.readAloud.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    #expect(EmailReadAloudSpeed.userDefaultsKey == "plume.readAloud.speed")
    #expect(EmailReadAloudSpeed.loadSaved(from: defaults) == .x1_0)

    EmailReadAloudSpeed.x1_5.save(to: defaults)
    #expect(EmailReadAloudSpeed.loadSaved(from: defaults) == .x1_5)

    // Demo mode must neither read nor overwrite real UserDefaults
    #expect(EmailReadAloudSpeed.loadSaved(from: defaults, isDemoMode: true) == .x1_0)
    EmailReadAloudSpeed.x2_0.save(to: defaults, isDemoMode: true)
    #expect(EmailReadAloudSpeed.loadSaved(from: defaults, isDemoMode: false) == .x1_5)

    // Utterance rate must be monotonic and hit defaultRate at 1.0x
    let rates = EmailReadAloudSpeed.allCases.map {
        $0.utteranceRate(defaultRate: 0.5, minRate: 0.0, maxRate: 1.0)
    }
    #expect(rates[1] == 0.5)
    for idx in 1..<rates.count {
        #expect(rates[idx] > rates[idx - 1])
        #expect(rates[idx] <= 1.0)
    }
    #expect(rates[0] >= 0.0)
    #expect(EmailReadAloudSpeed.x1_25.nextSpeed == .x1_5)
    #expect(EmailReadAloudSpeed.x2_0.nextSpeed == .x0_85)
}

@Test func languageAutoDetectionByCjkRatio() {
    let english = "Weekly Engineering Digest: Please review the RFC before Friday afternoon."
    #expect(EmailReadAloudLanguage.detect(in: english) == .enUS)
    #expect(EmailReadAloudLanguage.enUS.voiceLanguageCode == "en-US")

    let chinese = "本周工程周报：请在周五下午前审阅最新架构设计文档并补充反馈。"
    #expect(EmailReadAloudLanguage.detect(in: chinese) == .zhHans)
    #expect(EmailReadAloudLanguage.zhHans.voiceLanguageCode == "zh-CN")

    // Mixed text below 15% CJK should pick English; at/above 15% should pick Chinese
    let mostlyEnglish = "Hi team, please check the Q4 roadmap document and API specs for 会议."
    #expect(EmailReadAloudLanguage.detect(in: mostlyEnglish) == .enUS)

    let mixedChineseThreshold = "Hi team 中文文档更新请查看"
    #expect(EmailReadAloudLanguage.detect(in: mixedChineseThreshold) == .zhHans)
}

@Test func htmlStrippingAndEntityDecoding() {
    let html = """
    <html>
    <head><style>.hidden { display: none; }</style></head>
    <body>
      <script>console.log('ignored');</script>
      <p>Hello &amp; welcome to &quot;Plume&quot;&nbsp;&lt;Mail&gt; &#39;2026&#39;.</p>
      <blockquote>Quoted previous email should be omitted.</blockquote>
      <p>Second clean paragraph.</p>
    </body>
    </html>
    """
    let doc = EmailReadAloudExtractor.extract(
        subject: "HTML Test",
        textBody: nil,
        htmlBody: html,
        includeQuotes: false
    )
    let joined = doc.chunks.map(\.text).joined(separator: "\n")
    #expect(!joined.contains("display: none"))
    #expect(!joined.contains("console.log"))
    #expect(joined.contains("Hello & welcome to \"Plume\" <Mail> '2026'."))
    #expect(!joined.contains("Quoted previous email"))
    #expect(joined.contains("Second clean paragraph."))

    let docWithQuotes = EmailReadAloudExtractor.extract(
        subject: "HTML Test",
        textBody: nil,
        htmlBody: html,
        includeQuotes: true
    )
    #expect(docWithQuotes.chunks.map(\.text).joined(separator: "\n").contains("Quoted previous email"))
}

@Test func quoteAndSignatureStripping() {
    let body = """
    Thanks for sending the Q4 numbers over!
    I reviewed the rollout schedule and it looks solid.

    > Earlier quote line that should disappear.

    -- 
    Alex Rivera
    Staff Engineer

    On Mon, Dec 30, 2026 at 9:15 AM Bob wrote:
    Here is the original thread.
    """

    let stripped = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: body,
        htmlBody: nil,
        includeQuotes: false
    )
    let strippedText = stripped.chunks.map(\.text).joined(separator: "\n")
    #expect(strippedText.contains("Thanks for sending the Q4 numbers over!"))
    #expect(strippedText.contains("I reviewed the rollout schedule"))
    #expect(!strippedText.contains("Earlier quote line"))
    #expect(!strippedText.contains("Staff Engineer"))
    #expect(!strippedText.contains("original thread"))

    let withQuotes = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: body,
        htmlBody: nil,
        includeQuotes: true
    )
    let withQuotesText = withQuotes.chunks.map(\.text).joined(separator: "\n")
    #expect(withQuotesText.contains("Earlier quote line"))
    #expect(withQuotesText.contains("original thread"))

    let zhReply = """
    收到，方案已经确认，今天下午发布。

    --- 原始邮件 ---
    发件人: 张三 <zhangsan@example.com>
    这是历史回复内容。
    """
    let zhStripped = EmailReadAloudExtractor.extract(
        subject: "发布确认",
        textBody: zhReply,
        htmlBody: nil,
        includeQuotes: false
    )
    let zhJoined = zhStripped.chunks.map(\.text).joined(separator: "\n")
    #expect(zhJoined.contains("收到，方案已经确认"))
    #expect(!zhJoined.contains("历史回复内容"))
}

@Test func longUrlSanitizationAndSentenceChunking() {
    let longUrl = "https://tracking.example.com/click/v2/redirect?utm_source=newsletter&token=abcdef1234567890"
    let longParagraph = String(repeating: "This is a clear sentence about engineering design. ", count: 10)
    let body = "Read the full report at \(longUrl) today.\n\n\(longParagraph)"

    let doc = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: body,
        htmlBody: nil,
        includeQuotes: false
    )
    let joined = doc.chunks.map(\.text).joined(separator: " ")
    #expect(!joined.contains("abcdef1234567890"))
    #expect(joined.contains("tracking.example.com"))
    #expect(doc.chunks.count >= 3)
    for chunk in doc.chunks {
        #expect(!chunk.text.isEmpty)
        #expect(chunk.text.count <= 320)
    }

    // Empty body produces empty chunks even if subject exists
    let emptyDoc = EmailReadAloudExtractor.extract(
        subject: "Only Subject",
        textBody: "   \n ",
        htmlBody: "<style>p{}</style>",
        includeQuotes: false
    )
    #expect(emptyDoc.isEmpty)
    #expect(emptyDoc.estimatedSeconds(fromChunkIndex: 0, speed: .x1_0) == 0)
}

@Test func durationEstimationAcrossSpeeds() {
    let words155 = Array(repeating: "hello", count: 155).joined(separator: " ")
    let enDoc = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: words155,
        htmlBody: nil,
        includeQuotes: false
    )
    let at1x = enDoc.estimatedSeconds(fromChunkIndex: 0, speed: .x1_0)
    let at2x = enDoc.estimatedSeconds(fromChunkIndex: 0, speed: .x2_0)
    #expect(at1x >= 55 && at1x <= 65)
    #expect(at2x >= 25 && at2x <= 35)
    #expect(enDoc.estimatedSeconds(fromChunkIndex: enDoc.chunks.count, speed: .x1_0) == 0)

    let chars240 = String(repeating: "测试", count: 120)
    let zhDoc = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: chars240,
        htmlBody: nil,
        includeQuotes: false
    )
    let zh1x = zhDoc.estimatedSeconds(fromChunkIndex: 0, speed: .x1_0)
    #expect(zhDoc.language == .zhHans)
    #expect(zh1x >= 55 && zh1x <= 65)
}

@Test func localizationEnAndZhHansParity() {
    let enKeys = Set(EmailReadAloudL10n.enTable.keys)
    let zhKeys = Set(EmailReadAloudL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = EmailReadAloudL10n.enTable[key]!
        let zhVal = EmailReadAloudL10n.zhHansTable[key]!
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

    #expect(EmailReadAloudL10n.formatRemainingDuration(seconds: 80, localeCode: "en") == "~1m 20s")
    #expect(EmailReadAloudL10n.formatRemainingDuration(seconds: 80, localeCode: "zh-Hans") == "约 1 分 20 秒")
}

@Test func clientQuotedHtmlContainersStrippedWhenIncludeQuotesFalse() {
    let gmailHtml = """
    <div dir="ltr">
      <p>Sounds good, let's ship tomorrow morning.</p>
      <div class="gmail_attr">On Tue, Dec 30, 2026 at 10:00 AM Alice wrote:</div>
      <div class="gmail_quote gmail_quote_container">
        <div class="gmail_inner">Nested reply line 1.<div>Deeply nested quote line 2.</div></div>
      </div>
      <div class="signature-safe" data-class="gmail_quote">Trailing non-quote note remains intact.</div>
    </div>
    """
    let gmailStripped = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: nil,
        htmlBody: gmailHtml,
        includeQuotes: false
    )
    let gmailJoined = gmailStripped.chunks.map(\.text).joined(separator: "\n")
    #expect(gmailJoined.contains("Sounds good, let's ship tomorrow morning."))
    #expect(!gmailJoined.contains("Nested reply line 1"))
    #expect(!gmailJoined.contains("Deeply nested quote line 2"))
    #expect(!gmailJoined.contains("On Tue, Dec 30"))
    #expect(gmailJoined.contains("Trailing non-quote note remains intact."))

    let gmailKept = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: nil,
        htmlBody: gmailHtml,
        includeQuotes: true
    )
    let gmailKeptJoined = gmailKept.chunks.map(\.text).joined(separator: "\n")
    #expect(gmailKeptJoined.contains("Deeply nested quote line 2"))

    let outlookAppleHtml = """
    <div class="body-main">Confirmed on our side.</div>
    <div id="divRplyFwdMsg"><div>Outlook reply header</div></div>
    <div id="OutlookMessageHeader">From: Bob</div>
    <div class="AppleMailQuote"><div>Apple Mail historical thread</div></div>
    <div class="yahoo_quoted">Yahoo historical quote</div>
    <div class="moz-cite-prefix">Thunderbird cite prefix</div>
    <section class="protonmail_quote"><p>Proton quote</p></section>
    """
    let multiStripped = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: nil,
        htmlBody: outlookAppleHtml,
        includeQuotes: false
    )
    let multiJoined = multiStripped.chunks.map(\.text).joined(separator: "\n")
    #expect(multiJoined.contains("Confirmed on our side."))
    #expect(!multiJoined.contains("Outlook reply header"))
    #expect(!multiJoined.contains("From: Bob"))
    #expect(!multiJoined.contains("Apple Mail historical thread"))
    #expect(!multiJoined.contains("Yahoo historical quote"))
    #expect(!multiJoined.contains("Thunderbird cite prefix"))
    #expect(!multiJoined.contains("Proton quote"))

    let multiKept = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: nil,
        htmlBody: outlookAppleHtml,
        includeQuotes: true
    )
    let multiKeptJoined = multiKept.chunks.map(\.text).joined(separator: "\n")
    #expect(multiKeptJoined.contains("Outlook reply header"))
    #expect(multiKeptJoined.contains("Apple Mail historical thread"))

    // Malformed unclosed quote container should safely truncate without hanging or leaking quote
    let malformedHtml = """
    <p>Lead paragraph stays intact.</p>
    <div class="gmail_quote"><div>Unclosed quoted body that never closes
    """
    let malformedStripped = EmailReadAloudExtractor.extract(
        subject: nil,
        textBody: nil,
        htmlBody: malformedHtml,
        includeQuotes: false
    )
    let malformedJoined = malformedStripped.chunks.map(\.text).joined(separator: "\n")
    #expect(malformedJoined.contains("Lead paragraph stays intact."))
    #expect(!malformedJoined.contains("Unclosed quoted body"))
}
