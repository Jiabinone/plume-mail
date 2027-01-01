import Foundation
import PlumeModels

/// Overall clarity grade for an in-progress email draft.
public enum ComposeClarityGrade: String, Equatable, Sendable {
    case empty
    case crisp
    case attention
    case blocker
}

/// Mobile notification / inbox list fit classification for an email subject.
public enum ComposeSubjectFit: String, Equatable, Sendable {
    case empty
    case concise
    case moderate
    case tooLong
}

/// Severity level for an individual clarity finding.
public enum ComposeClarityFindingSeverity: String, Equatable, Sendable {
    case info
    case warning
}

/// Category of real-time clarity finding detected in a draft.
public enum ComposeClarityFindingKind: String, Equatable, Sendable {
    case unresolvedPlaceholder
    case denseParagraph
    case longSubject
    case excessiveEmphasis
}

/// Actionable local clarity finding surfaced in the Compose Clarity & Reading Coach popover.
public struct ComposeClarityFinding: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: ComposeClarityFindingKind
    public let severity: ComposeClarityFindingSeverity
    public let matchCount: Int
    public let detailTokens: [String]

    public init(
        kind: ComposeClarityFindingKind,
        severity: ComposeClarityFindingSeverity,
        matchCount: Int,
        detailTokens: [String] = []
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.severity = severity
        self.matchCount = max(1, matchCount)
        self.detailTokens = detailTokens
    }
}

/// Deterministic local analysis report for the Compose Clarity & Reading Coach.
public struct ComposeClarityReport: Equatable, Sendable {
    public let grade: ComposeClarityGrade
    public let wordCount: Int
    public let cjkCharCount: Int
    public let paragraphCount: Int
    public let estimatedReadSeconds: Int
    public let subjectLength: Int
    public let subjectFit: ComposeSubjectFit
    public let mobileSubjectPreview: String
    public let findings: [ComposeClarityFinding]
    public let denseParagraphCount: Int
    public let unresolvedPlaceholders: [String]

    public var hasDenseParagraph: Bool {
        denseParagraphCount > 0
    }

    public init(
        grade: ComposeClarityGrade,
        wordCount: Int,
        cjkCharCount: Int,
        paragraphCount: Int,
        estimatedReadSeconds: Int,
        subjectLength: Int,
        subjectFit: ComposeSubjectFit,
        mobileSubjectPreview: String,
        findings: [ComposeClarityFinding],
        denseParagraphCount: Int,
        unresolvedPlaceholders: [String]
    ) {
        self.grade = grade
        self.wordCount = wordCount
        self.cjkCharCount = cjkCharCount
        self.paragraphCount = paragraphCount
        self.estimatedReadSeconds = estimatedReadSeconds
        self.subjectLength = subjectLength
        self.subjectFit = subjectFit
        self.mobileSubjectPreview = mobileSubjectPreview
        self.findings = findings
        self.denseParagraphCount = denseParagraphCount
        self.unresolvedPlaceholders = unresolvedPlaceholders
    }
}

/// Pure-Swift, zero-dependency, real-time writing coach for bilingual reading-time estimation,
/// mobile subject fit, clarity checks, and safe deterministic paragraph breaking.
public enum ComposeClarityEngine: Sendable {
    public static let latinWordsPerMinute: Double = 220.0
    public static let cjkCharsPerMinute: Double = 380.0

    public static let conciseSubjectLimit: Int = 45
    public static let moderateSubjectLimit: Int = 68

    public static let denseParagraphWordLimit: Int = 85
    public static let denseParagraphCjkLimit: Int = 180

    private static let targetChunkWordLimit: Int = 65
    private static let targetChunkCjkLimit: Int = 140
    private static let targetChunkMaxSentences: Int = 3

    private struct BodyBlock {
        let text: String
        let isProtected: Bool
    }

    // MARK: - Regexes

