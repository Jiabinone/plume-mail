import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeComposeKit

// MARK: - Test Fixtures

private func makeTestMessageDetail(
    subject: String = "Project Sync",
    from: EmailAddress = EmailAddress(name: "Alice", address: "alice@example.com"),
    to: [EmailAddress] = [EmailAddress(name: "Me", address: "me@example.com")],
    cc: [EmailAddress] = [],
    messageIdHeader: String? = "<msg-2@example.com>",
    references: [String] = ["<msg-1@example.com>"]
) -> MessageDetail {
    let summary = MessageSummary(
        id: "msg-100",
        accountId: "acc-1",
        folderPath: "INBOX",
        uid: 42,
        messageIdHeader: messageIdHeader,
        threadId: "thr-1",
        subject: subject,
        from: from,
        to: to,
        dateTs: 1_735_276_800,
        snippet: "Hello there",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: true
    )
    return MessageDetail(
        summary: summary,
        cc: cc,
        inReplyTo: references.last,
        references: references,
        textBody: "Body text"
    )
}

// MARK: - MailLabel Model Tests

@Test func mailLabelCodableSnakeCaseRoundtrip() throws {
    let json = """
    {
      "id": "lbl-1",
      "name": "Q4 Launch",
      "color": "teal",
      "position": 3,
      "message_count": 14,
      "created_at_ts": 1735276800,
      "updated_at_ts": 1735279900
    }
    """.data(using: .utf8)!

    let decoded = try JSONDecoder().decode(MailLabel.self, from: json)
    #expect(decoded.id == "lbl-1")
    #expect(decoded.name == "Q4 Launch")
    #expect(decoded.color == "teal")
    #expect(decoded.position == 3)
    #expect(decoded.messageCount == 14)
    #expect(decoded.createdAtTs == 1_735_276_800)
    #expect(decoded.updatedAtTs == 1_735_279_900)

    let encoded = try JSONEncoder().encode(decoded)
    let obj = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    #expect(obj["id"] as? String == "lbl-1")
    #expect(obj["name"] as? String == "Q4 Launch")
    #expect(obj["color"] as? String == "teal")
    #expect(obj["position"] as? Int64 == 3)
    #expect(obj["message_count"] as? UInt64 == 14)
    #expect(obj["created_at_ts"] as? Int64 == 1_735_276_800)
    #expect(obj["updated_at_ts"] as? Int64 == 1_735_279_900)
}

@Test func mailLabelDefensiveDefaultsAndColorNormalization() throws {
    let minimalJson = """
    {
      "name": "客户跟进"
    }
    """.data(using: .utf8)!

    let minimal = try JSONDecoder().decode(MailLabel.self, from: minimalJson)
    #expect(minimal.id == "")
    #expect(minimal.name == "客户跟进")
    #expect(minimal.color == "indigo")
    #expect(minimal.position == 0)
    #expect(minimal.messageCount == 0)
    #expect(minimal.createdAtTs == 0)
    #expect(minimal.updatedAtTs == 0)

    let invalidColorJson = """
    {
      "id": "lbl-2",
      "name": "Urgent",
      "color": "neon-magenta"
    }
    """.data(using: .utf8)!

    let invalidColor = try JSONDecoder().decode(MailLabel.self, from: invalidColorJson)
    #expect(invalidColor.color == "indigo")

    #expect(MailLabel.normalizedColor("  AMBER \n") == "amber")
    #expect(MailLabel.normalizedColor("unknown") == "indigo")
    #expect(MailLabel.normalizedColor("") == "indigo")
    #expect(MailLabel.presetColors == [
        "indigo", "blue", "teal", "green", "amber",
        "orange", "pink", "purple", "red", "slate",
    ])
}

@Test func mailLabelIsValidNameChecksBoundsAndControlChars() {
    #expect(MailLabel.isValidName("Work"))
    #expect(MailLabel.isValidName("  Q4 冲刺  "))
    #expect(MailLabel.isValidName(String(repeating: "a", count: MailLabel.maxNameLength)))

    #expect(!MailLabel.isValidName(""))
    #expect(!MailLabel.isValidName("   \t\n  "))
    #expect(!MailLabel.isValidName(String(repeating: "a", count: MailLabel.maxNameLength + 1)))
    #expect(!MailLabel.isValidName("Line1\nLine2"))
    #expect(!MailLabel.isValidName("Tab\tSeparated"))
    #expect(!MailLabel.isValidName("Null\u{0000}Byte"))
}

// MARK: - QuickReplyHelper Tests

