import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Test func emailRevisionDiffL10nEnAndZhParityAndPlaceholdersMatch() {
    let enKeys = Set(EmailRevisionDiffL10n.enTable.keys)
    let zhKeys = Set(EmailRevisionDiffL10n.zhHansTable.keys)

    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(EmailRevisionDiffL10n.allKeys == Array(enKeys).sorted())

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s|%)")
    for key in enKeys {
        let enVal = EmailRevisionDiffL10n.enTable[key]!
        let zhVal = EmailRevisionDiffL10n.zhHansTable[key]!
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

    #expect(EmailRevisionDiffL10n.string("email_diff.mode.unified", localeCode: "en") == "Unified")
    #expect(EmailRevisionDiffL10n.string("email_diff.mode.unified", localeCode: "zh-Hans") == "合并视图")
    #expect(
        EmailRevisionDiffL10n.formatted("email_diff.stats.added", localeCode: "zh-Hans", Int64(4))
            == "+4 新增"
    )
}

private func makeDiffInput(id: String = "m1", text: String, html: String? = nil) -> EmailDiffInput {
    EmailDiffInput(
        id: id,
        subject: "Proposal Update",
        senderName: "Alice",
        senderAddress: "alice@example.com",
        date: Date(timeIntervalSince1970: 1_767_200_000),
        textBody: text,
        htmlBody: html
    )
}

