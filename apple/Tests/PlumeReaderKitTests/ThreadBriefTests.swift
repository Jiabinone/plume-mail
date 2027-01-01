import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Test func threadBriefL10nEnAndZhParityAndPlaceholdersMatch() {
    let enKeys = Set(ThreadBriefL10n.enTable.keys)
    let zhKeys = Set(ThreadBriefL10n.zhHansTable.keys)

    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(ThreadBriefL10n.allKeys == Array(enKeys).sorted())

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ThreadBriefL10n.enTable[key]!
        let zhVal = ThreadBriefL10n.zhHansTable[key]!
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

        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }

    #expect(ThreadBriefL10n.string("thread.brief.trigger.title", localeCode: "en") == "Brief")
    #expect(ThreadBriefL10n.string("thread.brief.trigger.title", localeCode: "zh-Hans") == "简报")
    #expect(ThreadBriefL10n.string("thread.brief.section.commitments", localeCode: "en") == "Commitments & Amounts")
    #expect(ThreadBriefL10n.string("thread.brief.section.commitments", localeCode: "zh-Hans") == "承诺与金额")
    #expect(ThreadBriefL10n.formatDuration(seconds: 900, localeCode: "en") == "15m")
    #expect(ThreadBriefL10n.formatDuration(seconds: 7200, localeCode: "zh-Hans") == "2 小时")
    #expect(ThreadBriefL10n.formatDuration(seconds: 172_800, localeCode: "en") == "2d")
}

private func makeBriefMessage(
    id: String,
    subject: String = "Enterprise Contract Alignment",
    fromName: String? = nil,
    fromAddr: String,
    dateTs: Int64,
    snippet: String,
    isVip: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-contract",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: [EmailAddress(name: "Team", address: "team@acme.io")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false,
        isVip: isVip
    )
}

@Test func stripQuotedRepliesAndSignaturePreventsDuplicateHistoryExtraction() {
    let englishBody = """
    We agreed to use the annual tier starting in Q3.
    > On Jan 1, 2027, Alice wrote:
    > Should we approve $99,000?

    On Mon, Jan 2, 2027 at 10:00 AM Bob <bob@acme.io> wrote:
    Earlier quoted decision that should be stripped.
    --
    Bob Chen
    VP Engineering
    """

    let cleanedEn = ThreadBriefEngine.stripQuotedRepliesAndSignature(englishBody)
    #expect(cleanedEn == "We agreed to use the annual tier starting in Q3.")

    let chineseBody = """
    法务已确认按标准模板执行。

    在 2027年1月2日 上午10:30，Alice <alice@acme.io> 写道：
    这里是不应重复提取的历史引用内容。
    -- 
    签名档
    """

    let cleanedZh = ThreadBriefEngine.stripQuotedRepliesAndSignature(chineseBody)
    #expect(cleanedZh == "法务已确认按标准模板执行。")

    let originalDivider = """
    Please submit the PO by Friday.
    -----Original Message-----
    From: old@acme.io
    Confirmed old amount $10,000.
    """
    let cleanedOrig = ThreadBriefEngine.stripQuotedRepliesAndSignature(originalDivider)
    #expect(cleanedOrig == "Please submit the PO by Friday.")
}

