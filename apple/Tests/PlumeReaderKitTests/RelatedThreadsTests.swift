import Foundation
import PlumeModels
@testable import PlumeReaderKit
import Testing

// MARK: - Helpers

private func makeRelatedTestSummary(
    id: String,
    threadId: String,
    subject: String,
    snippet: String = "",
    fromName: String? = "Sender",
    fromAddress: String = "sender@acme.io",
    dateTs: Int64 = 1_767_168_000,
    isDraft: Bool = false
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: threadId,
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddress),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: dateTs,
        snippet: snippet,
        isRead: true,
        isStarred: false,
        isDraft: isDraft,
        hasAttachments: false,
        needsReply: false
    )
}

private func makeRelatedTestDetail(
    id: String = "work:INBOX:100",
    threadId: String = "thread-current",
    subject: String,
    textBody: String = "",
    snippet: String? = nil,
    fromName: String? = "Alice",
    fromAddress: String = "alice@partner.dev",
    dateTs: Int64 = 1_767_168_000
) -> MessageDetail {
    let summary = makeRelatedTestSummary(
        id: id,
        threadId: threadId,
        subject: subject,
        snippet: snippet ?? String(textBody.prefix(120)),
        fromName: fromName,
        fromAddress: fromAddress,
        dateTs: dateTs
    )
    return MessageDetail(summary: summary, cc: [], textBody: textBody)
}

// MARK: - Slice 1: Exclusion & Thread Deduplication

@Test("Excludes current message, same thread siblings, drafts, and keeps best representative per thread")
func excludesSelfAndSameThreadAndDeduplicatesByThread() {
    let detail = makeRelatedTestDetail(
        id: "work:INBOX:100",
        threadId: "thread-alpha",
        subject: "Invoice INV-2026-0412 review",
        textBody: "Please review INV-2026-0412 before Friday."
    )

    let candidates = [
        detail.summary,
        makeRelatedTestSummary(
            id: "work:INBOX:99",
            threadId: "thread-alpha",
            subject: "Re: Invoice INV-2026-0412 review",
            snippet: "Updated INV-2026-0412",
            dateTs: 1_767_167_000
        ),
        makeRelatedTestSummary(
            id: "work:Drafts:105",
            threadId: "thread-draft",
            subject: "INV-2026-0412 notes",
            isDraft: true
        ),
        makeRelatedTestSummary(
            id: "work:INBOX:101",
            threadId: "thread-beta",
            subject: "Follow up",
            snippet: "Touching base on INV-2026-0412",
            dateTs: 1_767_160_000
        ),
        makeRelatedTestSummary(
            id: "work:INBOX:102",
            threadId: "thread-beta",
            subject: "INV-2026-0412 payment confirmation",
            snippet: "Confirmed INV-2026-0412 invoice settlement",
            dateTs: 1_767_165_000
        ),
    ]

    let related = RelatedThreadsEngine.findRelated(to: detail, in: candidates)
    #expect(related.count == 1)
    #expect(related[0].message.id == "work:INBOX:102")
    #expect(related[0].message.threadId == "thread-beta")
}

// MARK: - Slice 2: Structured Reference Tokens

@Test("Prioritizes shared structured reference tokens such as PO, PR, #issue, Q2, and SOC2")
func matchesStructuredReferenceTokensWithHighestWeight() {
    let detail = makeRelatedTestDetail(
        subject: "Compliance audit & deployment",
        textBody: "Tracking PO-883, PR-123, ticket #482, and SOC2 Q2 readiness.",
        fromAddress: "ops@sender-a.com"
    )

    let poMatch = makeRelatedTestSummary(
        id: "work:INBOX:201",
        threadId: "t-po",
        subject: "Vendor approval for po-883",
        snippet: "Signed purchase order po-883 attached.",
        fromAddress: "finance@vendor-b.com",
        dateTs: 1_767_160_000
    )
    let issueMatch = makeRelatedTestSummary(
        id: "work:INBOX:202",
        threadId: "t-issue",
        subject: "Hotfix #482 & PR-123 merged",
        snippet: "Release notes updated for #482.",
        fromAddress: "ci@build-c.org",
        dateTs: 1_767_161_000
    )
    let soc2Match = makeRelatedTestSummary(
        id: "work:INBOX:203",
        threadId: "t-soc2",
        subject: "Q2 SOC2 evidence collection",
        snippet: "Please upload access logs for Q2.",
        fromAddress: "audit@sec-d.io",
        dateTs: 1_767_162_000
    )

    let related = RelatedThreadsEngine.findRelated(
        to: detail,
        in: [poMatch, issueMatch, soc2Match]
    )

    #expect(related.count == 3)
    #expect(related[0].message.id == "work:INBOX:202") // 2 specific IDs (#482 + PR-123)
    #expect(related.contains { $0.message.id == "work:INBOX:201" && $0.reasons.contains(.sharedReference("PO-883")) })
    #expect(related.contains { $0.message.id == "work:INBOX:202" && $0.reasons.contains(.sharedReference("#482")) })
    #expect(related.contains { $0.message.id == "work:INBOX:203" && $0.reasons.contains(.sharedReference("SOC2")) })
    #expect(related.allSatisfy { $0.strength > 0.0 && $0.strength <= 1.0 })
}