private func makeSummary(
    id: String,
    subject: String = "Contract Revision",
    dateTs: Int64,
    threadId: String = "t1"
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        threadId: threadId,
        subject: subject,
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        dateTs: dateTs,
        snippet: "Snippet \(id)",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

@Test func identicalAndEmptyBodiesProduceZeroChangesAndFullSimilarity() {
    let emptyA = makeDiffInput(id: "e1", text: "")
    let emptyB = makeDiffInput(id: "e2", text: "   \r\n  ")
    let emptyResult = EmailRevisionDiffEngine.diffLines(base: emptyA, target: emptyB)
    #expect(emptyResult.lines.isEmpty)
    #expect(emptyResult.stats.totalChangedLines == 0)
    #expect(emptyResult.stats.similarityRatio == 1.0)
    #expect(EmailRevisionDiffEngine.displayRows(for: emptyResult, mode: .changesOnly).isEmpty)

    let sameA = makeDiffInput(id: "s1", text: "Line one\r\nLine two\r\n")
    let sameB = makeDiffInput(id: "s2", text: "Line one\nLine two")
    let sameResult = EmailRevisionDiffEngine.diffLines(base: sameA, target: sameB)
    #expect(sameResult.lines.count == 2)
    #expect(sameResult.stats.unchangedLines == 2)
    #expect(sameResult.stats.totalChangedLines == 0)
    #expect(sameResult.stats.similarityRatio == 1.0)
    #expect(sameResult.stats.hunkLineIds.isEmpty)
}

@Test func pureInsertionsAndDeletionsComputeExactCountsAndHunks() {
    let base = makeDiffInput(text: "Alpha\nBeta\nGamma")
    let inserted = makeDiffInput(text: "Alpha\nInserted One\nInserted Two\nBeta\nGamma\nDelta")
    let addRes = EmailRevisionDiffEngine.diffLines(base: base, target: inserted)

    #expect(addRes.stats.addedLines == 3)
    #expect(addRes.stats.removedLines == 0)
    #expect(addRes.stats.modifiedLines == 0)
    #expect(addRes.stats.unchangedLines == 3)
    #expect(addRes.stats.hunkLineIds.count == 2)

    let removed = makeDiffInput(text: "Alpha\nGamma")
    let delRes = EmailRevisionDiffEngine.diffLines(base: base, target: removed)
    #expect(delRes.stats.removedLines == 1)
    #expect(delRes.stats.addedLines == 0)
    #expect(delRes.stats.modifiedLines == 0)
    #expect(delRes.stats.hunkLineIds.count == 1)
}

@Test func mixedCjkAndLatinTokenizerRoundTripsAndHighlightsWordSpans() {
    let samples = [
        "年度总价：$12,800 USD（含税）",
        "Delivery by 2027-02-15 -> 220 seats!",
        "日本語テスト & 한국어 테스트 100%",
        "  leading   spaces\tand\tpunctuation...",
    ]
    for sample in samples {
        let tokens = EmailRevisionDiffEngine.tokenizeMixed(sample)
        #expect(tokens.joined() == sample)
    }

    let base = makeDiffInput(text: "年度总价：$12,800 USD（含基础支持）")
    let target = makeDiffInput(text: "年度总价：$14,500 USD（含 7x24 专属支持）")
    let result = EmailRevisionDiffEngine.diffLines(base: base, target: target)

    #expect(result.stats.modifiedLines == 1)
    let modLine = try! #require(result.lines.first)
    #expect(modLine.kind == .modified)

    let oldReconstructed = modLine.inlineSpans
        .filter { $0.kind != .added }
        .map(\.text)
        .joined()
    let newReconstructed = modLine.inlineSpans
        .filter { $0.kind != .removed }
        .map(\.text)
        .joined()
    #expect(oldReconstructed == base.textBody)
    #expect(newReconstructed == target.textBody)
    #expect(modLine.inlineSpans.contains { $0.kind == .removed && $0.text.contains("12") })
    #expect(modLine.inlineSpans.contains { $0.kind == .added && $0.text.contains("14") })
}

@Test func quoteAndSignatureStrippingHandlesEnAndZhWithoutTouchingTopContent() {
    let enText = """
    Updated scope approved.
    > inline quoted snippet
    Please proceed with rollout.

    -- 
    Alice Lin
    VP Engineering

    On Mon, Jan 1, 2027 at 9:00 AM Bob <bob@example.com> wrote:
    > Previous draft content
    > Should be stripped
    """

    let strippedEn = EmailRevisionDiffEngine.normalizeBody(
        text: enText,
        html: nil,
        stripQuotesAndSignatures: true
    )
    #expect(strippedEn == "Updated scope approved.\nPlease proceed with rollout.")

    let zhText = """
    已确认最终报价为 ¥98,000。
    在 2027-01-01 08:30，采购部 <p@example.com> 写道：
    > 旧版报价 ¥108,000
    > 请复核
    """
    let strippedZh = EmailRevisionDiffEngine.normalizeBody(
        text: zhText,
        html: nil,
        stripQuotesAndSignatures: true
    )
    #expect(strippedZh == "已确认最终报价为 ¥98,000。")

    let rawZh = EmailRevisionDiffEngine.normalizeBody(
        text: zhText,
        html: nil,
        stripQuotesAndSignatures: false
    )
    #expect(rawZh.contains("旧版报价"))
}

@Test func htmlFallbackStripsScriptsStylesTagsAndDecodesEntities() {
    let html = """
    <html><head><style>body { color: red; }</style></head>
    <body><p>Price: &lt;$12,800&gt; &amp; &quot;Net 30&quot;</p><div>Line&nbsp;Two</div>
    <script>alert('xss')</script></body></html>
    """
    let normalized = EmailRevisionDiffEngine.normalizeBody(
        text: "   ",
        html: html,
        stripQuotesAndSignatures: true
    )
    #expect(!normalized.contains("color: red"))
    #expect(!normalized.contains("alert"))
    #expect(normalized == "Price: <$12,800> & \"Net 30\"\nLine Two")
}

@Test func contextCollapsingAndLineCapSafetyWorkDeterministically() {
    var baseLines: [String] = []
    var targetLines: [String] = []
    for i in 1...15 {
        baseLines.append("Line \(i)")
        targetLines.append(i == 8 ? "Line 8 edited" : "Line \(i)")
    }
    let res = EmailRevisionDiffEngine.diffLines(
        base: makeDiffInput(text: baseLines.joined(separator: "\n")),
        target: makeDiffInput(text: targetLines.joined(separator: "\n")),
        contextLines: 2
    )
    let unifiedRows = EmailRevisionDiffEngine.displayRows(for: res, mode: .unified)
    #expect(unifiedRows.contains {
        if case .collapsed(_, let hidden) = $0 { return hidden == 5 }
        return false
    })
    let changesOnlyRows = EmailRevisionDiffEngine.displayRows(for: res, mode: .changesOnly)
    #expect(changesOnlyRows.filter {
        if case .line = $0 { return true }
        return false
    }.count == 1)

    let hugeBase = (1...700).map { "Row \($0)" }.joined(separator: "\n")
    let hugeTarget = (1...700).map { $0 == 10 ? "Row 10 changed" : "Row \($0)" }.joined(separator: "\n")
    let capped = EmailRevisionDiffEngine.diffLines(
        base: makeDiffInput(text: hugeBase),
        target: makeDiffInput(text: hugeTarget)
    )
    #expect(capped.stats.truncated == true)
    #expect(capped.lines.count == EmailRevisionDiffEngine.maxDiffLines)
}