    private static let placeholderRegexes: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"\{\{\s*[^}\n]{1,60}?\s*\}\}"#, options: []),
        try! NSRegularExpression(pattern: #"\[TODO[^\]]*\]"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_])TODO:"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_])TBD(?![A-Za-z0-9_])"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_])XXX(?![A-Za-z0-9_])"#, options: []),
        try! NSRegularExpression(pattern: #"待补充"#, options: []),
        try! NSRegularExpression(pattern: #"待确认"#, options: []),
    ]

    private static let multiExclamationRegex = try! NSRegularExpression(
        pattern: #"[!！]{3,}"#,
        options: []
    )

    private static let numberedListPrefixRegex = try! NSRegularExpression(
        pattern: #"^\d+[.)]\s+"#,
        options: []
    )

    private static let commonAbbreviations: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "sr", "jr",
        "vs", "etc", "e.g", "i.e", "approx", "inc", "ltd", "co",
        "no", "fig", "vol", "st", "ave",
    ]

    // MARK: - Public API

    /// Analyzes `subject` and `body` deterministically, stripping any trailing RFC 3676 signature
    /// block and quoted reply lines (`> ...`) before scoring the user's new writing.
    public static func analyze(
        subject: String,
        body: String,
        signature: String? = nil
    ) -> ComposeClarityReport {
        let subjectMetrics = evaluateSubject(subject)

        let editableBody = ComposeSignatureHelper.splitBodyAndSignature(
            body,
            signature: signature
        ).editableBody
        let unquotedEditable = stripQuotedLines(from: normalizeLineEndings(editableBody))

        let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: unquotedEditable)
        let estimatedReadSeconds: Int
        if counts.wordCount == 0 && counts.cjkCharCount == 0 {
            estimatedReadSeconds = 0
        } else {
            let minutes = Double(counts.wordCount) / latinWordsPerMinute
                + Double(counts.cjkCharCount) / cjkCharsPerMinute
            estimatedReadSeconds = max(1, Int(ceil(minutes * 60.0)))
        }

        let blocks = parseBlocks(from: unquotedEditable)
        let paragraphCount = blocks.count

        let nonCodeProse = blocks
            .filter { !$0.isCodeFence }
            .map(\.text)
            .joined(separator: "\n\n")

        let combinedForChecks = [subjectMetrics.trimmed, nonCodeProse]
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")

        var findings: [ComposeClarityFinding] = []

        let placeholders = detectPlaceholders(in: combinedForChecks)
        if !placeholders.tokens.isEmpty {
            findings.append(
                ComposeClarityFinding(
                    kind: .unresolvedPlaceholder,
                    severity: .warning,
                    matchCount: placeholders.totalMatches,
                    detailTokens: Array(placeholders.tokens.prefix(4))
                )
            )
        }

        let denseCount = blocks.reduce(into: 0) { count, block in
            guard !block.isProtected else { return }
            if isDenseParagraph(block.text) {
                count += 1
            }
        }
        if denseCount > 0 {
            findings.append(
                ComposeClarityFinding(
                    kind: .denseParagraph,
                    severity: .warning,
                    matchCount: denseCount
                )
            )
        }

        if subjectMetrics.fit == .tooLong {
            findings.append(
                ComposeClarityFinding(
                    kind: .longSubject,
                    severity: .warning,
                    matchCount: subjectMetrics.length
                )
            )
        }

        let emphasisRuns = detectExcessiveEmphasisCount(in: combinedForChecks)
        if emphasisRuns > 0 {
            findings.append(
                ComposeClarityFinding(
                    kind: .excessiveEmphasis,
                    severity: .info,
                    matchCount: emphasisRuns
                )
            )
        }

        let grade: ComposeClarityGrade
        if !placeholders.tokens.isEmpty {
            grade = .blocker
        } else if !findings.isEmpty {
            grade = .attention
        } else if counts.wordCount == 0 && counts.cjkCharCount == 0 {
            grade = .empty
        } else {
            grade = .crisp
        }

        return ComposeClarityReport(
            grade: grade,
            wordCount: counts.wordCount,
            cjkCharCount: counts.cjkCharCount,
            paragraphCount: paragraphCount,
            estimatedReadSeconds: estimatedReadSeconds,
            subjectLength: subjectMetrics.length,
            subjectFit: subjectMetrics.fit,
            mobileSubjectPreview: subjectMetrics.mobilePreview,
            findings: findings,
            denseParagraphCount: denseCount,
            unresolvedPlaceholders: placeholders.tokens
        )
    }