// MARK: - Slice 3: Bilingual Topic Similarity & Noise Filtering

@Test("Matches English stemmed topics and filters noise emails below threshold")
func matchesEnglishTopicStemsAndFiltersNoise() {
    let detail = makeRelatedTestDetail(
        subject: "Re: SQLite WAL Sharding & Contract Renewals",
        textBody: "Reviewing sqlite wal compaction benchmarks and annual vendor contracts.",
        fromAddress: "jiabin@gmail.com"
    )

    let topicMatch = makeRelatedTestSummary(
        id: "work:INBOX:301",
        threadId: "t-sqlite",
        subject: "Local-first SQLite WAL Benchmarks",
        snippet: "Updated sqlite wal compaction results and contract notes.",
        fromAddress: "bob@outlook.com"
    )
    let noise1 = makeRelatedTestSummary(
        id: "work:INBOX:302",
        threadId: "t-noise-1",
        subject: "Weekend coffee & hiking plan",
        snippet: "Let's meet Saturday morning at 9am for espresso.",
        fromAddress: "alex@gmail.com"
    )
    let noise2 = makeRelatedTestSummary(
        id: "work:INBOX:303",
        threadId: "t-noise-2",
        subject: "Re: Thanks for the update",
        snippet: "Please let me know if you need anything else today.",
        fromAddress: "carol@yahoo.com"
    )

    let related = RelatedThreadsEngine.findRelated(
        to: detail,
        in: [topicMatch, noise1, noise2]
    )

    #expect(related.count == 1)
    #expect(related[0].message.id == "work:INBOX:301")
    let hasTopic = related[0].reasons.contains {
        if case .sharedTopic(let terms) = $0 { return !terms.isEmpty }
        return false
    }
    #expect(hasTopic)
}

@Test("Matches Chinese character bigrams across differently phrased subjects")
func matchesChineseBigramsAndFiltersChineseStopwords() {
    let detail = makeRelatedTestDetail(
        subject: "回复：第一季度服务器采购合同与报价单评审",
        textBody: "请确认服务器采购合同中的交付周期与报价单明细。",
        fromAddress: "buyer@qq.com"
    )

    let chineseMatch = makeRelatedTestSummary(
        id: "work:INBOX:401",
        threadId: "t-cn-match",
        subject: "转发：服务器采购合同补充条款及最新报价单",
        snippet: "附上更新后的服务器采购合同与报价单，请查收。",
        fromAddress: "sales@163.com"
    )
    let chineseNoise = makeRelatedTestSummary(
        id: "work:INBOX:402",
        threadId: "t-cn-noise",
        subject: "回复：周末聚餐通知",
        snippet: "感谢您的确认，祝好，期待明天下午见面。",
        fromAddress: "friend@126.com"
    )

    let related = RelatedThreadsEngine.findRelated(
        to: detail,
        in: [chineseMatch, chineseNoise]
    )

    #expect(related.count == 1)
    #expect(related[0].message.id == "work:INBOX:401")
    let topicTerms: [String] = related[0].reasons.compactMap {
        if case .sharedTopic(let terms) = $0 { return terms }
        return nil
    }.flatMap { $0 }
    #expect(!topicTerms.isEmpty)
    #expect(!topicTerms.contains("回复"))
    #expect(!topicTerms.contains("转发"))
    #expect(topicTerms.contains("报价单"))
    #expect(!topicTerms.contains("价单"))
}

