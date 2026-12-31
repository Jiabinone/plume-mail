import Foundation
import Testing
@testable import PlumeModels

// MARK: - plume:// Routing

@Test func parsesPlumeMessageDeepLinksWithAndWithoutAccount() throws {
    let simple = try #require(PlumeDeepLinkParser.parse("plume://message/msg-123"))
    #expect(simple == .message(id: "msg-123", accountId: nil))

    let withAccount = try #require(
        PlumeDeepLinkParser.parse("plume://message/gmail%3AINBOX%3A110?account=acct-work")
    )
    #expect(withAccount == .message(id: "gmail:INBOX:110", accountId: "acct-work"))

    let withSlashesInId = try #require(
        PlumeDeepLinkParser.parse("plume://message/work%3A%5BGmail%5D%2FSent%20Mail%3A42")
    )
    #expect(withSlashesInId == .message(id: "work:[Gmail]/Sent Mail:42", accountId: nil))

    // Empty message ID is rejected
    #expect(PlumeDeepLinkParser.parse("plume://message/") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://message") == nil)
}

@Test func parsesPlumeSearchDeepLinkAndCapsQueryLength() throws {
    let link = try #require(PlumeDeepLinkParser.parse("plume://search?q=from%3Aalice%40acme.com%20invoice"))
    #expect(link == .search(query: "from:alice@acme.com invoice"))

    // Missing or blank query rejected
    #expect(PlumeDeepLinkParser.parse("plume://search") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://search?q=%20%20") == nil)

    // Length cap at 512 chars
    let longQuery = String(repeating: "a", count: 700)
    let longURL = try #require(URL(string: "plume://search?q=\(longQuery)"))
    let parsedLong = try #require(PlumeDeepLinkParser.parse(longURL))
    if case .search(let q) = parsedLong {
        #expect(q.count == PlumeDeepLinkParser.maxQueryLength)
    } else {
        Issue.record("Expected .search deep link")
    }
}

@Test func parsesPlumeSmartViewRoutesAndAliases() throws {
    let expected: [(String, SmartFolder)] = [
        ("unified_inbox", .unifiedInbox),
        ("needs_reply", .needsReply),
        ("follow_up", .followUp),
        ("snoozed", .snoozed),
        ("otp", .verificationCodes),
        ("verification_codes", .verificationCodes),
        ("starred", .starred),
        ("scheduled", .scheduled),
        ("drafts", .drafts),
        ("sent", .sent),
        ("tempmail", .tempMail),
        ("temp_mail", .tempMail),
        ("needs-reply", .needsReply),
    ]

    for (raw, folder) in expected {
        let parsed = try #require(PlumeDeepLinkParser.parse("plume://view/\(raw)"))
        #expect(parsed == .smartView(folder))
    }

    #expect(PlumeDeepLinkParser.parse("plume://view/nonexistent_view") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://view/") == nil)
}

@Test func parsesPlumeComposeAndMailtoLinks() throws {
    let plumeCompose = try #require(
        PlumeDeepLinkParser.parse(
            "plume://compose?to=alice%40example.com&cc=bob%40example.com&bcc=carol%40example.com&subject=Q4%20Plan&body=Line%201%0ALine%202"
        )
    )
    #expect(
        plumeCompose == .compose(
            to: "alice@example.com",
            cc: "bob@example.com",
            bcc: "carol@example.com",
            subject: "Q4 Plan",
            body: "Line 1\nLine 2"
        )
    )

    // Single recipient mailto with percent-encoded subject & CRLF body
    let singleMailto = try #require(
        PlumeDeepLinkParser.parse(
            "mailto:alice%2Bwork@example.com?subject=Hello%20World%21&body=Hi%20Alice%2C%0D%0A%0D%0ASee%20attached."
        )
    )
    #expect(
        singleMailto == .compose(
            to: "alice+work@example.com",
            cc: "",
            bcc: "",
            subject: "Hello World!",
            body: "Hi Alice,\n\nSee attached."
        )
    )

    // Multiple recipients + case-insensitive RFC 6068 query keys + ?to= combination
    let multiMailto = try #require(
        PlumeDeepLinkParser.parse(
            "mailto:alice@example.com,bob@example.com?TO=dave@example.com&Cc=carol@example.com&BCC=audit@example.com&Subject=Sync"
        )
    )
    #expect(
        multiMailto == .compose(
            to: "alice@example.com,bob@example.com, dave@example.com",
            cc: "carol@example.com",
            bcc: "audit@example.com",
            subject: "Sync",
            body: ""
        )
    )

    // mailto:?subject=... without path recipient is valid per RFC 6068
    let queryOnlyMailto = try #require(PlumeDeepLinkParser.parse("mailto:?subject=Status"))
    #expect(queryOnlyMailto == .compose(to: "", cc: "", bcc: "", subject: "Status", body: ""))

    // Empty mailto: with no fields is rejected
    #expect(PlumeDeepLinkParser.parse("mailto:") == nil)
}

