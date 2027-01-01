import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func emptyDraftReturnsEmptyGradeAndZeroSignals() {
    let report = ComposeDeliverabilityEngine.analyze(subject: "   \n ", body: "  \n\n ")
    #expect(report.grade == .empty)
    #expect(report.score == 100)
    #expect(report.signals.isEmpty)
    #expect(report.canFixSubject == false)
    #expect(report.normalizedSubjectSuggestion == nil)
    #expect(report.analyzedLinkCount == 0)
}

@Test func cleanBilingualBusinessDraftScoresAtLeastNinety() {
    let enReport = ComposeDeliverabilityEngine.analyze(
        subject: "Q4 API Migration & Release Sync",
        body: """
        Hi Alex,

        Feel free to review the updated migration notes before Friday's architecture call.
        We saw 100% test pass rate on the staging cluster and zero regressions.

        Best,
        Jiabin
        """
    )
    #expect(enReport.grade == .clean)
    #expect(enReport.score >= 90)
    #expect(enReport.signals.isEmpty)

    let zhReport = ComposeDeliverabilityEngine.analyze(
        subject: "下周产品发布评审议程确认",
        body: """
        Alex 你好，

        下周二上午十点的发布评审议程已经整理好，请在有空时查看在线文档：
        https://docs.example.com/q4-release-checklist

        祝好，
        嘉彬
        """
    )
    #expect(zhReport.grade == .clean)
    #expect(zhReport.score >= 90)
    #expect(zhReport.signals.isEmpty)
    #expect(zhReport.analyzedLinkCount == 1)
}

@Test func signatureAndQuotedLinesAreExcludedFromDeliverabilityScoring() {
    let signature = "Marketing Ops\nhttps://bit.ly/team-sig\nFREE WEEKLY DIGEST!!!"
    let body = """
    Hi Alex,

    Please review the Q4 engineering checklist before tomorrow's sync.

    > On Tue, Vendor wrote:
    > URGENT ACT NOW! http://192.0.2.10/promo 100% FREE 💰💰💰💰

    -- 
    \(signature)
    """

    let report = ComposeDeliverabilityEngine.analyze(
        subject: "Q4 Engineering Checklist",
        body: body,
        signature: signature
    )
    #expect(report.grade == .clean)
    #expect(report.score == 100)
    #expect(report.signals.isEmpty)
    #expect(report.analyzedLinkCount == 0)
}

@Test func subjectAllCapsSymbolsAndBilingualKeywordsAreDetected() {
    let report = ComposeDeliverabilityEngine.analyze(
        subject: "URGENT: ACT NOW FOR 100% FREE WIRE TRANSFER!!! $$$",
        body: "Please review the attached invoice details."
    )
    #expect(report.grade == .risky)
    #expect(report.score < 60)
    #expect(report.canFixSubject == true)
    #expect(report.signals.contains { $0.kind == .subjectAllCaps })
    #expect(report.signals.contains { $0.kind == .subjectExcessiveSymbols })

    let kwSignal = report.signals.first { $0.kind == .subjectSpamKeywords }
    #expect(kwSignal != nil)
    #expect(kwSignal?.evidence.contains("URGENT") == true)
    #expect(kwSignal?.evidence.contains("ACT NOW") == true)
    #expect(kwSignal?.evidence.contains("FREE") == true)
    #expect(kwSignal?.evidence.contains("WIRE TRANSFER") == true)

    let zhSubjectReport = ComposeDeliverabilityEngine.analyze(
        subject: "限时免费！立即领取中奖大礼包，稳赚点击领奖并汇款确认！！！",
        body: "请尽快核对相关信息。"
    )
    #expect(zhSubjectReport.grade == .risky)
    let zhKw = zhSubjectReport.signals.first { $0.kind == .subjectSpamKeywords }
    #expect(zhKw != nil)
    #expect((zhKw?.matchCount ?? 0) >= 4)
}

@Test func bodyKeywordsAreDeduplicatedAndEvidenceCappedAtSix() {
    let repeatedSingle = ComposeDeliverabilityEngine.analyze(
        subject: "Partner Update",
        body: "Urgent urgent urgent urgent urgent urgent review needed for the schedule."
    )
    let repeatedSignal = repeatedSingle.signals.first { $0.kind == .bodySpamKeywords }
    #expect(repeatedSignal != nil)
    #expect(repeatedSignal?.matchCount == 1)
    #expect(repeatedSingle.grade == .caution)
    #expect(repeatedSingle.score >= 80)

    let multiKeywords = ComposeDeliverabilityEngine.analyze(
        subject: "Special Notice",
        body: """
        Act now and click here for a 100% free guaranteed cash bonus!
        Limited time offer, risk free wire transfer, 限时免费立即领取中奖稳赚点击领奖。
        """
    )
    let multiSignal = multiKeywords.signals.first { $0.kind == .bodySpamKeywords }
    #expect(multiSignal != nil)
    #expect((multiSignal?.matchCount ?? 0) > 6)
    #expect(multiSignal?.evidence.count == 6)
}

