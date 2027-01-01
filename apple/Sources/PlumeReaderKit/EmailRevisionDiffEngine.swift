import Foundation
import PlumeModels

/// Pure-Swift email body normalization, mixed CJK/Latin LCS diff engine,
/// Markdown report exporter, and `--demo` revision pair builder.
public enum EmailRevisionDiffEngine: Sendable {
    public static let maxDiffLines = 600
    public static let maxTokenDiffTokens = 240

    // MARK: - Body Normalization & Quote Stripping

    public static func normalizeBody(text: String, html: String?, stripQuotesAndSignatures: Bool) -> String {
        let normalizeNewlines: (String) -> String = {
            $0.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        }
        let rawBody: String
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawBody = normalizeNewlines(text)
        } else if let html, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawBody = normalizeNewlines(stripHtmlToText(html))
        } else {
            return ""
        }

        let rawLines = rawBody.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var keptLines: [String] = []

        if stripQuotesAndSignatures {
            for (index, line) in rawLines.enumerated() {
                if isSignatureDelimiter(line) { break }
                let nextLine = index + 1 < rawLines.count ? rawLines[index + 1] : nil
                if isAttributionHeader(line, nextLine: nextLine) { break }
                if line.drop(while: { $0 == " " || $0 == "\t" }).hasPrefix(">") { continue }
                keptLines.append(trimTrailingWhitespace(line))
            }
        } else {
            keptLines = rawLines.map(trimTrailingWhitespace)
        }

        while let first = keptLines.first, first.isEmpty { keptLines.removeFirst() }
        while let last = keptLines.last, last.isEmpty { keptLines.removeLast() }

        var collapsed: [String] = []
        collapsed.reserveCapacity(keptLines.count)
        var prevBlank = false
        for line in keptLines {
            if line.isEmpty {
                if !prevBlank { collapsed.append("") }
                prevBlank = true
            } else {
                collapsed.append(line)
                prevBlank = false
            }
        }
        return collapsed.joined(separator: "\n")
    }

    public static func stripHtmlToText(_ html: String) -> String {
        var text = replacingRegex(
            pattern: "<(script|style)\\b[^>]*>[\\s\\S]*?</\\1>",
            in: html,
            with: "",
            options: [.caseInsensitive]
        )
        text = replacingRegex(pattern: "<br\\s*/?>", in: text, with: "\n", options: [.caseInsensitive])
        text = replacingRegex(
            pattern: "</(p|div|li|tr|h[1-6]|blockquote|section|article)>",
            in: text,
            with: "\n",
            options: [.caseInsensitive]
        )
        text = replacingRegex(pattern: "<(li)\\b[^>]*>", in: text, with: "• ", options: [.caseInsensitive])
        text = replacingRegex(pattern: "<[^>]+>", in: text, with: "", options: [])

        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
            ("&mdash;", "—"), ("&ndash;", "–"), ("&hellip;", "…"),
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        return decodeNumericEntities(in: text)
    }

    private static func isSignatureDelimiter(_ line: String) -> Bool {
        line == "-- " || line.trimmingCharacters(in: .whitespaces) == "--"
    }

    private static func isAttributionHeader(_ line: String, nextLine: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()

        let forwardMarkers = [
            "-----original message-----",
            "---------- forwarded message ---------",
            "--- 原始邮件 ---",
            "------------------ 原始邮件 ------------------",
        ]
        if forwardMarkers.contains(lower) { return true }

        if lower.hasPrefix("on ") && (lower.hasSuffix("wrote:") || lower.hasSuffix("wrote：")) && trimmed.count <= 240 {
            return true
        }
        if lower.hasPrefix("on "), let nextLine {
            let nextLower = nextLine.trimmingCharacters(in: .whitespaces).lowercased()
            if (nextLower.hasSuffix("wrote:") || nextLower.hasSuffix("wrote："))
                && nextLower.count <= 160 && trimmed.count <= 200
            {
                return true
            }
        }
        if (trimmed.hasPrefix("在 ") || trimmed.hasPrefix("在2") || trimmed.hasPrefix("於 "))
            && (trimmed.hasSuffix("写道：") || trimmed.hasSuffix("写道:")
                || trimmed.hasSuffix("寫道：") || trimmed.hasSuffix("寫道:"))
            && trimmed.count <= 240
        {
            return true
        }
        return false
    }

    private static func trimTrailingWhitespace(_ line: String) -> String {
        var result = line
        while let last = result.last, last == " " || last == "\t" { result.removeLast() }
        return result
    }

    // MARK: - Mixed CJK / Latin Tokenizer

    public static func tokenizeMixed(_ line: String) -> [String] {
        enum BufferMode { case none, word, whitespace }
        var tokens: [String] = []
        var buffer = ""
        var mode: BufferMode = .none

        func flush() {
            if !buffer.isEmpty { tokens.append(buffer); buffer = "" }
            mode = .none
        }

        for ch in line {
            if isCjkCharacter(ch) {
                flush()
                tokens.append(String(ch))
            } else if ch.isWhitespace {
                if mode == .whitespace { buffer.append(ch) } else { flush(); mode = .whitespace; buffer = String(ch) }
            } else if ch.isLetter || ch.isNumber || ch == "_" {
                if mode == .word { buffer.append(ch) } else { flush(); mode = .word; buffer = String(ch) }
            } else {
                flush()
                tokens.append(String(ch))
            }
        }
        flush()
        return tokens
    }

    private static func isCjkCharacter(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF,
                 0x3040...0x309F, 0x30A0...0x30FF, 0xAC00...0xD7AF, 0x20000...0x2CEAF:
                return true
            default:
                return false
            }
        }
    }

    // MARK: - Line + Inline Token LCS Diff

    public static func diffLines(
        base: EmailDiffInput,
        target: EmailDiffInput,
        stripQuotes: Bool = true,
        contextLines: Int = 2
    ) -> EmailDiffResult {
        let normalizedBase = normalizeBody(text: base.textBody, html: base.htmlBody, stripQuotesAndSignatures: stripQuotes)
        let normalizedTarget = normalizeBody(text: target.textBody, html: target.htmlBody, stripQuotesAndSignatures: stripQuotes)

        let rawBase = normalizedBase.isEmpty ? [] : normalizedBase.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let rawTarget = normalizedTarget.isEmpty ? [] : normalizedTarget.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        let truncated = rawBase.count > maxDiffLines || rawTarget.count > maxDiffLines
        let baseLines = Array(rawBase.prefix(maxDiffLines))
        let targetLines = Array(rawTarget.prefix(maxDiffLines))

        let aligned = pairModifiedLines(from: computeLcsOps(baseLines, targetLines), baseLines: baseLines, targetLines: targetLines)

        var added = 0, removed = 0, modified = 0, unchanged = 0
        var modifiedWeight = 0.0
        var hunkIds: [Int] = []
        var prevChanged = false

        for line in aligned {
            switch line.kind {
            case .unchanged: unchanged += 1
            case .added: added += 1
            case .removed: removed += 1
            case .modified:
                modified += 1
                modifiedWeight += inlineSimilarityWeight(line.inlineSpans)
            }
            if line.isChanged && !prevChanged { hunkIds.append(line.id) }
            prevChanged = line.isChanged
        }

        let totalLines = baseLines.count + targetLines.count
        let similarity = totalLines == 0 ? 1.0 : min(1.0, max(0.0, (2.0 * (Double(unchanged) + modifiedWeight)) / Double(totalLines)))
        let stats = EmailDiffStats(
            addedLines: added, removedLines: removed, modifiedLines: modified, unchangedLines: unchanged,
            similarityRatio: similarity, hunkLineIds: hunkIds, truncated: truncated
        )
        return EmailDiffResult(
            lines: aligned, stats: stats, contextLines: max(0, contextLines),
            stripQuotesAndSignatures: stripQuotes, normalizedBaseText: normalizedBase, normalizedTargetText: normalizedTarget
        )
    }

    public static func displayRows(for result: EmailDiffResult, mode: EmailDiffViewMode) -> [EmailDiffDisplayRow] {
        let lines = result.lines
        guard !lines.isEmpty else { return [] }
        if mode == .changesOnly {
            guard result.stats.totalChangedLines > 0 else { return [] }
            return buildCollapsedRows(from: lines, visibleMask: lines.map(\.isChanged))
        }
        guard result.stats.totalChangedLines > 0 else { return lines.map { .line($0) } }

        let radius = result.contextLines
        var visibleMask = [Bool](repeating: false, count: lines.count)
        for idx in lines.indices where lines[idx].isChanged {
            for j in max(0, idx - radius)...min(lines.count - 1, idx + radius) { visibleMask[j] = true }
        }
        return buildCollapsedRows(from: lines, visibleMask: visibleMask)
    }

    private static func buildCollapsedRows(from lines: [EmailDiffLine], visibleMask: [Bool]) -> [EmailDiffDisplayRow] {
        var rows: [EmailDiffDisplayRow] = []
        var idx = 0
        while idx < lines.count {
            if visibleMask[idx] {
                rows.append(.line(lines[idx]))
                idx += 1
            } else {
                let start = idx
                while idx < lines.count && !visibleMask[idx] { idx += 1 }
                let hidden = idx - start
                rows.append(hidden == 1 ? .line(lines[start]) : .collapsed(id: "collapsed-\(lines[start].id)", hiddenCount: hidden))
            }
        }
        return rows
    }

    // MARK: - Inline Token Diff

    public static func diffTokens(_ baseLine: String, _ targetLine: String) -> [EmailDiffTokenSpan] {
        let baseTokens = tokenizeMixed(baseLine)
        let targetTokens = tokenizeMixed(targetLine)
        if baseTokens.isEmpty && targetTokens.isEmpty { return [] }
        if baseTokens.isEmpty { return [EmailDiffTokenSpan(kind: .added, text: targetLine)] }
        if targetTokens.isEmpty { return [EmailDiffTokenSpan(kind: .removed, text: baseLine)] }
        if baseTokens.count > maxTokenDiffTokens || targetTokens.count > maxTokenDiffTokens {
            return [EmailDiffTokenSpan(kind: .removed, text: baseLine), EmailDiffTokenSpan(kind: .added, text: targetLine)]
        }

        let ops = computeLcsOps(baseTokens, targetTokens)
        var merged: [EmailDiffTokenSpan] = []
        for op in ops {
            let span: EmailDiffTokenSpan = switch op {
            case .unchanged(let bi, _): EmailDiffTokenSpan(kind: .unchanged, text: baseTokens[bi])
            case .removed(let bi): EmailDiffTokenSpan(kind: .removed, text: baseTokens[bi])
            case .added(let ti): EmailDiffTokenSpan(kind: .added, text: targetTokens[ti])
            }
            if let last = merged.last, last.kind == span.kind {
                merged[merged.count - 1] = EmailDiffTokenSpan(kind: span.kind, text: last.text + span.text)
            } else {
                merged.append(span)
            }
        }
        return merged
    }

    private static func inlineSimilarityWeight(_ spans: [EmailDiffTokenSpan]) -> Double {
        var unchanged = 0, baseChars = 0, targetChars = 0
        for span in spans {
            let count = span.text.count
            switch span.kind {
            case .unchanged: unchanged += count; baseChars += count; targetChars += count
            case .removed: baseChars += count
            case .added: targetChars += count
            }
        }
        let denom = baseChars + targetChars
        return denom > 0 ? (2.0 * Double(unchanged)) / Double(denom) : 0.0
    }

    // MARK: - LCS Core

    private enum LcsOp { case unchanged(Int, Int), removed(Int), added(Int) }

    private static func computeLcsOps<T: Equatable>(_ lhs: [T], _ rhs: [T]) -> [LcsOp] {
        let n = lhs.count, m = rhs.count
        if n == 0 { return (0..<m).map { .added($0) } }
        if m == 0 { return (0..<n).map { .removed($0) } }

        let rowStride = m + 1
        var dp = [Int](repeating: 0, count: (n + 1) * rowStride)
        for i in stride(from: n - 1, through: 0, by: -1) {
            let row = i * rowStride, next = (i + 1) * rowStride
            for j in stride(from: m - 1, through: 0, by: -1) {
                dp[row + j] = lhs[i] == rhs[j] ? dp[next + j + 1] + 1 : max(dp[next + j], dp[row + j + 1])
            }
        }

        var ops: [LcsOp] = []
        ops.reserveCapacity(n + m)
        var i = 0, j = 0
        while i < n && j < m {
            if lhs[i] == rhs[j] { ops.append(.unchanged(i, j)); i += 1; j += 1 }
            else if dp[(i + 1) * rowStride + j] >= dp[i * rowStride + j + 1] { ops.append(.removed(i)); i += 1 }
            else { ops.append(.added(j)); j += 1 }
        }
        while i < n { ops.append(.removed(i)); i += 1 }
        while j < m { ops.append(.added(j)); j += 1 }
        return ops
    }

    private static func pairModifiedLines(from ops: [LcsOp], baseLines: [String], targetLines: [String]) -> [EmailDiffLine] {
        var result: [EmailDiffLine] = []
        var nextId = 0
        var idx = 0

        while idx < ops.count {
            if case .unchanged(let bi, let ti) = ops[idx] {
                result.append(EmailDiffLine(
                    id: nextId, kind: .unchanged, baseLineNumber: bi + 1, targetLineNumber: ti + 1,
                    baseText: baseLines[bi], targetText: targetLines[ti]
                ))
                nextId += 1; idx += 1
                continue
            }
            var removedIdx: [Int] = [], addedIdx: [Int] = []
            while idx < ops.count {
                if case .removed(let bi) = ops[idx] { removedIdx.append(bi); idx += 1 }
                else if case .added(let ti) = ops[idx] { addedIdx.append(ti); idx += 1 }
                else { break }
            }
            let pairCount = min(removedIdx.count, addedIdx.count)
            for p in 0..<pairCount {
                let b = baseLines[removedIdx[p]], t = targetLines[addedIdx[p]]
                result.append(EmailDiffLine(
                    id: nextId, kind: .modified, baseLineNumber: removedIdx[p] + 1, targetLineNumber: addedIdx[p] + 1,
                    baseText: b, targetText: t, inlineSpans: diffTokens(b, t)
                ))
                nextId += 1
            }
            for bi in removedIdx.dropFirst(pairCount) {
                result.append(EmailDiffLine(id: nextId, kind: .removed, baseLineNumber: bi + 1, targetLineNumber: nil, baseText: baseLines[bi], targetText: ""))
                nextId += 1
            }
            for ti in addedIdx.dropFirst(pairCount) {
                result.append(EmailDiffLine(id: nextId, kind: .added, baseLineNumber: nil, targetLineNumber: ti + 1, baseText: "", targetText: targetLines[ti]))
                nextId += 1
            }
        }
        return result
    }

    // MARK: - Pair Selection, Subject Matching & Reporting

    public static func suggestedPair(currentId: String, threadMessages: [MessageSummary]) -> EmailDiffPairSuggestion? {
        let ordered = threadMessages.sorted { $0.dateTs != $1.dateTs ? $0.dateTs < $1.dateTs : $0.id < $1.id }
        guard ordered.count >= 2 else { return nil }
        if let idx = ordered.firstIndex(where: { $0.id == currentId }) {
            return idx > 0
                ? EmailDiffPairSuggestion(baseId: ordered[idx - 1].id, targetId: ordered[idx].id)
                : EmailDiffPairSuggestion(baseId: ordered[0].id, targetId: ordered[1].id)
        }
        return EmailDiffPairSuggestion(baseId: ordered[ordered.count - 2].id, targetId: ordered[ordered.count - 1].id)
    }

    public static func normalizeSubjectForComparison(_ subject: String) -> String {
        var current = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["re:", "fwd:", "fw:", "回复：", "回复:", "转发：", "转发:", "答复：", "答复:"]
        var stripped = true
        while stripped {
            stripped = false
            let lower = current.lowercased()
            for prefix in prefixes where lower.hasPrefix(prefix) {
                current = String(current.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                stripped = true
                break
            }
        }
        return current.lowercased()
    }

    public static func candidateMessages(
        currentId: String,
        threadMessages: [MessageSummary],
        mailboxMessages: [MessageSummary]
    ) -> [MessageSummary] {
        var byId = Dictionary(uniqueKeysWithValues: threadMessages.map { ($0.id, $0) })
        if byId.count < 2 {
            let anchor = (byId[currentId] ?? mailboxMessages.first(where: { $0.id == currentId }))?.subject
                ?? threadMessages.first?.subject ?? ""
            let norm = normalizeSubjectForComparison(anchor)
            if !norm.isEmpty {
                for msg in mailboxMessages where normalizeSubjectForComparison(msg.subject) == norm {
                    byId[msg.id] = byId[msg.id] ?? msg
                }
            }
        }
        return byId.values.sorted { $0.dateTs != $1.dateTs ? $0.dateTs < $1.dateTs : $0.id < $1.id }
    }

    public static func renderMarkdownReport(
        _ result: EmailDiffResult,
        base: EmailDiffInput,
        target: EmailDiffInput,
        localeCode: String
    ) -> String {
        let l = { (key: String) in EmailRevisionDiffL10n.string(key, localeCode: localeCode) }
        let untitled = l("email_diff.body.untitled")
        let baseSub = base.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? untitled : base.subject
        let targetSub = target.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? untitled : target.subject

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let pct = Int64((result.stats.similarityRatio * 100).rounded())
        let stripLabel = l(result.stripQuotesAndSignatures ? "email_diff.md.quotes_stripped_yes" : "email_diff.md.quotes_stripped_no")

        var lines: [String] = [
            l("email_diff.md.title"), "",
            "- **\(l("email_diff.md.base"))**: \(base.senderDisplay) — \(baseSub) (`\(iso.string(from: base.date))`)",
            "- **\(l("email_diff.md.compare"))**: \(target.senderDisplay) — \(targetSub) (`\(iso.string(from: target.date))`)",
            "- **\(l("email_diff.md.summary"))**: +\(result.stats.addedLines) / −\(result.stats.removedLines) / ~\(result.stats.modifiedLines) (\(l("email_diff.md.similarity")): \(pct)%, \(l("email_diff.md.quotes_stripped")): \(stripLabel))",
            "", "## \(l("email_diff.md.diff_section"))", "",
        ]
        if result.stats.totalChangedLines == 0 {
            lines.append(l("email_diff.md.no_changes"))
            return lines.joined(separator: "\n")
        }

        lines.append("```diff")
        for row in displayRows(for: result, mode: .unified) {
            switch row {
            case .collapsed(_, let hidden): lines.append("@@ ... \(hidden) unchanged lines ... @@")
            case .line(let d):
                switch d.kind {
                case .unchanged: lines.append("  \(d.baseText)")
                case .removed: lines.append("- \(d.baseText)")
                case .added: lines.append("+ \(d.targetText)")
                case .modified: lines.append("- \(d.baseText)"); lines.append("+ \(d.targetText)")
                }
            }
        }
        lines.append("```")
        return lines.joined(separator: "\n")
    }

    public static func buildDemoPair(localeCode: String) -> (base: EmailDiffInput, target: EmailDiffInput) {
        EmailDiffDemoData.samplePair(localeCode: localeCode)
    }

    private static func replacingRegex(
        pattern: String,
        in input: String,
        with replacement: String,
        options: NSRegularExpression.Options
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return input }
        return regex.stringByReplacingMatches(in: input, options: [], range: NSRange(input.startIndex..., in: input), withTemplate: replacement)
    }

    private static func decodeNumericEntities(in input: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|\\d+);", options: []) else { return input }
        let nsInput = input as NSString
        let matches = regex.matches(in: input, options: [], range: NSRange(location: 0, length: nsInput.length))
        guard !matches.isEmpty else { return input }
        let result = NSMutableString(string: input)
        for match in matches.reversed() {
            let codeStr = nsInput.substring(with: match.range(at: 1))
            let scalarValue = (codeStr.hasPrefix("x") || codeStr.hasPrefix("X"))
                ? UInt32(codeStr.dropFirst(), radix: 16)
                : UInt32(codeStr, radix: 10)
            if let value = scalarValue, let scalar = UnicodeScalar(value) {
                result.replaceCharacters(in: match.range, with: String(scalar))
            }
        }
        return result as String
    }
}