// MARK: - Security Sanitization & Bounds

@Test func rejectsUnknownSchemesAndCrlfOrControlCharInjection() {
    #expect(PlumeDeepLinkParser.parse("https://example.com/message/123") == nil)
    #expect(PlumeDeepLinkParser.parse("javascript:alert(1)") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://unknown/abc") == nil)

    // CRLF / control-char injection in header fields & message IDs must be rejected
    #expect(PlumeDeepLinkParser.parse("plume://message/msg-1%0D%0AX-Injected%3A1") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://message/msg-1?account=acct%0Aevil") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://search?q=hello%00world") == nil)
    #expect(PlumeDeepLinkParser.parse("plume://compose?to=alice@example.com%0D%0ABcc:evil@x.com") == nil)
    #expect(PlumeDeepLinkParser.parse("mailto:alice@example.com?cc=bob@example.com%0ABcc:evil@x.com") == nil)
    #expect(PlumeDeepLinkParser.parse("mailto:alice@example.com?bcc=carol@example.com%0D") == nil)
    #expect(PlumeDeepLinkParser.parse("mailto:alice@example.com?subject=Hi%0D%0ABcc:%20evil@x.com") == nil)
    #expect(PlumeDeepLinkParser.parse("mailto:alice@example.com?body=ok%00evil") == nil)
}

@Test func capsComposeSubjectAndBodyToSafeBounds() throws {
    let longSubject = String(repeating: "S", count: 900)
    let longBody = String(repeating: "B", count: 40_000)
    let url = try #require(
        URL(string: "mailto:alice@example.com?subject=\(longSubject)&body=\(longBody)")
    )
    let parsed = try #require(PlumeDeepLinkParser.parse(url))
    guard case .compose(_, _, _, let subject, let body) = parsed else {
        Issue.record("Expected .compose")
        return
    }
    #expect(subject.count == PlumeDeepLinkParser.maxSubjectLength)
    #expect(body.utf8.count == PlumeDeepLinkParser.maxBodyBytes)

    // Multi-byte UTF-8 body cap must not split scalar boundaries
    let multiByteBody = String(repeating: "你", count: 12_000) // 36,000 UTF-8 bytes
    let encodedBody = try #require(multiByteBody.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed))
    let mbURL = try #require(URL(string: "plume://compose?to=a@b.com&body=\(encodedBody)"))
    let mbParsed = try #require(PlumeDeepLinkParser.parse(mbURL))
    if case .compose(_, _, _, _, let cappedBody) = mbParsed {
        #expect(cappedBody.utf8.count <= PlumeDeepLinkParser.maxBodyBytes)
        #expect(cappedBody.utf8.count >= PlumeDeepLinkParser.maxBodyBytes - 3)
    } else {
        Issue.record("Expected .compose")
    }
}

// MARK: - Builder Round-Trips & Reference Formatting

@Test func builderAndParserRoundTripAcrossAllRoutes() throws {
    let msgURL = try #require(PlumeDeepLinkBuilder.messageURL(id: "work:[Gmail]/Sent Mail:42", accountId: "acct:1"))
    #expect(PlumeDeepLinkParser.parse(msgURL) == .message(id: "work:[Gmail]/Sent Mail:42", accountId: "acct:1"))

    let searchURL = try #require(PlumeDeepLinkBuilder.searchURL(query: "from:boss@acme.com urgent"))
    #expect(PlumeDeepLinkParser.parse(searchURL) == .search(query: "from:boss@acme.com urgent"))

    for folder in SmartFolder.allCases {
        let viewURL = try #require(PlumeDeepLinkBuilder.smartViewURL(folder))
        #expect(PlumeDeepLinkParser.parse(viewURL) == .smartView(folder))
    }

    let composeURL = try #require(
        PlumeDeepLinkBuilder.composeURL(
            to: "alice@example.com",
            cc: "bob@example.com",
            bcc: "carol@example.com",
            subject: "Launch Checklist",
            body: "Line 1\nLine 2"
        )
    )
    #expect(
        PlumeDeepLinkParser.parse(composeURL) == .compose(
            to: "alice@example.com",
            cc: "bob@example.com",
            bcc: "carol@example.com",
            subject: "Launch Checklist",
            body: "Line 1\nLine 2"
        )
    )
}