@Test("Merges overlapping Chinese bigrams into complete contiguous phrases like 验证码")
func mergesOverlappingChineseBigramsWithoutTruncatingWords() {
    let detail = makeRelatedTestDetail(
        subject: "三栏毛玻璃评审",
        textBody: "三栏毛玻璃和验证码胶囊的质感很克制，附件是更新后的图标规范。",
        fromAddress: "zhiyao@qq.com"
    )
    let otpCandidate = makeRelatedTestSummary(
        id: "work:INBOX:410",
        threadId: "t-otp",
        subject: "【阿里云】登录验证码通知",
        snippet: "您的登录验证码为：739204，5分钟内有效。",
        fromAddress: "noreply@aliyun-notice.cn"
    )

    let related = RelatedThreadsEngine.findRelated(
        to: detail,
        in: [otpCandidate],
        minScore: 0.5
    )
    #expect(related.count == 1)
    let topicTerms: [String] = related[0].reasons.compactMap {
        if case .sharedTopic(let terms) = $0 { return terms }
        return nil
    }.flatMap { $0 }
    #expect(topicTerms.contains("验证码"))
    #expect(!topicTerms.contains("证码"))
    #expect(!topicTerms.contains("验证"))
    #expect(RelatedThreadsEngine.buildSearchQuery(for: related, detail: detail) == "验证码")
}

@Test("Does not hallucinate merged CJK phrases when bigrams are separated in candidate")
func avoidsMergingDisjointChineseBigrams() {
    let detail = makeRelatedTestDetail(
        subject: "系统验证码升级方案",
        textBody: "请评审验证码相关流程。",
        fromAddress: "a@qq.com"
    )
    let disjointCandidate = makeRelatedTestSummary(
        id: "work:INBOX:411",
        threadId: "t-disjoint",
        subject: "身份验证与凭证码管理",
        snippet: "需要分别校验验证和证码规则。",
        fromAddress: "b@163.com"
    )

    let related = RelatedThreadsEngine.findRelated(
        to: detail,
        in: [disjointCandidate],
        minScore: 0.5
    )
    #expect(related.count == 1)
    let topicTerms: [String] = related[0].reasons.compactMap {
        if case .sharedTopic(let terms) = $0 { return terms }
        return nil
    }.flatMap { $0 }
    #expect(!topicTerms.contains("验证码"))
}

// MARK: - Slice 4: Corporate Domain, Freemail Exclusion, Same Sender, Limit & Tie-Break

@Test("Boosts corporate domain matches while never tagging freemail domains as sameDomain")
func respectsCorporateDomainsAndExcludesFreemailDomains() {
    let freemailDetail = makeRelatedTestDetail(
        subject: "Dinner plans",
        textBody: "Are we still on for sushi?",
        fromAddress: "alex@gmail.com"
    )
    let freemailCandidates = [
        makeRelatedTestSummary(
            id: "g:1",
            threadId: "t-g1",
            subject: "Flight receipt",
            snippet: "Your boarding pass",
            fromAddress: "bob@gmail.com"
        ),
        makeRelatedTestSummary(
            id: "g:2",
            threadId: "t-g2",
            subject: "Random newsletter",
            snippet: "Weekly digest",
            fromAddress: "alex@gmail.com"
        ),
        makeRelatedTestSummary(
            id: "g:3",
            threadId: "t-g3",
            subject: "Account alert",
            snippet: "Verify login",
            fromAddress: "user@qq.com"
        ),
    ]
    #expect(RelatedThreadsEngine.findRelated(to: freemailDetail, in: freemailCandidates).isEmpty)

    let corpDetail = makeRelatedTestDetail(
        subject: "Q3 Budget Kickoff",
        textBody: "Sharing preliminary headcount assumptions.",
        fromAddress: "alice@studio.example.com"
    )
    let corpColleague = makeRelatedTestSummary(
        id: "w:1",
        threadId: "t-w1",
        subject: "Design systems sync",
        snippet: "Notes from Monday sync",
        fromAddress: "zhiyao@studio.example.com",
        dateTs: 1_767_160_000
    )
    let sameSenderWithTopic = makeRelatedTestSummary(
        id: "w:2",
        threadId: "t-w2",
        subject: "Headcount & Budget Follow-up",
        snippet: "Updated budget spreadsheet attached",
        fromAddress: "alice@studio.example.com",
        dateTs: 1_767_161_000
    )

    let corpRelated = RelatedThreadsEngine.findRelated(
        to: corpDetail,
        in: [corpColleague, sameSenderWithTopic]
    )
    #expect(corpRelated.count == 2)
    #expect(corpRelated[0].message.id == "w:2")
    #expect(corpRelated[0].reasons.contains(.sameDomain("studio.example.com")))
    #expect(corpRelated[0].reasons.contains(.sameSender))
    #expect(corpRelated[1].reasons.contains(.sameDomain("studio.example.com")))
    #expect(!corpRelated[1].reasons.contains(.sameSender))
}