@Test func suggestedPairSelectionAndMarkdownExportAndDemoPairWork() {
    let msgs = [
        makeSummary(id: "m3", dateTs: 300),
        makeSummary(id: "m1", dateTs: 100),
        makeSummary(id: "m2", dateTs: 200),
    ]
    let midPair = EmailRevisionDiffEngine.suggestedPair(currentId: "m2", threadMessages: msgs)
    #expect(midPair == EmailDiffPairSuggestion(baseId: "m1", targetId: "m2"))

    let firstPair = EmailRevisionDiffEngine.suggestedPair(currentId: "m1", threadMessages: msgs)
    #expect(firstPair == EmailDiffPairSuggestion(baseId: "m1", targetId: "m2"))

    let single = EmailRevisionDiffEngine.suggestedPair(currentId: "m1", threadMessages: [msgs[0]])
    #expect(single == nil)

    let demoZh = EmailRevisionDiffEngine.buildDemoPair(localeCode: "zh-Hans")
    let demoDiff = EmailRevisionDiffEngine.diffLines(base: demoZh.base, target: demoZh.target, stripQuotes: true)
    #expect(demoDiff.stats.totalChangedLines > 0)
    #expect(demoDiff.stats.modifiedLines >= 2)
    #expect(!demoDiff.normalizedBaseText.contains("旧版报价"))

    let mdEn = EmailRevisionDiffEngine.renderMarkdownReport(
        demoDiff,
        base: demoZh.base,
        target: demoZh.target,
        localeCode: "en"
    )
    #expect(mdEn.contains("# Email Revision Diff Report"))
    #expect(mdEn.contains("```diff"))

    let mdZh = EmailRevisionDiffEngine.renderMarkdownReport(
        demoDiff,
        base: demoZh.base,
        target: demoZh.target,
        localeCode: "zh-Hans"
    )
    #expect(mdZh.contains("# 邮件正文变更对比报告"))
    #expect(mdZh.contains("已过滤"))
}

@Test func subjectSimilarFallbackAndSnippetInputFallbackWork() {
    let m1 = makeSummary(id: "a1", subject: "Q2 Proposal", dateTs: 100, threadId: "t1")
    let m2 = makeSummary(id: "a2", subject: "Re: 回复：Q2 Proposal", dateTs: 200, threadId: "t2")
    let unrelated = makeSummary(id: "a3", subject: "Weekly Lunch", dateTs: 300, threadId: "t3")

    let candidates = EmailRevisionDiffEngine.candidateMessages(
        currentId: "a2",
        threadMessages: [m2],
        mailboxMessages: [m1, m2, unrelated]
    )
    #expect(candidates.map(\.id) == ["a1", "a2"])

    let snippetOnly = EmailDiffInput(summary: m1, detail: nil)
    #expect(snippetOnly.usedSnippetFallback == true)
    #expect(snippetOnly.textBody == m1.snippet)
}