    /// Deterministically splits overly dense prose paragraphs (>85 words or >180 CJK chars) at clean
    /// sentence boundaries into readable 2-3 sentence paragraphs while preserving trailing signatures,
    /// fenced code blocks, quoted reply lines, headings, and bullet/numbered lists untouched.
    public static func breakDenseParagraphs(
        in body: String,
        signature: String? = nil
    ) -> String {
        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: signature)
        let normalizedEditable = normalizeLineEndings(split.editableBody)
        let blocks = parseBlocks(from: normalizedEditable)
        guard !blocks.isEmpty else { return body }

        var changed = false
        var rebuiltBlocks: [String] = []
        rebuiltBlocks.reserveCapacity(blocks.count)

        for block in blocks {
            if block.isProtected || !isDenseParagraph(block.text) {
                rebuiltBlocks.append(block.text)
                continue
            }

            let splitChunks = splitParagraphAtSentenceBoundaries(block.text)
            if splitChunks.count > 1 {
                changed = true
                rebuiltBlocks.append(contentsOf: splitChunks)
            } else {
                rebuiltBlocks.append(block.text)
            }
        }

        guard changed else { return body }

        let updatedEditable = rebuiltBlocks.joined(separator: "\n\n")
        return ComposeSignatureHelper.rejoin(
            editableBody: updatedEditable,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
    }

    // MARK: - Subject Evaluation

    private static func evaluateSubject(_ subject: String) -> (
        trimmed: String,
        length: Int,
        fit: ComposeSubjectFit,
        mobilePreview: String
    ) {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let length = trimmed.count
        let fit: ComposeSubjectFit
        if length == 0 {
            fit = .empty
        } else if length <= conciseSubjectLimit {
            fit = .concise
        } else if length <= moderateSubjectLimit {
            fit = .moderate
        } else {
            fit = .tooLong
        }

        let mobilePreview: String
        if trimmed.isEmpty {
            mobilePreview = ""
        } else if length <= conciseSubjectLimit {
            mobilePreview = trimmed
        } else {
            mobilePreview = String(trimmed.prefix(conciseSubjectLimit - 1)) + "…"
        }

        return (trimmed, length, fit, mobilePreview)
    }

    // MARK: - Normalization & Block Parsing

    private static func normalizeLineEndings(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// Removes quoted reply lines (`> ...`) outside fenced code blocks.
    private static func stripQuotedLines(from normalizedBody: String) -> String {
        let lines = normalizedBody.split(separator: "\n", omittingEmptySubsequences: false)
        var kept: [Substring] = []
        kept.reserveCapacity(lines.count)
        var activeFence: String? = nil

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let fence = activeFence {
                kept.append(line)
                if trimmed.hasPrefix(fence) {
                    activeFence = nil
                }
                continue
            }
            if let openingFence = fencePrefix(trimmed) {
                activeFence = openingFence
                kept.append(line)
                continue
            }
            if trimmed.hasPrefix(">") {
                continue
            }
            kept.append(line)
        }
        return kept.map(String.init).joined(separator: "\n")
    }

    private struct ParsedBlock {
        let text: String
        let isCodeFence: Bool
        let isProtected: Bool
    }

    private static func parseBlocks(from normalizedText: String) -> [ParsedBlock] {
        let lines = normalizedText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var blocks: [ParsedBlock] = []
        var buffer: [String] = []
        var activeFence: String? = nil

        func flushBuffer(isCodeFence: Bool) {
            while let first = buffer.first, first.trimmingCharacters(in: .whitespaces).isEmpty {
                buffer.removeFirst()
            }
            while let last = buffer.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
                buffer.removeLast()
            }
            guard !buffer.isEmpty else { return }
            let joined = buffer.joined(separator: "\n")
            let protected = isCodeFence || isProtectedProseBlock(lines: buffer)
            blocks.append(ParsedBlock(text: joined, isCodeFence: isCodeFence, isProtected: protected))
            buffer.removeAll(keepingCapacity: true)
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let fence = activeFence {
                buffer.append(line)
                if trimmed.hasPrefix(fence) {
                    activeFence = nil
                    flushBuffer(isCodeFence: true)
                }
                continue
            }

            if let openingFence = fencePrefix(trimmed) {
                flushBuffer(isCodeFence: false)
                activeFence = openingFence
                buffer.append(line)
                continue
            }

            if trimmed.isEmpty {
                flushBuffer(isCodeFence: false)
            } else {
                buffer.append(line)
            }
        }