@Test("Limits results to top 4 and breaks score ties by newer timestamp")
func limitsToFourAndTieBreaksByNewestTimestamp() {
    let detail = makeRelatedTestDetail(
        subject: "Project Atlas Milestone INV-900",
        textBody: "Tracking INV-900 across teams."
    )

    let candidates = (1...6).map { idx in
        makeRelatedTestSummary(
            id: "w:\(idx)",
            threadId: "t-\(idx)",
            subject: "INV-900 update \(idx)",
            snippet: "Details for INV-900",
            fromAddress: "other\(idx)@external.org",
            dateTs: 1_767_100_000 + Int64(idx * 100)
        )
    }

    let related = RelatedThreadsEngine.findRelated(to: detail, in: candidates)
    #expect(related.count == 4)
    #expect(related.map(\.message.id) == ["w:6", "w:5", "w:4", "w:3"])
}

// MARK: - Slice 5: Search 2.0 Query Generation, Candidate Merge, & L10n Parity

@Test("Generates clean Search 2.0 queries prioritizing shared references, topics, or domain")
func buildsCleanSearchQueryForRelatedThreads() {
    let refDetail = makeRelatedTestDetail(
        subject: "Invoice INV-2026-0412",
        textBody: "Payment for INV-2026-0412",
        fromAddress: "billing@acme.io"
    )
    let refMatch = RelatedThreadCandidate(
        message: makeRelatedTestSummary(id: "m1", threadId: "t1", subject: "INV-2026-0412"),
        score: 5.0,
        strength: 0.85,
        reasons: [.sharedReference("INV-2026-0412"), .sameDomain("acme.io")]
    )
    #expect(RelatedThreadsEngine.buildSearchQuery(for: [refMatch], detail: refDetail) == "INV-2026-0412")

    let topicMatch = RelatedThreadCandidate(
        message: makeRelatedTestSummary(id: "m2", threadId: "t2", subject: "SQLite WAL"),
        score: 3.5,
        strength: 0.6,
        reasons: [.sharedTopic(["sqlite", "wal"])]
    )
    #expect(RelatedThreadsEngine.buildSearchQuery(for: [topicMatch], detail: refDetail) == "sqlite wal")

    let domainMatch = RelatedThreadCandidate(
        message: makeRelatedTestSummary(id: "m3", threadId: "t3", subject: "Sync"),
        score: 1.8,
        strength: 0.3,
        reasons: [.sameDomain("studio.example.com")]
    )
    #expect(RelatedThreadsEngine.buildSearchQuery(for: [domainMatch], detail: refDetail) == "from:studio.example.com")
}

@Test("Merges primary and secondary candidate lists without duplicates")
func mergesCandidatesWithoutDuplicates() {
    let a = makeRelatedTestSummary(id: "a", threadId: "ta", subject: "A")
    let b = makeRelatedTestSummary(id: "b", threadId: "tb", subject: "B")
    let bDup = makeRelatedTestSummary(id: "b", threadId: "tb", subject: "B updated")
    let c = makeRelatedTestSummary(id: "c", threadId: "tc", subject: "C")

    let merged = RelatedThreadsEngine.mergeCandidates(primary: [a, b], secondary: [bDup, c])
    #expect(merged.map(\.id) == ["a", "b", "c"])
    #expect(merged[1].subject == "B")
}

@Test("RelatedThreadsL10n maintains 100% EN / ZH-Hans key and placeholder parity")
func l10nKeysAndPlaceholdersAreAligned() {
    let enKeys = Set(RelatedThreadsL10n.enTable.keys)
    let zhKeys = Set(RelatedThreadsL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enValue = RelatedThreadsL10n.string(key, localeCode: "en")
        let zhValue = RelatedThreadsL10n.string(key, localeCode: "zh-Hans")
        #expect(!enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    #expect(RelatedThreadsL10n.format("related_threads.summary.count", localeCode: "en", Int64(3)) == "Related · 3")
    #expect(RelatedThreadsL10n.format("related_threads.summary.count", localeCode: "zh-Hans", Int64(3)) == "相关会话 · 3")
    #expect(RelatedThreadsL10n.reasonLabel(for: .sharedReference("#482"), localeCode: "en") == "#482")
    #expect(RelatedThreadsL10n.reasonLabel(for: .sharedReference("INV-2026"), localeCode: "en") == "#INV-2026")
    #expect(RelatedThreadsL10n.reasonLabel(for: .sameDomain("acme.io"), localeCode: "zh-Hans") == "同域")
}
