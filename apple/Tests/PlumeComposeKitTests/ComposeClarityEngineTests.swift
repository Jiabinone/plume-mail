import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func emptyDraftReturnsEmptyGradeAndZeroCounts() {
    let report = ComposeClarityEngine.analyze(subject: "   ", body: "  \n\n  ")
    #expect(report.grade == .empty)
    #expect(report.wordCount == 0)
    #expect(report.cjkCharCount == 0)
    #expect(report.paragraphCount == 0)
    #expect(report.estimatedReadSeconds == 0)
    #expect(report.subjectFit == .empty)
    #expect(report.mobileSubjectPreview == "")
    #expect(report.findings.isEmpty)
}

@Test func crispEnglishAndChineseDraftsComputeAccurateBilingualReadingTime() {
    let enBody = """
    Hi Alex,

    Thanks for sharing the release notes yesterday. Let's review the checklist tomorrow morning.

    Best,
    Jiabin
    """
    let enReport = ComposeClarityEngine.analyze(
        subject: "Q4 Launch Sync",
        body: enBody
    )
    #expect(enReport.grade == .crisp)
    #expect(enReport.paragraphCount == 3)
    #expect(enReport.wordCount == 17)
    #expect(enReport.cjkCharCount == 0)
    #expect(enReport.estimatedReadSeconds == 5)
    #expect(enReport.subjectFit == .concise)
    #expect(enReport.findings.isEmpty)

    let zhBody = """
    你好，

    下周二上午十点的发布评审议程已经整理完毕，请确认是否方便参会。

    祝好，
    嘉彬
    """
    let zhReport = ComposeClarityEngine.analyze(
        subject: "下周产品发布会议确认",
        body: zhBody
    )
    #expect(zhReport.grade == .crisp)
    #expect(zhReport.paragraphCount == 3)
    #expect(zhReport.cjkCharCount > 25)
    #expect(zhReport.estimatedReadSeconds > 0)
    #expect(zhReport.findings.isEmpty)

    // Mixed bilingual draft: 110 EN words (~30s) + 190 CJK chars (~30s) = ~60s
    let mixedEn = Array(repeating: "update", count: 110).joined(separator: " ")
    let mixedZh = String(repeating: "测", count: 190)
    let mixedBody = "\(mixedEn)\n\n\(mixedZh)"
    let mixedReport = ComposeClarityEngine.analyze(
        subject: "Mixed Sync",
        body: mixedBody
    )
    #expect(mixedReport.wordCount == 110)
    #expect(mixedReport.cjkCharCount == 190)
    #expect(mixedReport.estimatedReadSeconds == 60)
}

@Test func signatureAndQuotedReplyLinesAreExcludedFromAnalysis() {
    let signature = "Jiabin Feng\nSenior Engineer | TODO: ignore signature"
    let bodyWithSigAndQuotes = """
    Hi Alex,

    We are ready for tomorrow's launch.

    > On Mon, Alex wrote:
    > [TODO] Old quoted line with lots of words \(Array(repeating: "legacy", count: 100).joined(separator: " "))

    -- 
    \(signature)
    """
    let report = ComposeClarityEngine.analyze(
        subject: "Launch Ready",
        body: bodyWithSigAndQuotes,
        signature: signature
    )
    #expect(report.grade == .crisp)
    #expect(report.paragraphCount == 2)
    #expect(report.wordCount == 8)
    #expect(report.findings.isEmpty)
    #expect(report.unresolvedPlaceholders.isEmpty)
}

@Test func unresolvedPlaceholderDetectionTriggersBlockerGrade() {
    let body = """
    Hi {{client}},

    Please check [TODO] and update the pricing section (TBD / XXX).
    另外这里的上线时间待补充，最终版本待确认。
    TODO: attach PDF
    """
    let report = ComposeClarityEngine.analyze(subject: "Proposal", body: body)
    #expect(report.grade == .blocker)
    let finding = report.findings.first { $0.kind == .unresolvedPlaceholder }
    #expect(finding != nil)
    #expect(finding?.severity == .warning)
    #expect(report.unresolvedPlaceholders.contains("{{client}}"))
    #expect(report.unresolvedPlaceholders.contains("[TODO]"))
    #expect(report.unresolvedPlaceholders.contains("TBD"))
    #expect(report.unresolvedPlaceholders.contains("XXX"))
    #expect(report.unresolvedPlaceholders.contains("待补充"))
    #expect(report.unresolvedPlaceholders.contains("待确认"))
    #expect(report.unresolvedPlaceholders.contains("TODO:"))
}

@Test func subjectMobileFitTiersAndLongSubjectFinding() {
    let concise = ComposeClarityEngine.analyze(subject: String(repeating: "a", count: 45), body: "Hello.")
    #expect(concise.subjectLength == 45)
    #expect(concise.subjectFit == .concise)
    #expect(concise.mobileSubjectPreview.count == 45)
    #expect(!concise.findings.contains { $0.kind == .longSubject })

    let moderate = ComposeClarityEngine.analyze(subject: String(repeating: "b", count: 55), body: "Hello.")
    #expect(moderate.subjectLength == 55)
    #expect(moderate.subjectFit == .moderate)
    #expect(moderate.mobileSubjectPreview.count == 45)
    #expect(moderate.mobileSubjectPreview.hasSuffix("…"))
    #expect(!moderate.findings.contains { $0.kind == .longSubject })

    let tooLong = ComposeClarityEngine.analyze(subject: String(repeating: "c", count: 72), body: "Hello.")
    #expect(tooLong.subjectLength == 72)
    #expect(tooLong.subjectFit == .tooLong)
    #expect(tooLong.grade == .attention)
    #expect(tooLong.mobileSubjectPreview.count == 45)
    #expect(tooLong.mobileSubjectPreview.hasSuffix("…"))
    #expect(tooLong.findings.contains { $0.kind == .longSubject && $0.matchCount == 72 })
}