@Test func messageReferenceFormatterEscapesMarkdownAndFlattensNewlines() {
    let ref = MessageReferenceFormatter.format(
        id: "gmail:INBOX:110",
        subject: "[Action Required]\nReview (Q4) Roadmap\r\n& Budget",
        senderName: "Alice [PM] (Core)",
        receivedDateText: "Dec 31, 2026"
    )

    #expect(ref.deepLink == "plume://message/gmail%3AINBOX%3A110")
    #expect(
        ref.markdownLink
            == "[\\[Action Required\\] Review \\(Q4\\) Roadmap & Budget — Alice \\[PM\\] \\(Core\\)](plume://message/gmail%3AINBOX%3A110)"
    )
    #expect(
        ref.taskSnippet
            == "- [ ] [Action Required] Review (Q4) Roadmap & Budget (Alice [PM] (Core), Dec 31, 2026) — [Plume](plume://message/gmail%3AINBOX%3A110)"
    )
    #expect(!ref.markdownLink.contains("\n"))
    #expect(!ref.taskSnippet.contains("\n"))

    let blankSubjectRef = MessageReferenceFormatter.format(
        id: "msg-2",
        subject: "   \n\t ",
        senderName: "Bob",
        receivedDateText: "10:30 AM",
        emptySubjectFallback: "(No Subject)"
    )
    #expect(blankSubjectRef.markdownLink == "[\\(No Subject\\) — Bob](plume://message/msg-2)")
    #expect(blankSubjectRef.taskSnippet == "- [ ] (No Subject) (Bob, 10:30 AM) — [Plume](plume://message/msg-2)")
}

@Test func formatterAndBuilderHandleSummaryAndInvalidInputsGracefully() {
    let summary = MessageSummary(
        id: "acct1:INBOX:99",
        accountId: "acct1",
        folderPath: "INBOX",
        uid: 99,
        threadId: "t-99",
        subject: "Re: [Urgent] Launch",
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [EmailAddress(name: nil, address: "me@example.com")],
        dateTs: 1_767_168_000,
        snippet: "",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
    let refEn = MessageReferenceFormatter.format(summary: summary, localeCode: "en")
    #expect(refEn.deepLink == "plume://message/acct1%3AINBOX%3A99")
    #expect(refEn.markdownLink.hasPrefix("[Re: \\[Urgent\\] Launch — Alice](plume://message/acct1%3AINBOX%3A99)"))
    #expect(refEn.taskSnippet.hasPrefix("- [ ] Re: [Urgent] Launch (Alice, "))
    #expect(refEn.taskSnippet.hasSuffix("— [Plume](plume://message/acct1%3AINBOX%3A99)"))

    #expect(PlumeDeepLinkBuilder.messageURL(id: "  \n\r ") == nil)
    #expect(PlumeDeepLinkBuilder.searchURL(query: "  \t ") == nil)
    #expect(PlumeDeepLinkParser.parseStrict(URL(string: "https://example.com")!) == .failure(.unsupportedScheme("https")))
    #expect(PlumeDeepLinkParser.parseStrict(URL(string: "plume://bogus/1")!) == .failure(.unknownRoute("bogus")))
    #expect(PlumeDeepLinkParser.parseStrict(URL(string: "plume://compose?subject=hi%0D%0ABcc:x")!) == .failure(.controlCharactersNotAllowed))
}

// MARK: - L10n Parity

@Test func deepLinkL10nHasExactKeyAndFormatSpecifierParity() {
    let enKeys = Set(DeepLinkL10n.enTable.keys)
    let zhKeys = Set(DeepLinkL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)

    for key in enKeys {
        let en = DeepLinkL10n.enTable[key]!
        let zh = DeepLinkL10n.zhHansTable[key]!
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(en.contains("%@") == zh.contains("%@"), "Format specifier mismatch for \(key)")
    }
}