@Test func bilingualExtractionAndPolitenessFiltering() {
    let m1 = makeBriefMessage(
        id: "msg-1",
        fromName: "Alice Lin",
        fromAddr: "alice@acme.io",
        dateTs: 1_767_200_000,
        snippet: "Initial proposal"
    )
    let m2 = makeBriefMessage(
        id: "msg-2",
        fromName: "Bob Chen",
        fromAddr: "bob@partner.io",
        dateTs: 1_767_203_600,
        snippet: "Reply"
    )
    let m3 = makeBriefMessage(
        id: "msg-3",
        fromName: "Carol Wu",
        fromAddr: "carol@acme.io",
        dateTs: 1_767_207_200,
        snippet: "Final check"
    )

    let bodies: [String: String] = [
        "msg-1": """
        Thanks, confirmed receipt.
        We agreed to use the SAML SSO module for phase 1.
        Can we lock the primary region to Tokyo?
        Budget cap is $48,500 for year one.
        """,
        "msg-2": """
        法务已确认按标准 SLA 条款签署。
        请确认发票抬头是否保持为上海主体？
        请在周五前提交盖章版采购订单，首付金额为 120,000元。
        On Jan 1, Alice wrote:
        > We agreed to use the SAML SSO module for phase 1.
        """,
        "msg-3": """
        Security signed off on the rollout window.
        Could you share the staging certificate before May 12?
        Also note onboarding fee is ¥18,000.
        """,
    ]

    let brief = ThreadBriefEngine.build(
        messages: [m3, m1, m2],
        bodyTextById: bodies,
        vipAddresses: ["BOB@PARTNER.IO"],
        isDemo: false,
        localeCode: "en"
    )

    #expect(!brief.isDemoSample)
    #expect(brief.messageCount == 3)
    #expect(brief.participantCount == 3)
    #expect(brief.spanHours == 2)
    #expect(brief.lastSenderName == "Carol Wu")

    // Politeness phrase "Thanks, confirmed receipt." must NOT be treated as a decision.
    #expect(!brief.decisions.contains(where: { $0.text.lowercased().contains("receipt") }))
    #expect(brief.decisions.count == 3)
    #expect(brief.decisions.contains(where: { $0.text.contains("SAML SSO module") && $0.messageId == "msg-1" }))
    #expect(brief.decisions.contains(where: { $0.text.contains("标准 SLA 条款") && $0.messageId == "msg-2" }))
    #expect(brief.decisions.contains(where: { $0.text.contains("signed off") && $0.messageId == "msg-3" }))

    // Questions: m1 & m2 had subsequent different senders; m3 is final message -> .open
    #expect(brief.openQuestions.count == 3)
    let q1 = brief.openQuestions.first(where: { $0.messageId == "msg-1" })
    let q2 = brief.openQuestions.first(where: { $0.messageId == "msg-2" })
    let q3 = brief.openQuestions.first(where: { $0.messageId == "msg-3" })
    #expect(q1?.questionStatus == .likelyAnswered)
    #expect(q1?.answeredByName == "Bob Chen")
    #expect(q2?.questionStatus == .likelyAnswered)
    #expect(q2?.answeredByName == "Carol Wu")
    #expect(q3?.questionStatus == .open)
    #expect(q3?.answeredByName == nil)

    // Deadlines & Amounts
    #expect(brief.deadlines.count == 2)
    #expect(brief.deadlines.contains(where: { $0.text.contains("周五前") }))
    #expect(brief.deadlines.contains(where: { $0.text.contains("before May 12") }))

    #expect(brief.amounts.count == 3)
    #expect(brief.amounts.contains(where: { $0.text.contains("$48,500") }))
    #expect(brief.amounts.contains(where: { $0.text.contains("120,000元") }))
    #expect(brief.amounts.contains(where: { $0.text.contains("¥18,000") }))

    // Amounts must NOT falsely match plain URLs/versions/dates when no currency exists
    let versionMsg = makeBriefMessage(
        id: "msg-v",
        fromName: "Dan",
        fromAddr: "dan@acme.io",
        dateTs: 1000,
        snippet: "Released v2.4.1 on 2027-01-01 via https://acme.io/docs?tab=1."
    )
    let versionBrief = ThreadBriefEngine.build(messages: [versionMsg])
    #expect(versionBrief.amounts.isEmpty)
    #expect(versionBrief.openQuestions.isEmpty)
}

@Test func questionRemainsOpenWhenFollowedOnlyBySameSender() {
    let m1 = makeBriefMessage(
        id: "m1",
        fromName: "Alice",
        fromAddr: "alice@acme.io",
        dateTs: 1_000,
        snippet: "Can you confirm the deployment slot?"
    )
    let m2 = makeBriefMessage(
        id: "m2",
        fromName: "Alice",
        fromAddr: "ALICE@acme.io",
        dateTs: 2_000,
        snippet: "Following up on my earlier note."
    )

    let brief = ThreadBriefEngine.build(messages: [m1, m2])
    #expect(brief.openQuestions.count == 1)
    #expect(brief.openQuestions[0].questionStatus == .open)
    #expect(brief.openQuestions[0].answeredByName == nil)
}