@Test func linkSignalsDetectShortenersRawIpsDisguisedMarkdownRiskyTldsAndDensity() {
    let shortenerReport = ComposeDeliverabilityEngine.analyze(
        subject: "Partner Deck",
        body: "Hi Alex, here is the latest deck for tomorrow's meeting: https://bit.ly/q4-deck"
    )
    #expect(shortenerReport.grade == .caution)
    #expect(shortenerReport.signals.contains { $0.kind == .shortenerUrl && $0.evidence.contains("bit.ly") })

    let rawIpReport = ComposeDeliverabilityEngine.analyze(
        subject: "Staging Portal",
        body: "Please verify your account on http://192.0.2.1/admin before noon today."
    )
    #expect(rawIpReport.signals.contains { $0.kind == .rawIpUrl && $0.evidence.contains("192.0.2.1") })

    let disguisedReport = ComposeDeliverabilityEngine.analyze(
        subject: "Security Check",
        body: "Review [https://safe.example](https://other.example/login) and confirm your session."
    )
    #expect(disguisedReport.signals.contains {
        $0.kind == .disguisedMarkdownLink && $0.evidence.contains("safe.example → other.example")
    })

    let riskyTldReport = ComposeDeliverabilityEngine.analyze(
        subject: "Domain Link",
        body: "See the release preview hosted at https://preview-portal.xyz/build for details."
    )
    #expect(riskyTldReport.signals.contains { $0.kind == .riskyTldUrl && $0.evidence.contains("preview-portal.xyz") })

    let denseLinksBody = (1...7).map { "https://example.com/p\($0)" }.joined(separator: " ") + " Check"
    let denseLinksReport = ComposeDeliverabilityEngine.analyze(
        subject: "Links",
        body: denseLinksBody
    )
    #expect(denseLinksReport.analyzedLinkCount == 7)
    #expect(denseLinksReport.signals.contains { $0.kind == .excessiveLinks && $0.matchCount == 7 })
}

@Test func structuralHygieneDetectsLinkOnlyBodyAndSymbolClustersWithoutFalsePositives() {
    let linkOnly = ComposeDeliverabilityEngine.analyze(
        subject: "Check this",
        body: "https://example.com/docs"
    )
    #expect(linkOnly.signals.contains { $0.kind == .linkOnlyBody })

    let emojiBurst = ComposeDeliverabilityEngine.analyze(
        subject: "Release Day",
        body: "Our new version just shipped today 🔥🔥🔥🔥 Check out the changelog!"
    )
    #expect(emojiBurst.signals.contains { $0.kind == .excessiveSymbolCluster && $0.evidence.contains("🔥🔥🔥🔥") })

    let numbersAndMarkdown = ComposeDeliverabilityEngine.analyze(
        subject: "Build 2026",
        body: "Build 20260101 passed all 1234 checks.\n\n***\n\nThank you."
    )
    #expect(!numbersAndMarkdown.signals.contains { $0.kind == .excessiveSymbolCluster })
}

@Test func normalizeSubjectFixesAllCapsAndPunctuationWhilePreservingAcronyms() {
    #expect(
        ComposeDeliverabilityEngine.normalizeSubject("  URGENT: Q1 API LAUNCH CHECKLIST!!!  ")
            == "Urgent: Q1 API launch checklist!"
    )
    #expect(
        ComposeDeliverabilityEngine.normalizeSubject("NEED CEO SIGN-OFF ON PDF BY Q4???")
            == "Need CEO sign-off on PDF by Q4?"
    )
    #expect(
        ComposeDeliverabilityEngine.normalizeSubject("RE: PR REVIEW FOR SDK V2")
            == "Re: PR review for SDK v2"
    )
    #expect(
        ComposeDeliverabilityEngine.normalizeSubject("Q1 API PR")
            == "Q1 API PR"
    )
    #expect(
        ComposeDeliverabilityEngine.normalizeSubject("Regular Mixed Case Subject")
            == "Regular Mixed Case Subject"
    )
    #expect(
        ComposeDeliverabilityEngine.normalizeSubject("请确认 Q4 API 发布时间！！！")
            == "请确认 Q4 API 发布时间！"
    )
}

@Test func demoSampleTriggersActionableSignalsAndCleanlyNormalizesSubject() {
    for locale in ["en", "zh-Hans"] {
        let sample = ComposeDeliverabilityEngine.demoSample(localeCode: locale)
        let before = ComposeDeliverabilityEngine.analyze(subject: sample.subject, body: sample.body)
        #expect(before.grade == .risky)
        #expect(before.score < 60)
        #expect(before.canFixSubject == true)

        let fixedSubject = ComposeDeliverabilityEngine.normalizeSubject(sample.subject)
        #expect(fixedSubject != sample.subject)
        #expect(fixedSubject.contains("Q4"))
        #expect(fixedSubject.contains("API"))

        let after = ComposeDeliverabilityEngine.analyze(subject: fixedSubject, body: sample.body)
        #expect(after.score > before.score)
    }
}

@Test func composeDeliverabilityL10nHasCompleteEnAndZhParity() {
    let enKeys = Set(ComposeDeliverabilityL10n.enTable.keys)
    let zhKeys = Set(ComposeDeliverabilityL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ComposeDeliverabilityL10n.enTable[key]!
        let zhVal = ComposeDeliverabilityL10n.zhHansTable[key]!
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

    let clean = ComposeDeliverabilityEngine.analyze(subject: "Q4 Review", body: "Hi Alex, ready for tomorrow.")
    #expect(ComposeDeliverabilityL10n.pillLabel(for: clean, localeCode: "en").contains("Clean"))
    #expect(ComposeDeliverabilityL10n.pillLabel(for: clean, localeCode: "zh-Hans").contains("送达良好"))
}
