import Foundation
import PlumeModels

/// Deterministic, boundary-safe engine that trims deep nested quotes and strips
/// confidentiality disclaimers, mobile footers, and excess blank lines from quoted tails.
public enum ComposeQuoteCleanerEngine: Sendable {
    private struct TailLine {
        let text: String
        let originalLineNumber: Int?
    }

    // MARK: - Public API

    /// Finds the 0-indexed line where the quoted reply history begins.
    /// Everything at indices `0..<boundary` is treated as the user's fresh reply and never modified.
    public static func findQuoteBoundaryIndex(in lines: [String]) -> Int? {
        for (index, rawLine) in lines.enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if trimmed.hasPrefix(">") {
                return index
            }
            if trimmed.count >= 10 && trimmed.allSatisfy({ $0 == "_" }) {
                return index
            }
            if isSeparatorBanner(trimmed) {
                return index
            }
            if isReplyAttributionLine(trimmed) {
                return index
            }
        }
        return nil
    }

    /// Counts leading `>` quote nesting tokens, ignoring whitespace between `>` characters.
    public static func quoteDepth(of line: String) -> Int {
        var depth = 0
        for scalar in line.unicodeScalars {
            if scalar == ">" {
                depth += 1
            } else if scalar == " " || scalar == "\t" || scalar == "\r" {
                continue
            } else {
                break
            }
        }
        return depth
    }

    /// Removes leading whitespace and `>` quote markers from a line.
    public static func strippingQuotePrefix(from line: String) -> String {
        var idx = line.startIndex
        while idx < line.endIndex {
            let ch = line[idx]
            if ch == ">" || ch == " " || ch == "\t" || ch == "\r" {
                idx = line.index(after: idx)
            } else {
                break
            }
        }
        return String(line[idx...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Analyzes `text` and computes a boundary-safe cleaned version along with removable findings.
    public static func analyze(
        text: String,
        options: QuoteCleanupOptions = QuoteCleanupOptions(),
        localeCode: String = "en"
    ) -> QuoteCleanupResult {
        let lines = text.components(separatedBy: "\n")
        guard let boundary = findQuoteBoundaryIndex(in: lines) else {
            return QuoteCleanupResult(
                originalText: text,
                cleanedText: text,
                hasQuoteBoundary: false,
                quoteBoundaryLineIndex: nil,
                removedLineCount: 0,
                removedCharCount: 0,
                findings: []
            )
        }

        let untouchedPrefix = Array(lines[0..<boundary])
        var tail = (boundary..<lines.count).map { index in
            TailLine(text: lines[index], originalLineNumber: index + 1)
        }
        var findings: [QuoteCleanupFinding] = []

        if options.trimDeepQuotes {
            tail = trimDeepQuotes(
                in: tail,
                maxDepth: QuoteCleanupOptions.clampDepth(options.maxQuoteDepth),
                insertOmissionMarker: options.insertOmissionMarker,
                localeCode: localeCode,
                findings: &findings
            )
        }

        if options.stripMobileFooters {
            tail = stripMobileFooters(in: tail, findings: &findings)
        }

        if options.stripLegalDisclaimers {
            tail = stripLegalDisclaimers(in: tail, findings: &findings)
        }

        if options.collapseExcessBlankLines {
            tail = collapseExcessBlankLines(in: tail, localeCode: localeCode, findings: &findings)
        }

        let cleanedLines = untouchedPrefix + tail.map(\.text)
        let cleanedText = cleanedLines.joined(separator: "\n")
        let sortedFindings = findings.sorted { lhs, rhs in
            if lhs.startLine != rhs.startLine {
                return lhs.startLine < rhs.startLine
            }
            return lhs.endLine < rhs.endLine
        }

        return QuoteCleanupResult(
            originalText: text,
            cleanedText: cleanedText,
            hasQuoteBoundary: true,
            quoteBoundaryLineIndex: boundary,
            removedLineCount: max(0, lines.count - cleanedLines.count),
            removedCharCount: max(0, text.count - cleanedText.count),
            findings: sortedFindings
        )
    }

    /// Provides a realistic noisy reply sample with deep quotes, disclaimer, mobile footer,
    /// and excess blank lines for `--demo` inspection.
    public static func demoSampleThreadReply(localeCode: String) -> String {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return [
                "你好，林总：",
                "",
                "Q1 发布方案与灰度时间窗我已确认，周四上午十点可以按计划推进。",
                "",
                "祝好，",
                "嘉彬",
                "",
                "在 2027年1月1日 08:42，林浩 <haolin@northstar.example> 写道：",
                "> 附件是更新后的上线检查清单，请确认周四灰度窗口。",
                "> > 在 2026年12月31日，法务部 写道：",
                "> > 请同步补充数据合规审批编号。",
                "> > > 在 2026年12月30日，安全团队 写道：",
                "> > > 已完成渗透测试归档，可进入终审。",
                ">",
                "",
                "",
                "",
                "> 保密声明：本邮件及附件含有机密信息，仅供指定收件人查阅，请勿转发或复制。如您误收本邮件，请立即通知发件人并删除。",
                "> --",
                "> 发自我的 iPhone",
            ].joined(separator: "\n")
        }

        return [
            "Hi Alex,",
            "",
            "Thanks for pulling the Q1 rollout checklist together. I'm aligned with Thursday's beta window.",
            "",
            "Best,",
            "Jiabin",
            "",
            "On Thu, Jan 1, 2027 at 8:42 AM Alex Rivera <alex@northstar.example> wrote:",
            "> Attached is the updated launch checklist—please confirm Thursday's beta window.",
            "> > On Wed, Dec 31, 2026 at 4:15 PM Maya Chen <maya@northstar.example> wrote:",
            "> > Added the compliance sign-off ID and customer comms timeline.",
            "> > > On Tue, Dec 30, 2026 at 11:00 AM Security Ops <sec@northstar.example> wrote:",
            "> > > Penetration test report archived; ready for final sign-off.",
            ">",
            "",
            "",
            "",
            "> CONFIDENTIALITY NOTICE: This email and any attachments are privileged and confidential and intended solely for the addressee. If you are not the intended recipient, unauthorized review, use, disclosure, or distribution is strictly prohibited. Please notify the sender immediately and delete this email.",
            "> --",
            "> Sent from my iPhone",
        ].joined(separator: "\n")
    }

    // MARK: - Boundary Helpers

    private static func isSeparatorBanner(_ trimmed: String) -> Bool {
        let lower = trimmed.lowercased()
        guard lower.hasPrefix("---") && lower.hasSuffix("---") else {
            return false
        }
        return lower.contains("original message") || trimmed.contains("原始邮件")
    }

    private static func isReplyAttributionLine(_ trimmed: String) -> Bool {
        let lower = trimmed.lowercased()
        if lower.hasPrefix("on ") && lower.hasSuffix("wrote:") && trimmed.count >= 10 {
            return true
        }
        if trimmed.hasPrefix("在") && (trimmed.hasSuffix("写道：") || trimmed.hasSuffix("写道:")) && trimmed.count >= 5 {
            return true
        }
        return false
    }

    // MARK: - Pass 1: Deep Quote Trimming

    private static func trimDeepQuotes(
        in lines: [TailLine],
        maxDepth: Int,
        insertOmissionMarker: Bool,
        localeCode: String,
        findings: inout [QuoteCleanupFinding]
    ) -> [TailLine] {
        var output: [TailLine] = []
        var idx = 0

        while idx < lines.count {
            if quoteDepth(of: lines[idx].text) > maxDepth {
                let start = idx
                var end = idx
                while end + 1 < lines.count && quoteDepth(of: lines[end + 1].text) > maxDepth {
                    end += 1
                }

                let run = Array(lines[start...end])
                let startLine = run.compactMap(\.originalLineNumber).first ?? 1
                let endLine = run.compactMap(\.originalLineNumber).last ?? startLine
                let firstContent = run
                    .map { strippingQuotePrefix(from: $0.text) }
                    .first { !$0.isEmpty } ?? ""

                findings.append(
                    QuoteCleanupFinding(
                        id: "deep-\(startLine)-\(endLine)",
                        kind: .deepQuote,
                        startLine: startLine,
                        endLine: endLine,
                        removedLineCount: run.count,
                        preview: truncatePreview(firstContent)
                    )
                )

                if insertOmissionMarker {
                    let prefix = String(repeating: "> ", count: maxDepth)
                    let note = ComposeQuoteCleanerL10n.omissionNote(
                        omittedLineCount: run.count,
                        localeCode: localeCode
                    )
                    output.append(TailLine(text: "\(prefix)\(note)", originalLineNumber: nil))
                }

                idx = end + 1
            } else {
                output.append(lines[idx])
                idx += 1
            }
        }

        return output
    }

    // MARK: - Pass 2: Mobile Footer Stripping

    private static let mobileFooterPrefixes: [String] = [
        "sent from my iphone",
        "sent from my ipad",
        "sent from my ipod",
        "sent from my android",
        "sent from my galaxy",
        "sent from my pixel",
        "sent from samsung",
        "sent from outlook for ios",
        "sent from outlook for android",
        "get outlook for ios",
        "get outlook for android",
        "sent from proton mail",
        "sent with proton mail",
        "sent from mail for windows",
        "sent via spark",
        "sent with spark",
        "sent from yahoo mail",
        "发自我的 iphone",
        "发自我的iphone",
        "发自我的 ipad",
        "发自我的ipad",
        "发自我的华为手机",
        "发自我的小米手机",
        "发自我的 android",
        "发自网易邮箱大师",
        "发自 qq 邮箱",
        "发自qq邮箱",
        "来自 qq 邮箱",
        "来自qq邮箱",
        "使用 outlook for ios 发送",
        "获取 outlook for ios",
    ]

    private static func isMobileFooterLine(_ line: TailLine) -> Bool {
        guard line.originalLineNumber != nil else { return false }
        let stripped = strippingQuotePrefix(from: line.text)
        guard !stripped.isEmpty, stripped.count <= 95 else { return false }
        let lower = stripped.lowercased()
        return mobileFooterPrefixes.contains { prefix in
            if lower == prefix {
                return true
            }
            guard lower.hasPrefix(prefix) else { return false }
            let suffix = lower.dropFirst(prefix.count)
            guard let nextChar = suffix.first else { return true }
            return nextChar == " " || nextChar == "." || nextChar == "(" || nextChar == "<" || nextChar == "（"
        }
    }

    private static func isSignatureDelimiterLine(_ line: TailLine) -> Bool {
        guard line.originalLineNumber != nil else { return false }
        let stripped = strippingQuotePrefix(from: line.text)
        return stripped == "--" || stripped == "——" || stripped == "---"
    }

    private static func stripMobileFooters(
        in lines: [TailLine],
        findings: inout [QuoteCleanupFinding]
    ) -> [TailLine] {
        var removeIndices = Set<Int>()
        for idx in lines.indices where isMobileFooterLine(lines[idx]) {
            removeIndices.insert(idx)
            if idx > 0 && isSignatureDelimiterLine(lines[idx - 1]) {
                removeIndices.insert(idx - 1)
            }
        }

        guard !removeIndices.isEmpty else { return lines }

        var output: [TailLine] = []
        var idx = 0
        while idx < lines.count {
            if removeIndices.contains(idx) {
                let start = idx
                var end = idx
                while end + 1 < lines.count && removeIndices.contains(end + 1) {
                    end += 1
                }
                let run = Array(lines[start...end])
                let startLine = run.compactMap(\.originalLineNumber).first ?? 1
                let endLine = run.compactMap(\.originalLineNumber).last ?? startLine
                let previewText = run
                    .filter { !isSignatureDelimiterLine($0) }
                    .map { strippingQuotePrefix(from: $0.text) }
                    .first { !$0.isEmpty } ?? strippingQuotePrefix(from: run[0].text)

                findings.append(
                    QuoteCleanupFinding(
                        id: "mobile-\(startLine)-\(endLine)",
                        kind: .mobileFooter,
                        startLine: startLine,
                        endLine: endLine,
                        removedLineCount: run.count,
                        preview: truncatePreview(previewText)
                    )
                )
                idx = end + 1
            } else {
                output.append(lines[idx])
                idx += 1
            }
        }
        return output
    }

    // MARK: - Pass 3: Legal Disclaimer Stripping

    private static let strongDisclaimerPhrases: [String] = [
        "confidentiality notice",
        "legal disclaimer",
        "privileged and confidential",
        "confidential and proprietary",
        "intended solely for the",
        "intended only for the",
        "solely for the use of the individual or entity",
        "if you are not the intended recipient",
        "unauthorized review, use, disclosure",
        "unauthorized use, disclosure, or distribution",
        "unauthorized review, use, copying",
        "no liability is accepted for any damage caused by any virus",
        "保密声明",
        "免责声明",
        "机密声明",
        "法律声明",
        "本邮件及附件含有机密信息",
        "本邮件及其附件可能包含机密",
        "本电子邮件及其附件包含保密信息",
        "仅供指定收件人",
        "仅供上述收件人",
        "仅限指定收件人",
        "如果您并非本邮件的指定收件人",
        "若您非本邮件的预定收件人",
        "如您误收本邮件",
        "请勿转发或复制",
        "严禁擅自传播、复制或披露",
        "禁止任何未经授权的阅读、复制",
        "请立即通知发件人并删除",
        "请立即回复通知发件人并彻底删除",
    ]

    private static let disclaimerHeaderPrefixes: [String] = [
        "confidentiality notice",
        "legal disclaimer",
        "disclaimer:",
        "important notice:",
        "保密声明",
        "免责声明",
        "机密声明",
        "法律声明",
    ]

    private static let multiSignalEnKeywords: [String] = [
        "confidential",
        "privileged",
        "intended recipient",
        "prohibited",
        "disclosure",
        "notify the sender",
        "delete this email",
        "destroy all copies",
        "dissemination",
    ]

    private static let multiSignalZhKeywords: [String] = [
        "保密",
        "机密",
        "收件人",
        "未经授权",
        "转发",
        "复制",
        "披露",
        "删除",
        "通知发件人",
    ]

    private static func startsWithDisclaimerHeader(_ stripped: String) -> Bool {
        let lower = stripped.lowercased()
        return disclaimerHeaderPrefixes.contains { lower.hasPrefix($0) }
    }

    private static func isLegalDisclaimerParagraph(_ run: [TailLine]) -> Bool {
        guard !run.isEmpty else { return false }
        if run.count == 1 {
            let trimmed = strippingQuotePrefix(from: run[0].text)
            if isSeparatorBanner(trimmed) || isReplyAttributionLine(trimmed) {
                return false
            }
        }

        let joined = run
            .map { strippingQuotePrefix(from: $0.text) }
            .joined(separator: " ")
        let lower = joined.lowercased()

        if lower.hasPrefix("disclaimer:") {
            return true
        }
        if strongDisclaimerPhrases.contains(where: { lower.contains($0) }) {
            return true
        }
        if lower.contains("please notify the sender immediately")
            && (lower.contains("delete") || lower.contains("destroy") || lower.contains("recipient"))
        {
            return true
        }

        let enHits = multiSignalEnKeywords.reduce(0) { $0 + (lower.contains($1) ? 1 : 0) }
        if enHits >= 3 {
            return true
        }
        let zhHits = multiSignalZhKeywords.reduce(0) { $0 + (joined.contains($1) ? 1 : 0) }
        return zhHits >= 3
    }

    private static func stripLegalDisclaimers(
        in lines: [TailLine],
        findings: inout [QuoteCleanupFinding]
    ) -> [TailLine] {
        var output: [TailLine] = []
        var idx = 0

        while idx < lines.count {
            let line = lines[idx]
            let stripped = strippingQuotePrefix(from: line.text)
            if line.originalLineNumber == nil || stripped.isEmpty {
                output.append(line)
                idx += 1
                continue
            }

            let baseDepth = quoteDepth(of: line.text)
            var end = idx
            while end + 1 < lines.count {
                let next = lines[end + 1]
                let nextStripped = strippingQuotePrefix(from: next.text)
                if next.originalLineNumber == nil || nextStripped.isEmpty {
                    break
                }
                if quoteDepth(of: next.text) != baseDepth {
                    break
                }
                if startsWithDisclaimerHeader(nextStripped) {
                    break
                }
                end += 1
            }

            let run = Array(lines[idx...end])
            if isLegalDisclaimerParagraph(run) {
                let startLine = run.compactMap(\.originalLineNumber).first ?? 1
                let endLine = run.compactMap(\.originalLineNumber).last ?? startLine
                let previewText = run
                    .map { strippingQuotePrefix(from: $0.text) }
                    .joined(separator: " ")

                findings.append(
                    QuoteCleanupFinding(
                        id: "disclaimer-\(startLine)-\(endLine)",
                        kind: .legalDisclaimer,
                        startLine: startLine,
                        endLine: endLine,
                        removedLineCount: run.count,
                        preview: truncatePreview(previewText)
                    )
                )
            } else {
                output.append(contentsOf: run)
            }

            idx = end + 1
        }

        return output
    }

    // MARK: - Pass 4: Excess Blank Line Collapsing

    private static func collapseExcessBlankLines(
        in lines: [TailLine],
        localeCode: String,
        findings: inout [QuoteCleanupFinding]
    ) -> [TailLine] {
        var output: [TailLine] = []
        var idx = 0

        while idx < lines.count {
            if lines[idx].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let start = idx
                var end = idx
                while end + 1 < lines.count
                    && lines[end + 1].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    end += 1
                }

                let runCount = end - start + 1
                output.append(lines[start])

                if runCount >= 3 {
                    let run = Array(lines[start...end])
                    let startLine = run.compactMap(\.originalLineNumber).first ?? 1
                    let endLine = run.compactMap(\.originalLineNumber).last ?? (startLine + runCount - 1)
                    findings.append(
                        QuoteCleanupFinding(
                            id: "blank-\(startLine)-\(endLine)",
                            kind: .excessBlankLines,
                            startLine: startLine,
                            endLine: endLine,
                            removedLineCount: runCount - 1,
                            preview: ComposeQuoteCleanerL10n.format(
                                "quote_cleaner.finding.blank_preview_fmt",
                                localeCode: localeCode,
                                Int64(runCount)
                            )
                        )
                    )
                } else if runCount == 2 {
                    output.append(lines[end])
                }

                idx = end + 1
            } else {
                output.append(lines[idx])
                idx += 1
            }
        }

        return output
    }

    // MARK: - Formatting

    private static func truncatePreview(_ raw: String, limit: Int = 88) -> String {
        let collapsed = raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(limit - 1)) + "…"
    }
}