        if activeFence != nil {
            flushBuffer(isCodeFence: true)
        } else {
            flushBuffer(isCodeFence: false)
        }

        return blocks
    }

    private static func fencePrefix(_ trimmedLine: String) -> String? {
        if trimmedLine.hasPrefix("```") { return "```" }
        if trimmedLine.hasPrefix("~~~") { return "~~~" }
        return nil
    }

    private static func isProtectedProseBlock(lines: [String]) -> Bool {
        let nonEmpty = lines
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else { return true }

        // Quote blocks and markdown headings remain untouched.
        if nonEmpty.allSatisfy({ $0.hasPrefix(">") }) {
            return true
        }
        if nonEmpty.count == 1, let only = nonEmpty.first, isHeadingLine(only) {
            return true
        }

        // Bullet or numbered lists remain untouched.
        if nonEmpty.allSatisfy(isListLine) {
            return true
        }

        return false
    }

    private static func isHeadingLine(_ trimmed: String) -> Bool {
        guard trimmed.hasPrefix("#") else { return false }
        let afterHashes = trimmed.drop(while: { $0 == "#" })
        let hashCount = trimmed.count - afterHashes.count
        return (1...6).contains(hashCount) && afterHashes.first == " "
    }

    private static func isListLine(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
            return true
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        return numberedListPrefixRegex.firstMatch(in: trimmed, options: [], range: range) != nil
    }

    private static func isDenseParagraph(_ text: String) -> Bool {
        let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: text)
        if counts.wordCount > denseParagraphWordLimit || counts.cjkCharCount > denseParagraphCjkLimit {
            return true
        }
        if counts.wordCount > 0 && counts.cjkCharCount > 0 {
            let ratio = Double(counts.wordCount) / Double(denseParagraphWordLimit)
                + Double(counts.cjkCharCount) / Double(denseParagraphCjkLimit)
            return ratio > 1.0
        }
        return false
    }

    // MARK: - Clarity Findings

    private static func detectPlaceholders(in text: String) -> (tokens: [String], totalMatches: Int) {
        guard !text.isEmpty else { return ([], 0) }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)

        var matches: [(location: Int, token: String)] = []
        for regex in placeholderRegexes {
            for match in regex.matches(in: text, options: [], range: fullRange) {
                guard let swiftRange = Range(match.range, in: text) else { continue }
                let token = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !token.isEmpty {
                    matches.append((match.range.location, token))
                }
            }
        }

        matches.sort { $0.location < $1.location }

        var seenLowered: Set<String> = []
        var uniqueTokens: [String] = []
        for item in matches {
            let lowered = item.token.lowercased()
            if seenLowered.insert(lowered).inserted {
                uniqueTokens.append(item.token)
            }
        }
        return (uniqueTokens, matches.count)
    }

    private static func detectExcessiveEmphasisCount(in text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let exclamationHits = multiExclamationRegex.numberOfMatches(in: text, options: [], range: fullRange)
        let shoutingRuns = countAllCapsRuns(in: text)
        return exclamationHits + shoutingRuns
    }

    private static func countAllCapsRuns(in text: String) -> Int {
        let trimChars = CharacterSet.punctuationCharacters.union(.symbols)
        let rawTokens = text.split(whereSeparator: { $0.isWhitespace })

        var runTotal = 0
        var runMultiLetter = 0
        var runsDetected = 0

        func finishRun() {
            if runTotal >= 4 && runMultiLetter >= 3 {
                runsDetected += 1
            }
            runTotal = 0
            runMultiLetter = 0
        }

        for raw in rawTokens {
            let cleaned = String(raw).trimmingCharacters(in: trimChars)
            guard !cleaned.isEmpty else {
                finishRun()
                continue
            }

            let scalars = Array(cleaned.unicodeScalars)
            let allAsciiLetters = scalars.allSatisfy {
                ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122)
            }
            let hasLowercase = scalars.contains { $0.value >= 97 && $0.value <= 122 }

            if allAsciiLetters && !hasLowercase {
                runTotal += 1
                if scalars.count >= 2 {
                    runMultiLetter += 1
                }
            } else {
                finishRun()
            }
        }
        finishRun()
        return runsDetected
    }

    // MARK: - Safe Sentence Splitting

    private static func splitParagraphAtSentenceBoundaries(_ paragraph: String) -> [String] {
        // Collapse internal single line wraps inside a single dense paragraph so sentences flow cleanly.
        let collapsed = paragraph
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let sentences = extractSentences(from: collapsed)
        guard sentences.count > 1 else { return [paragraph] }

        var chunks: [[String]] = []
        var current: [String] = []
        var currentWords = 0
        var currentCjk = 0

        for (index, sentence) in sentences.enumerated() {
            let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: sentence)
            let wouldExceedWords = currentWords + counts.wordCount > targetChunkWordLimit
            let wouldExceedCjk = currentCjk + counts.cjkCharCount > targetChunkCjkLimit
            let wouldExceedSentences = current.count >= targetChunkMaxSentences

            let hasSubstantialCurrent = current.count >= 2
                || currentWords >= 45
                || currentCjk >= 95

            let remainingCount = sentences.count - index
            let avoidSingleTinyTrailing = remainingCount == 1 && current.count == 1 && !wouldExceedWords && !wouldExceedCjk

            if !current.isEmpty && hasSubstantialCurrent && !avoidSingleTinyTrailing
                && (wouldExceedWords || wouldExceedCjk || wouldExceedSentences) {
                chunks.append(current)
                current = [sentence]
                currentWords = counts.wordCount
                currentCjk = counts.cjkCharCount
            } else {
                current.append(sentence)
                currentWords += counts.wordCount
                currentCjk += counts.cjkCharCount
            }
        }

        if !current.isEmpty {
            chunks.append(current)
        }

        return chunks.map { $0.joined(separator: " ") }
    }

    private static func extractSentences(from text: String) -> [String] {
        let chars = Array(text)
        guard !chars.isEmpty else { return [] }

        var sentences: [String] = []
        var start = 0
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            let isCjkEnd = (ch == "。" || ch == "！" || ch == "？")
            let isLatinEnd = (ch == "." || ch == "!" || ch == "?")

            if isCjkEnd {
                var endIdx = i + 1
                while endIdx < chars.count && isClosingPunctuation(chars[endIdx]) {
                    endIdx += 1
                }
                let slice = String(chars[start..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !slice.isEmpty {
                    sentences.append(slice)
                }
                start = endIdx
                i = endIdx
                continue
            }

            if isLatinEnd {
                var endIdx = i + 1
                while endIdx < chars.count && isClosingPunctuation(chars[endIdx]) {
                    endIdx += 1
                }
                let nextIsBoundary = endIdx == chars.count || chars[endIdx].isWhitespace
                let isAbbrev = (ch == ".") && isPrecededByAbbreviationOrNumber(chars: chars, dotIndex: i)

                if nextIsBoundary && !isAbbrev {
                    let slice = String(chars[start..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !slice.isEmpty {
                        sentences.append(slice)
                    }
                    while endIdx < chars.count && chars[endIdx].isWhitespace {
                        endIdx += 1
                    }
                    start = endIdx
                    i = endIdx
                    continue
                }
            }

            i += 1
        }

        if start < chars.count {
            let tail = String(chars[start..<chars.count]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !tail.isEmpty {
                sentences.append(tail)
            }
        }

        return sentences
    }

    private static func isClosingPunctuation(_ ch: Character) -> Bool {
        switch ch {
        case "\"", "'", "”", "’", ")", "）", "」", "』", "】", "]":
            return true
        default:
            return false
        }
    }

    private static func isPrecededByAbbreviationOrNumber(chars: [Character], dotIndex: Int) -> Bool {
        guard dotIndex > 0 else { return true }
        var j = dotIndex - 1
        var tokenChars: [Character] = []
        while j >= 0 && !chars[j].isWhitespace {
            tokenChars.append(chars[j])
            j -= 1
        }
        let token = String(tokenChars.reversed()).lowercased()
        let cleaned = token.trimmingCharacters(in: CharacterSet(charactersIn: "\"'([{"))
        if commonAbbreviations.contains(cleaned) {
            return true
        }
        // Single-letter initials like "J." or numbered list prefix "1."
        if cleaned.count == 1 && (cleaned.first?.isLetter == true || cleaned.first?.isNumber == true) {
            return true
        }
        return false
    }
}
