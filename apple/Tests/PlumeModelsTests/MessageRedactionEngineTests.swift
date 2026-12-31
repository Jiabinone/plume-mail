import Foundation
import Testing
@testable import PlumeModels

@Test func detectsAllSevenSensitiveCategories() {
    let subject = "Urgent: Server 10.24.8.15 key sk-proj-abc123def456ghi789"
    let body = """
    Hi team,
    Please verify using code: 482910 (or 验证码：938102).
    Contact Alex at +86 138-1234-5678 or (415) 555-0199, email alex.chen@example.com.
    Card: 4532-0151-1283-0366
    CN ID: 110105199001011234 / SSN: 123-45-6789
    GitHub token: ghp_1234567890abcdefghijklmnop
    Internal host: 192.168.10.44
    """

    let report = MessageRedactionEngine.scan(subject: subject, body: body)
    #expect(report.subjectFindings.count == 2)
    #expect(report.subjectFindings.contains { $0.category == .ipAddress && $0.matchedText == "10.24.8.15" })
    #expect(report.subjectFindings.contains { $0.category == .secret && $0.matchedText == "sk-proj-abc123def456ghi789" })

    let categoriesInBody = Set(report.bodyFindings.map(\.category))
    #expect(categoriesInBody == Set(RedactionCategory.allCases))
    #expect(report.bodyFindings.contains { $0.category == .otpCode && $0.matchedText == "482910" })
    #expect(report.bodyFindings.contains { $0.category == .otpCode && $0.matchedText == "938102" })
    #expect(report.bodyFindings.contains { $0.category == .phone && $0.matchedText.contains("138-1234-5678") })
    #expect(report.bodyFindings.contains { $0.category == .phone && $0.matchedText == "(415) 555-0199" })
    #expect(report.bodyFindings.contains { $0.category == .email && $0.matchedText == "alex.chen@example.com" })
    #expect(report.bodyFindings.contains { $0.category == .paymentCard && $0.matchedText == "4532-0151-1283-0366" })
    #expect(report.bodyFindings.contains { $0.category == .governmentId && $0.matchedText == "110105199001011234" })
    #expect(report.bodyFindings.contains { $0.category == .governmentId && $0.matchedText == "123-45-6789" })
    #expect(report.bodyFindings.contains { $0.category == .secret && $0.matchedText == "ghp_1234567890abcdefghijklmnop" })
    #expect(report.bodyFindings.contains { $0.category == .ipAddress && $0.matchedText == "192.168.10.44" })
}

@Test func rejectsInvalidLuhnCardNumbersAndFalsePositives() {
    let text = """
    Order #4532-0151-1283-0367 failed checksum.
    All zeros 0000 0000 0000 0000 is rejected.
    HTTP status code 503 and zip code 94107 and version v1.2.3.4 are harmless.
    Invalid IP 999.168.1.1 and invalid SSN 666-12-3456 are ignored.
    """

    let findings = MessageRedactionEngine.scanText(text, target: .body)
    #expect(findings.isEmpty)
}

@Test func resolvesOverlappingMatchesDeterministically() {
    // JWT inside Bearer header should resolve to a single .secret finding spanning the full Bearer token.
    let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U"
    let text = "Authorization: Bearer \(jwt)"
    let findings = MessageRedactionEngine.scanText(text, target: .body)
    #expect(findings.count == 1)
    #expect(findings[0].category == .secret)
    #expect(findings[0].matchedText == "Bearer \(jwt)")
}

@Test func appliesAllThreeRedactionStylesAndOptOuts() {
    let body = "Call +86 13812345678, card 4532-0151-1283-0366, token AKIAIOSFODNN7EXAMPLE, email sec@plume.dev."
    let report = MessageRedactionEngine.scan(subject: "Hello", body: body)

    let labeled = MessageRedactionEngine.applyRedaction(
        to: body,
        findings: report.bodyFindings,
        style: .labeledTag
    )
    #expect(labeled.contains("[REDACTED:PHONE]"))
    #expect(labeled.contains("[REDACTED:CARD]"))
    #expect(labeled.contains("[REDACTED:SECRET]"))
    #expect(labeled.contains("[REDACTED:EMAIL]"))
    #expect(!labeled.contains("13812345678"))
    #expect(!labeled.contains("AKIAIOSFODNN7EXAMPLE"))

    let bullets = MessageRedactionEngine.applyRedaction(
        to: body,
        findings: report.bodyFindings,
        style: .bullets
    )
    #expect(bullets.contains("••••••••"))
    #expect(!bullets.contains("[REDACTED:"))
    #expect(!bullets.contains("sec@plume.dev"))

    let partial = MessageRedactionEngine.applyRedaction(
        to: body,
        findings: report.bodyFindings,
        style: .partialLast4
    )
    #expect(partial.contains("••••5678"))
    #expect(partial.contains("••••0366"))
    #expect(partial.contains("[REDACTED:SECRET]"))
    #expect(partial.contains("[REDACTED:EMAIL]"))

    // Disable email category + opt out the phone finding specifically
    let phoneFindingId = report.bodyFindings.first { $0.category == .phone }!.id
    let selective = MessageRedactionEngine.applyRedaction(
        to: body,
        findings: report.bodyFindings,
        disabledCategories: [.email],
        excludedFindingIds: [phoneFindingId],
        style: .labeledTag
    )
    #expect(selective.contains("+86 13812345678"))
    #expect(selective.contains("sec@plume.dev"))
    #expect(selective.contains("[REDACTED:CARD]"))
    #expect(selective.contains("[REDACTED:SECRET]"))
}