@Test func excessiveEmphasisFlagsMultipleExclamationsAndAllCapsRuns() {
    let bangs = ComposeClarityEngine.analyze(
        subject: "Update",
        body: "Please reply right away!!!"
    )
    #expect(bangs.grade == .attention)
    #expect(bangs.findings.contains { $0.kind == .excessiveEmphasis })

    let shouting = ComposeClarityEngine.analyze(
        subject: "Notice",
        body: "PLEASE REVIEW THIS CONTRACT TODAY before five."
    )
    #expect(shouting.grade == .attention)
    #expect(shouting.findings.contains { $0.kind == .excessiveEmphasis })

    let normalAcronym = ComposeClarityEngine.analyze(
        subject: "API Update",
        body: "The API works with JSON."
    )
    #expect(normalAcronym.grade == .crisp)
    #expect(!normalAcronym.findings.contains { $0.kind == .excessiveEmphasis })
}

@Test func denseParagraphDetectionAndSafeBreakPreservesSignatureCodeAndLists() {
    let denseEnSentences = [
        "We completed the full security audit across all regional mail relays and verified every TLS certificate renewal path.",
        "Our telemetry confirms that background sync latency dropped by nearly forty percent after enabling the new connection pool.",
        "Engineering also resolved the attachment streaming edge case that affected large PDF previews on macOS Sequoia.",
        "Next week we will roll out the updated onboarding flow to twenty percent of workspaces while monitoring error rates.",
        "Please let me know if your product marketing team needs any screenshots or customer quotes before Tuesday morning.",
        "Once we receive final sign-off from compliance, we can schedule the public announcement for Thursday afternoon.",
    ].joined(separator: " ")

    let signature = "Jiabin Feng\nPlume Mail"
    let body = """
    \(denseEnSentences)

    - Keep bullet item one intact
    - Keep bullet item two intact

    ```bash
    cargo test --workspace
    ```

    -- 
    \(signature)
    """

    let before = ComposeClarityEngine.analyze(subject: "Weekly Engineering Update", body: body, signature: signature)
    #expect(before.grade == .attention)
    #expect(before.hasDenseParagraph)
    #expect(before.denseParagraphCount == 1)

    let broken = ComposeClarityEngine.breakDenseParagraphs(in: body, signature: signature)
    #expect(broken != body)
    #expect(broken.contains("- Keep bullet item one intact\n- Keep bullet item two intact"))
    #expect(broken.contains("```bash\ncargo test --workspace\n```"))
    #expect(broken.hasSuffix("-- \n" + signature))

    let after = ComposeClarityEngine.analyze(subject: "Weekly Engineering Update", body: broken, signature: signature)
    #expect(!after.hasDenseParagraph)
    #expect(after.grade == .crisp)
    #expect(after.paragraphCount > before.paragraphCount)

    // Idempotent when called a second time
    #expect(ComposeClarityEngine.breakDenseParagraphs(in: broken, signature: signature) == broken)
}

@Test func denseChineseParagraphSplitsCleanlyAtChinesePunctuation() {
    let sentence = "我们已经完成了本季度的邮件客户端性能优化以及所有核心模块的回归测试验证工作。"
    let denseZh = Array(repeating: sentence, count: 6).joined()
    #expect(denseZh.count > 180)

    let before = ComposeClarityEngine.analyze(subject: "季度总结", body: denseZh)
    #expect(before.hasDenseParagraph)
    #expect(before.grade == .attention)

    let broken = ComposeClarityEngine.breakDenseParagraphs(in: denseZh)
    let after = ComposeClarityEngine.analyze(subject: "季度总结", body: broken)
    #expect(!after.hasDenseParagraph)
    #expect(after.grade == .crisp)
    #expect(after.paragraphCount >= 2)
}

@Test func composeClarityL10nHasCompleteEnAndZhParity() {
    let enKeys = Set(ComposeClarityL10n.enTable.keys)
    let zhKeys = Set(ComposeClarityL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ComposeClarityL10n.enTable[key]!
        let zhVal = ComposeClarityL10n.zhHansTable[key]!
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
        #expect(enMatches == zhMatches, "Format placeholder mismatch for key: \(key)")
    }

    let crispReport = ComposeClarityEngine.analyze(
        subject: "Quick Sync",
        body: "Hi Alex, let's meet tomorrow at 10 AM."
    )
    let enPill = ComposeClarityL10n.pillLabel(for: crispReport, localeCode: "en")
    let zhPill = ComposeClarityL10n.pillLabel(for: crispReport, localeCode: "zh-Hans")
    #expect(enPill.contains("Crisp"))
    #expect(zhPill.contains("清晰"))
    #expect(ComposeClarityL10n.formattedDuration(seconds: 75, localeCode: "en") == "1m 15s")
    #expect(ComposeClarityL10n.formattedDuration(seconds: 75, localeCode: "zh-Hans") == "1 分 15 秒")
}