@Test func quickReplyNormalizedReplySubject() {
    #expect(QuickReplyHelper.normalizedReplySubject("Weekly Update") == "Re: Weekly Update")
    #expect(QuickReplyHelper.normalizedReplySubject("Re: Weekly Update") == "Re: Weekly Update")
    #expect(QuickReplyHelper.normalizedReplySubject("Re: RE: 回复： Test") == "Re: Test")
    #expect(QuickReplyHelper.normalizedReplySubject("回复: Re: 进度确认") == "Re: 进度确认")
    #expect(QuickReplyHelper.normalizedReplySubject("") == "Re: ")
    #expect(QuickReplyHelper.normalizedReplySubject("   ") == "Re: ")
    #expect(QuickReplyHelper.normalizedReplySubject("Re: 回复：") == "Re: ")
}

@Test func quickReplyBuildRecipientsNormalReply() {
    let detail = makeTestMessageDetail(
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [
            EmailAddress(name: "Me", address: "me@example.com"),
            EmailAddress(name: "Bob", address: "bob@example.com"),
        ],
        cc: [EmailAddress(name: "Carol", address: "carol@example.com")]
    )

    let result = QuickReplyHelper.buildRecipients(
        detail: detail,
        selfEmail: "me@example.com",
        replyAll: false
    )
    #expect(result.to.map(\.address) == ["alice@example.com"])
    #expect(result.cc.isEmpty)
}

@Test func quickReplyBuildRecipientsReplyAllDedupAndSelfExclusion() {
    let detail = makeTestMessageDetail(
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [
            EmailAddress(name: "Me", address: "ME@EXAMPLE.COM"),
            EmailAddress(name: "Bob", address: "bob@example.com"),
            EmailAddress(name: "Alice Dup", address: "ALICE@example.com"),
        ],
        cc: [
            EmailAddress(name: "Carol", address: "carol@example.com"),
            EmailAddress(name: "Bob Dup", address: "BOB@EXAMPLE.COM"),
            EmailAddress(name: "Me Again", address: "me@example.com"),
        ]
    )

    let result = QuickReplyHelper.buildRecipients(
        detail: detail,
        selfEmail: "me@example.com",
        replyAll: true
    )
    #expect(result.to.map(\.address) == ["alice@example.com"])
    #expect(result.cc.map(\.address) == ["bob@example.com", "carol@example.com"])
}

@Test func quickReplyBuildRecipientsReplyingToOwnSentEmail() {
    let detail = makeTestMessageDetail(
        from: EmailAddress(name: "Me", address: "me@example.com"),
        to: [
            EmailAddress(name: "Alice", address: "alice@example.com"),
            EmailAddress(name: "Me", address: "ME@example.com"),
            EmailAddress(name: "Bob", address: "bob@example.com"),
        ],
        cc: [
            EmailAddress(name: "Carol", address: "carol@example.com"),
            EmailAddress(name: "Alice Dup", address: "ALICE@EXAMPLE.COM"),
        ]
    )

    let single = QuickReplyHelper.buildRecipients(
        detail: detail,
        selfEmail: "me@example.com",
        replyAll: false
    )
    #expect(single.to.map(\.address) == ["alice@example.com", "bob@example.com"])
    #expect(single.cc.isEmpty)

    let all = QuickReplyHelper.buildRecipients(
        detail: detail,
        selfEmail: "me@example.com",
        replyAll: true
    )
    #expect(all.to.map(\.address) == ["alice@example.com", "bob@example.com"])
    #expect(all.cc.map(\.address) == ["carol@example.com"])

    let selfOnlyDetail = makeTestMessageDetail(
        from: EmailAddress(name: "Me", address: "me@example.com"),
        to: [EmailAddress(name: "Me", address: "me@example.com")],
        cc: []
    )
    let selfOnly = QuickReplyHelper.buildRecipients(
        detail: selfOnlyDetail,
        selfEmail: "me@example.com",
        replyAll: false
    )
    #expect(selfOnly.to.map(\.address) == ["me@example.com"])
}

@Test func quickReplyBuildReferencesPreservesOrderAndDeduplicates() {
    let detail = makeTestMessageDetail(
        messageIdHeader: "  <msg-3@example.com>  ",
        references: ["<msg-1@example.com>", "<msg-2@example.com>", "<msg-1@example.com>", "   "]
    )
    let refs = QuickReplyHelper.buildReferences(detail: detail)
    #expect(refs.inReplyTo == "<msg-3@example.com>")
    #expect(refs.references == ["<msg-1@example.com>", "<msg-2@example.com>", "<msg-3@example.com>"])

    let alreadyPresent = makeTestMessageDetail(
        messageIdHeader: "<msg-2@example.com>",
        references: ["<msg-1@example.com>", "<msg-2@example.com>"]
    )
    let refsDedup = QuickReplyHelper.buildReferences(detail: alreadyPresent)
    #expect(refsDedup.inReplyTo == "<msg-2@example.com>")
    #expect(refsDedup.references == ["<msg-1@example.com>", "<msg-2@example.com>"])

    let noMsgId = makeTestMessageDetail(messageIdHeader: "   ", references: ["<msg-1@example.com>"])
    let refsEmpty = QuickReplyHelper.buildReferences(detail: noMsgId)
    #expect(refsEmpty.inReplyTo == nil)
    #expect(refsEmpty.references == ["<msg-1@example.com>"])
}