@Test func rendersRedactedMarkdownAndSafeForward() {
    let summary = MessageSummary(
        id: "work:INBOX:99",
        accountId: "work",
        folderPath: "INBOX",
        uid: 99,
        threadId: "thread-99",
        subject: "Token sk-proj-abc123def456ghi789",
        from: EmailAddress(name: "Alice", address: "alice@secretcorp.com"),
        to: [EmailAddress(name: "Bob", address: "bob@plume.dev")],
        dateTs: 1_700_000_000,
        snippet: "OTP 482910",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    let detail = MessageDetail(
        summary: summary,
        cc: [],
        textBody: "Verification code: 482910\nIP: 10.0.0.8"
    )
    let report = MessageRedactionEngine.scan(detail: detail)

    let markdown = MessageRedactionEngine.renderRedactedMarkdown(
        detail: detail,
        report: report,
        style: .labeledTag,
        labels: ["Security"],
        localeCode: "en"
    )
    #expect(markdown.contains("# Token [REDACTED:SECRET]"))
    #expect(markdown.contains("Alice <[REDACTED:EMAIL]>"))
    #expect(markdown.contains("Bob <[REDACTED:EMAIL]>"))
    #expect(markdown.contains("Verification code: [REDACTED:OTP]"))
    #expect(markdown.contains("IP: [REDACTED:IP]"))
    #expect(!markdown.contains("alice@secretcorp.com"))
    #expect(!markdown.contains("482910"))

    let forward = MessageRedactionEngine.renderSafeForward(
        detail: detail,
        report: report,
        style: .labeledTag,
        localeCode: "en"
    )
    #expect(forward.subject == "Fwd: Token [REDACTED:SECRET]")
    #expect(forward.body.contains("Alice <[REDACTED:EMAIL]>"))
    #expect(forward.body.contains("Verification code: [REDACTED:OTP]"))
    #expect(!forward.body.contains("482910"))
}

@Test func cleanEmailProducesZeroFindingsAndValidSegments() {
    let report = MessageRedactionEngine.scan(
        subject: "Q1 Architecture Review",
        body: "Let's meet tomorrow at 14:00 in Conference Room 5F to discuss latency."
    )
    #expect(report.totalCount == 0)
    #expect(report.countByCategory.isEmpty)

    let segments = MessageRedactionEngine.buildPreviewSegments(
        text: report.body,
        findings: report.bodyFindings,
        style: .labeledTag
    )
    #expect(segments.count == 1)
    #expect(segments[0].text == report.body)
    #expect(!segments[0].isRedacted)
}

@Test func preservesUtf16OffsetsWithEmojiAndCjkAndAvoidsDoubleForwardPrefix() {
    let summary = MessageSummary(
        id: "work:INBOX:100",
        accountId: "work",
        folderPath: "INBOX",
        uid: 100,
        threadId: "thread-100",
        subject: "Fwd: 🔐 登录验证码 654321",
        from: EmailAddress(name: "安全中心", address: "security@example.cn"),
        to: [EmailAddress(name: "张三", address: "zhangsan@example.cn")],
        dateTs: 1_700_000_000,
        snippet: "验证码：654321",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    let body = "你好 👋，您的动态码：654321，如有疑问请联系 13900139000。"
    let detail = MessageDetail(
        summary: summary,
        cc: [EmailAddress(name: "Audit", address: "audit@example.cn")],
        textBody: body
    )
    let report = MessageRedactionEngine.scan(detail: detail)

    let forward = MessageRedactionEngine.renderSafeForward(
        detail: detail,
        report: report,
        style: .bullets,
        localeCode: "zh-Hans"
    )
    #expect(forward.subject == "Fwd: 🔐 登录验证码 ••••••••")
    #expect(!forward.subject.hasPrefix("Fwd: Fwd:"))
    #expect(forward.body.contains("你好 👋，您的动态码：••••••••，如有疑问请联系 ••••••••。"))
    #expect(forward.body.contains("发件人：安全中心 <••••••••>"))

    let highlightedSegments = MessageRedactionEngine.buildPreviewSegments(
        text: body,
        findings: report.bodyFindings,
        style: .partialLast4,
        showOriginalHighlighted: true
    )
    #expect(highlightedSegments.map(\.text).joined() == body)
    #expect(highlightedSegments.filter(\.isRedacted).count == 2)
}

@Test func detectsEmailsFollowedBySentencePunctuationAndMultiLevelDomains() {
    let text = "Reach support@mail.example.co.uk. Or ping ops-1+alert@sub.domain.org, and dev@plume.io。"
    let findings = MessageRedactionEngine.scanText(text, target: .body)
    let emails = findings.filter { $0.category == .email }.map(\.matchedText)
    #expect(emails == [
        "support@mail.example.co.uk",
        "ops-1+alert@sub.domain.org",
        "dev@plume.io",
    ])
}

@Test func redactionL10nEnAndZhHansKeysAndPlaceholdersMatch() {
    let enKeys = Set(MessageRedactionL10n.enTable.keys)
    let zhKeys = Set(MessageRedactionL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let regex = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?[@d]|%lld")
    for key in enKeys {
        let enVal = MessageRedactionL10n.enTable[key] ?? ""
        let zhVal = MessageRedactionL10n.zhHansTable[key] ?? ""
        #expect(!enVal.isEmpty, "Empty EN value for \(key)")
        #expect(!zhVal.isEmpty, "Empty ZH value for \(key)")

        let enMatches = regex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = regex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    for category in RedactionCategory.allCases {
        #expect(!category.localizedTitle(localeCode: "en").isEmpty)
        #expect(!category.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
    for style in RedactionStyle.allCases {
        #expect(!style.localizedTitle(localeCode: "en").isEmpty)
        #expect(!style.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}