@Test func participantPulseAndAverageReplyGapCalculation() {
    let m1 = makeBriefMessage(id: "m1", fromName: "Alice", fromAddr: "alice@acme.io", dateTs: 1_000, snippet: "Start")
    let m2 = makeBriefMessage(id: "m2", fromName: "Bob", fromAddr: "bob@partner.io", dateTs: 4_600, snippet: "First reply", isVip: true)
    let m3 = makeBriefMessage(id: "m3", fromName: "Alice", fromAddr: "alice@acme.io", dateTs: 8_200, snippet: "Counter")
    let m4 = makeBriefMessage(id: "m4", fromName: "Bob", fromAddr: "bob@partner.io", dateTs: 15_400, snippet: "Second reply")

    let brief = ThreadBriefEngine.build(messages: [m1, m2, m3, m4])
    #expect(brief.participants.count == 2)

    let bob = brief.participants.first(where: { $0.email == "bob@partner.io" })
    let alice = brief.participants.first(where: { $0.email == "alice@acme.io" })

    #expect(bob?.messageCount == 2)
    #expect(bob?.shareRatio == 0.5)
    #expect(bob?.isLastSender == true)
    #expect(bob?.isVip == true)
    // Bob replied at 4600 (gap 3600) and 15400 (gap 7200) -> avg 5400
    #expect(bob?.averageReplyGapSeconds == 5_400)

    #expect(alice?.messageCount == 2)
    #expect(alice?.shareRatio == 0.5)
    #expect(alice?.isLastSender == false)
    // Alice sent m1 (opening turn) and replied at m3 (gap 3600)
    #expect(alice?.averageReplyGapSeconds == 3_600)
}

@Test func markdownExportIncludesDeepLinksAndStatusCheckboxes() {
    let m1 = makeBriefMessage(
        id: "msg-alpha",
        subject: "Launch Readiness",
        fromName: "Alice",
        fromAddr: "alice@acme.io",
        dateTs: 1_767_200_000,
        snippet: "Confirmed: we will ship on Tuesday. Can legal review the addendum?"
    )
    let m2 = makeBriefMessage(
        id: "msg-beta",
        subject: "Re: Launch Readiness",
        fromName: "Bob",
        fromAddr: "bob@acme.io",
        dateTs: 1_767_203_600,
        snippet: "Please submit test report by Friday. Are staging keys rotated?"
    )

    let brief = ThreadBriefEngine.build(messages: [m1, m2], localeCode: "en")
    let mdEn = ThreadBriefEngine.exportMarkdown(brief, localeCode: "en")

    #expect(mdEn.contains("# Thread Executive Brief: Launch Readiness"))
    #expect(mdEn.contains("- [x] Confirmed: we will ship on Tuesday."))
    #expect(mdEn.contains("- [x] Can legal review the addendum?"))
    #expect(mdEn.contains("- [ ] Are staging keys rotated?"))
    #expect(mdEn.contains("plume://message/msg-alpha"))
    #expect(mdEn.contains("plume://message/msg-beta"))

    let mdZh = ThreadBriefEngine.exportMarkdown(brief, localeCode: "zh-Hans")
    #expect(mdZh.contains("# 会话决策与问题简报: Launch Readiness"))
    #expect(mdZh.contains("## 已敲定决策"))
    #expect(mdZh.contains("## 待定问题"))
}

@Test func demoShowcaseTriggersForMinimalDemoThread() {
    let singleMsg = makeBriefMessage(
        id: "demo-single-1",
        subject: "Vendor Renewal",
        fromName: "Demo User",
        fromAddr: "demo@acme.io",
        dateTs: 1_767_200_000,
        snippet: "Hello team, sharing notes."
    )

    let demoEn = ThreadBriefEngine.build(
        messages: [singleMsg],
        isDemo: true,
        localeCode: "en",
        nowTs: 1_767_210_000
    )
    #expect(demoEn.isDemoSample == true)
    #expect(demoEn.subject == "Vendor Renewal")
    #expect(demoEn.decisions.count == 3)
    #expect(demoEn.openQuestions.count == 3)
    #expect(demoEn.unresolvedQuestionCount == 2)
    #expect(demoEn.likelyAnsweredQuestionCount == 1)
    #expect(demoEn.deadlines.count == 2)
    #expect(demoEn.amounts.count == 2)
    #expect(demoEn.participants.count == 3)
    #expect(demoEn.decisions.first?.messageId == "demo-single-1")

    let demoZh = ThreadBriefEngine.demoShowcaseBrief(
        subject: "",
        localeCode: "zh-Hans",
        nowTs: 1_767_210_000
    )
    #expect(demoZh.isDemoSample == true)
    #expect(!demoZh.subject.isEmpty)
    #expect(demoZh.decisions.count == 3)
}