@Test func quickReplyBuildPlanAndCanSend() {
    let detail = makeTestMessageDetail(
        subject: "RE: 回复： Design Review",
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [
            EmailAddress(name: "Me", address: "me@example.com"),
            EmailAddress(name: "Bob", address: "bob@example.com"),
        ],
        cc: [EmailAddress(name: "Carol", address: "carol@example.com")],
        messageIdHeader: "<msg-9@example.com>",
        references: ["<msg-8@example.com>"]
    )

    let plan = QuickReplyHelper.buildPlan(
        detail: detail,
        selfEmail: "me@example.com",
        replyAll: true,
        body: "Looks good to me!"
    )
    #expect(plan.to.map(\.address) == ["alice@example.com"])
    #expect(plan.cc.map(\.address) == ["bob@example.com", "carol@example.com"])
    #expect(plan.subject == "Re: Design Review")
    #expect(plan.inReplyTo == "<msg-9@example.com>")
    #expect(plan.references == ["<msg-8@example.com>", "<msg-9@example.com>"])
    #expect(plan.body == "Looks good to me!")

    #expect(QuickReplyHelper.canSend(body: "Sounds good", to: plan.to))
    #expect(!QuickReplyHelper.canSend(body: "   \n  ", to: plan.to))
    #expect(!QuickReplyHelper.canSend(body: "Sounds good", to: []))
    #expect(!QuickReplyHelper.canSend(body: "Sounds good", to: [EmailAddress(address: "not-an-email")]))
    #expect(!QuickReplyHelper.canSend(body: "Sounds good", to: [EmailAddress(address: "   ")]))
}

@Test func quickReplyExpandSlashShortcut() {
    let templates = [
        ReplyTemplate(
            id: "tpl-1",
            title: "Acknowledge",
            shortcut: "ack",
            body: "Hi {{sender_name}}, received \"{{subject}}\" on {{date}}. Best, {{my_name}}"
        ),
        ReplyTemplate(
            id: "tpl-2",
            title: "Empty Shortcut",
            shortcut: "",
            body: "Should not match"
        ),
    ]

    var comps = DateComponents()
    comps.calendar = Calendar(identifier: .gregorian)
    comps.timeZone = TimeZone.current
    comps.year = 2026
    comps.month = 5
    comps.day = 12
    comps.hour = 12
    let fixedDate = comps.date!

    let wholeText = QuickReplyHelper.expandSlashShortcut(
        in: "/ack",
        templates: templates,
        senderName: "Alice",
        subject: "Re: Q4 Plan",
        myName: "Jiabin",
        date: fixedDate
    )
    #expect(wholeText == "Hi Alice, received \"Q4 Plan\" on 2026-05-12. Best, Jiabin")

    let trailingCaseInsensitive = QuickReplyHelper.expandSlashShortcut(
        in: "Thanks! /ACK",
        templates: templates,
        senderName: "Alice",
        subject: "Re: Q4 Plan",
        myName: "Jiabin",
        date: fixedDate
    )
    #expect(trailingCaseInsensitive == "Thanks! Hi Alice, received \"Q4 Plan\" on 2026-05-12. Best, Jiabin")

    let noMatch = QuickReplyHelper.expandSlashShortcut(
        in: "Hello /unknown",
        templates: templates,
        senderName: "Alice",
        subject: "Q4 Plan",
        myName: "Jiabin",
        date: fixedDate
    )
    #expect(noMatch == nil)

    let plainText = QuickReplyHelper.expandSlashShortcut(
        in: "Just a regular reply",
        templates: templates,
        senderName: "Alice",
        subject: "Q4 Plan",
        myName: "Jiabin",
        date: fixedDate
    )
    #expect(plainText == nil)
}

// MARK: - SearchQueryParser Label Operator Tests

@Test func searchQueryParserLabelOperatorRoundtripAndChips() {
    let raw = #"label:vip label:"Q4 Launch" is:unread roadmap"#
    let parsed = SearchQueryParser.parse(raw)
    #expect(parsed.labels == ["vip", "Q4 Launch"])
    #expect(parsed.isRead == false)
    #expect(parsed.textTerms == ["roadmap"])
    #expect(parsed.hasStructuredFilters)

    let serialized = parsed.toQueryString()
    #expect(serialized.contains("label:vip"))
    #expect(serialized.contains(#"label:"Q4 Launch""#))
    #expect(serialized.contains("is:unread"))
    #expect(SearchQueryParser.parse(serialized) == parsed)

    let chips = SearchQueryParser.extractChips(from: parsed)
    #expect(chips == [
        SearchFilterChip(kind: .readState, value: "unread"),
        SearchFilterChip(kind: .label, value: "vip", occurrenceIndex: 0),
        SearchFilterChip(kind: .label, value: "Q4 Launch", occurrenceIndex: 1),
    ])
}
