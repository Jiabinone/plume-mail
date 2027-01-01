import Foundation
import PlumeModels

/// Playback speed presets for native macOS Read-Aloud synthesis.
public enum EmailReadAloudSpeed: Double, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case x0_85 = 0.85
    case x1_0 = 1.0
    case x1_25 = 1.25
    case x1_5 = 1.5
    case x2_0 = 2.0

    public static let userDefaultsKey = "plume.readAloud.speed"

    public var id: Double { rawValue }

    public var multiplier: Double { rawValue }

    public var displayLabel: String {
        switch self {
        case .x0_85: "0.85x"
        case .x1_0: "1.0x"
        case .x1_25: "1.25x"
        case .x1_5: "1.5x"
        case .x2_0: "2.0x"
        }
    }

    public var nextSpeed: EmailReadAloudSpeed {
        let cases = Self.allCases
        guard let idx = cases.firstIndex(of: self) else { return .x1_0 }
        return cases[(idx + 1) % cases.count]
    }

    /// Maps the semantic speed preset into `AVSpeechUtterance.rate` bounds while preserving
    /// `defaultRate` at `1.0x` and monotonic intelligibility up to `2.0x`.
    public func utteranceRate(defaultRate: Float, minRate: Float, maxRate: Float) -> Float {
        let raw: Float
        if multiplier <= 1.0 {
            raw = defaultRate * Float(multiplier)
        } else {
            // Scale above defaultRate gently so 2.0x stays brisk and intelligible on macOS voices.
            raw = defaultRate + (Float(multiplier) - 1.0) * (maxRate - defaultRate) * 0.55
        }
        return min(maxRate, max(minRate, raw))
    }

    public static func loadSaved(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> EmailReadAloudSpeed {
        guard !isDemoMode else { return .x1_0 }
        guard let stored = defaults.object(forKey: userDefaultsKey) as? Double else {
            return .x1_0
        }
        return Self.allCases.min(by: { abs($0.rawValue - stored) < abs($1.rawValue - stored) })
            .flatMap { abs($0.rawValue - stored) < 0.01 ? $0 : nil } ?? .x1_0
    }

    public func save(to defaults: UserDefaults = .standard, isDemoMode: Bool = false) {
        guard !isDemoMode else { return }
        defaults.set(rawValue, forKey: Self.userDefaultsKey)
    }
}

/// Detected dominant language of the email body for choosing the appropriate native speech voice.
public enum EmailReadAloudLanguage: String, Codable, Sendable, Equatable {
    case enUS = "en-US"
    case zhHans = "zh-CN"

    public var voiceLanguageCode: String { rawValue }

    /// Auto-detects `.zhHans` when at least 15% of non-whitespace Unicode scalars are CJK Unified Ideographs.
    public static func detect(in text: String) -> EmailReadAloudLanguage {
        var totalCount = 0
        var cjkCount = 0

        for scalar in text.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                continue
            }
            totalCount += 1
            if isCjkUnifiedIdeograph(scalar.value) {
                cjkCount += 1
            }
        }

        guard totalCount > 0 else { return .enUS }
        let ratio = Double(cjkCount) / Double(totalCount)
        return ratio >= 0.15 ? .zhHans : .enUS
    }

    static func isCjkUnifiedIdeograph(_ value: UInt32) -> Bool {
        (0x4E00...0x9FFF).contains(value)
            || (0x3400...0x4DBF).contains(value)
            || (0x20000...0x2A6DF).contains(value)
            || (0xF900...0xFAFF).contains(value)
    }
}

/// A single navigable spoken paragraph or sentence chunk.
public struct EmailReadAloudChunk: Codable, Sendable, Identifiable, Equatable {
    public let id: Int
    public let text: String

    public init(id: Int, text: String) {
        self.id = id
        self.text = text
    }
}

/// Extracted, sanitized speech document for a message.
public struct EmailReadAloudDocument: Codable, Sendable, Equatable {
    public let chunks: [EmailReadAloudChunk]
    public let language: EmailReadAloudLanguage

    public var isEmpty: Bool { chunks.isEmpty }

    public init(chunks: [EmailReadAloudChunk], language: EmailReadAloudLanguage) {
        self.chunks = chunks
        self.language = language
    }

    /// Estimates remaining listening time in seconds from `fromChunkIndex` onward.
    public func estimatedSeconds(fromChunkIndex: Int, speed: EmailReadAloudSpeed) -> Int {
        guard !chunks.isEmpty, fromChunkIndex < chunks.count else { return 0 }
        let start = max(0, fromChunkIndex)
        let remainingText = chunks[start...].map(\.text).joined(separator: " ")

        let baseSeconds: Double
        switch language {
        case .enUS:
            let words = remainingText.split(whereSeparator: \.isWhitespace).count
            baseSeconds = Double(words) * 60.0 / 155.0
        case .zhHans:
            let chars = remainingText.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count
            baseSeconds = Double(chars) * 60.0 / 240.0
        }

        let scaled = baseSeconds / speed.multiplier
        return max(1, Int(scaled.rounded()))
    }
}

/// Deterministic extractor converting plain-text or HTML email bodies into clean spoken chunks.
public enum EmailReadAloudExtractor: Sendable {
    private static let maxChunkLength = 320

    private static let scriptStyleHeadCommentRegex = try! NSRegularExpression(
        pattern: #"(?is)<!--[\s\S]*?-->|<(script|style|head)\b[^>]*>[\s\S]*?</\1>"#
    )
    private static let blockquoteRegex = try! NSRegularExpression(
        pattern: #"(?is)<blockquote\b[^>]*>[\s\S]*?</blockquote>"#
    )
    private static let quoteClassOrIdRegex = try! NSRegularExpression(
        pattern: #"(?is)(?:^|\s)(?:class|id)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#
    )
    private static let quotedContainerTagNames: Set<String> = [
        "div", "section", "span", "p",
    ]
    private static let quotedContainerKeywords: [String] = [
        "gmail_quote",
        "gmail_attr",
        "yahoo_quoted",
        "outlookmessageheader",
        "divrplyfwdmsg",
        "applemailquote",
        "moz-cite-prefix",
        "protonmail_quote",
    ]
    private static let blockBreakRegex = try! NSRegularExpression(
        pattern: #"(?is)<\s*(?:br\s*/?|/?(?:p|div|li|tr|h[1-6]|section|article|header|footer|blockquote))\b[^>]*>"#
    )
    private static let htmlTagRegex = try! NSRegularExpression(
        pattern: #"(?s)<[^>]+>"#
    )
    private static let urlRegex = try! NSRegularExpression(
        pattern: #"https?://[^\s<>"'\)\]]+"#,
        options: [.caseInsensitive]
    )
    private static let onWroteRegex = try! NSRegularExpression(
        pattern: #"^On\s+.+\s+wrote:\s*$"#,
        options: [.caseInsensitive]
    )
    private static let zhWroteRegex = try! NSRegularExpression(
        pattern: #"^在\s*.+\s*写道[：:]\s*$"#
    )
    private static let originalMessageRegex = try! NSRegularExpression(
        pattern: #"^-{2,}\s*(?:Original Message|原始邮件|Forwarded message)\s*-{2,}\s*$"#,
        options: [.caseInsensitive]
    )
    private static let zhSenderHeaderRegex = try! NSRegularExpression(
        pattern: #"^发件人[:：]\s*.+$"#
    )
    private static let enFromHeaderRegex = try! NSRegularExpression(
        pattern: #"^From:\s*.+$"#,
        options: [.caseInsensitive]
    )
    private static let enReplyFollowupHeaderRegex = try! NSRegularExpression(
        pattern: #"^(?:Sent|Date|To|Subject):\s*.+$"#,
        options: [.caseInsensitive]
    )

    public static func extract(
        subject: String?,
        textBody: String?,
        htmlBody: String?,
        includeQuotes: Bool
    ) -> EmailReadAloudDocument {
        let rawBody: String
        if let textBody, !textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawBody = textBody
        } else if let htmlBody, !htmlBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawBody = stripHtml(htmlBody, includeQuotes: includeQuotes)
        } else {
            return EmailReadAloudDocument(chunks: [], language: .enUS)
        }

        let normalized = rawBody
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let quoteProcessed = includeQuotes ? normalized : stripQuotesAndSignatures(normalized)
        let urlSanitized = sanitizeLongUrls(in: quoteProcessed)
        var rawChunks = chunkParagraphs(urlSanitized)

        guard !rawChunks.isEmpty else {
            return EmailReadAloudDocument(chunks: [], language: .enUS)
        }

        if let subject {
            let cleanSubject = collapseInlineWhitespace(sanitizeLongUrls(in: subject))
            if !cleanSubject.isEmpty,
               !rawChunks[0].localizedCaseInsensitiveContains(cleanSubject) {
                let subjectChunks = splitAtSentenceBoundaries(cleanSubject, limit: maxChunkLength)
                rawChunks.insert(contentsOf: subjectChunks, at: 0)
            }
        }

        let chunks = rawChunks.enumerated().map { EmailReadAloudChunk(id: $0.offset, text: $0.element) }
        let language = EmailReadAloudLanguage.detect(in: rawChunks.joined(separator: " "))
        return EmailReadAloudDocument(chunks: chunks, language: language)
    }

    static func stripHtml(_ html: String, includeQuotes: Bool) -> String {
        var result = html
        result = replaceMatches(of: scriptStyleHeadCommentRegex, in: result, with: "")
        if !includeQuotes {
            // Strip innermost-outward so nested blockquotes are cleanly removed.
            var previous = ""
            while previous != result {
                previous = result
                result = replaceMatches(of: blockquoteRegex, in: result, with: "\n")
            }
            result = stripQuotedHtmlContainers(result)
        }
        result = replaceMatches(of: blockBreakRegex, in: result, with: "\n")
        result = replaceMatches(of: htmlTagRegex, in: result, with: " ")
        return decodeHtmlEntities(result)
    }

    static func stripQuotedHtmlContainers(_ html: String) -> String {
        var output = ""
        output.reserveCapacity(html.count)

        var normalStart = html.startIndex
        var cursor = html.startIndex
        var activeQuoteTag: String?
        var depth = 0

        while cursor < html.endIndex, let lt = html[cursor...].firstIndex(of: "<") {
            let tagEnd = findTagCloseIndex(in: html, from: html.index(after: lt))
            guard let tagEnd else {
                break
            }

            let nextCursor = html.index(after: tagEnd)
            let parsed = parseHtmlTag(html[html.index(after: lt)..<tagEnd])
            cursor = nextCursor

            guard let parsed else {
                continue
            }

            if let activeTag = activeQuoteTag {
                if parsed.name == activeTag {
                    if parsed.isClosing {
                        depth -= 1
                        if depth == 0 {
                            output.append("\n")
                            activeQuoteTag = nil
                            normalStart = nextCursor
                        }
                    } else if !parsed.isSelfClosing {
                        depth += 1
                    }
                }
                continue
            }

            if !parsed.isClosing,
               quotedContainerTagNames.contains(parsed.name),
               hasQuoteClassOrId(in: parsed.attributes)
            {
                output.append(contentsOf: html[normalStart..<lt])
                if parsed.isSelfClosing {
                    output.append("\n")
                    normalStart = nextCursor
                } else {
                    activeQuoteTag = parsed.name
                    depth = 1
                }
            }
        }

        if activeQuoteTag != nil {
            // Malformed unclosed quote container: safely truncate at EOF instead of leaking quote text.
            output.append("\n")
        } else if normalStart < html.endIndex {
            output.append(contentsOf: html[normalStart..<html.endIndex])
        }

        return output
    }

    private struct ParsedHtmlTag {
        let name: String
        let isClosing: Bool
        let isSelfClosing: Bool
        let attributes: Substring
    }

    private static func findTagCloseIndex(in html: String, from start: String.Index) -> String.Index? {
        var idx = start
        var quote: Character?
        var firstUnquotedGt: String.Index?

        while idx < html.endIndex {
            let ch = html[idx]
            if let q = quote {
                if ch == q {
                    quote = nil
                }
            } else if ch == "\"" || ch == "'" {
                quote = ch
            } else if ch == ">" {
                return idx
            }
            if firstUnquotedGt == nil && ch == ">" {
                firstUnquotedGt = idx
            }
            idx = html.index(after: idx)
        }
        // Fallback if an unclosed attribute quote ran to EOF
        return firstUnquotedGt
    }

    private static func parseHtmlTag(_ inner: Substring) -> ParsedHtmlTag? {
        var idx = inner.startIndex
        while idx < inner.endIndex, inner[idx].isWhitespace {
            idx = inner.index(after: idx)
        }
        guard idx < inner.endIndex else { return nil }

        // Ignore declarations/comments like `<!DOCTYPE ...>` or `<?xml ...>`
        if inner[idx] == "!" || inner[idx] == "?" {
            return nil
        }

        var isClosing = false
        if inner[idx] == "/" {
            isClosing = true
            idx = inner.index(after: idx)
            while idx < inner.endIndex, inner[idx].isWhitespace {
                idx = inner.index(after: idx)
            }
        }

        let nameStart = idx
        while idx < inner.endIndex {
            let ch = inner[idx]
            if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == "_") {
                idx = inner.index(after: idx)
            } else {
                break
            }
        }
        guard nameStart < idx else { return nil }
        let name = inner[nameStart..<idx].lowercased()

        let trimmedEnd = inner.lastIndex(where: { !$0.isWhitespace })
        let isSelfClosing = !isClosing && trimmedEnd.map { inner[$0] == "/" } == true
        let attrEnd: String.Index
        if isSelfClosing, let trimmedEnd {
            attrEnd = trimmedEnd
        } else {
            attrEnd = inner.endIndex
        }
        let attributes = idx < attrEnd ? inner[idx..<attrEnd] : inner[inner.endIndex..<inner.endIndex]
        return ParsedHtmlTag(
            name: name,
            isClosing: isClosing,
            isSelfClosing: isSelfClosing,
            attributes: attributes
        )
    }

    private static func hasQuoteClassOrId(in attributes: Substring) -> Bool {
        guard !attributes.isEmpty else { return false }
        let raw = String(attributes)
        let ns = raw as NSString
        let matches = quoteClassOrIdRegex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        for match in matches {
            for group in 1...3 {
                let r = match.range(at: group)
                if r.location != NSNotFound, let swiftRange = Range(r, in: raw) {
                    let value = raw[swiftRange].lowercased()
                    if quotedContainerKeywords.contains(where: { value.contains($0) }) {
                        return true
                    }
                }
            }
        }
        return false
    }

    static func decodeHtmlEntities(_ input: String) -> String {
        var out = input
        let named: [(String, String)] = [
            ("&nbsp;", " "),
            ("&#160;", " "),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&amp;", "&"),
        ]
        for (entity, replacement) in named {
            out = out.replacingOccurrences(of: entity, with: replacement)
        }
        return out
    }

    static func stripQuotesAndSignatures(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        var kept: [String] = []

        for idx in lines.indices {
            let line = lines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Standard RFC 3676 signature delimiter (`-- ` on its own line) or `--`.
            if line == "-- " || trimmed == "--" {
                break
            }

            if matches(onWroteRegex, in: trimmed)
                || matches(zhWroteRegex, in: trimmed)
                || matches(originalMessageRegex, in: trimmed)
                || matches(zhSenderHeaderRegex, in: trimmed)
            {
                break
            }

            if matches(enFromHeaderRegex, in: trimmed),
               hasReplyHeaderFollowup(in: lines, afterIndex: idx) {
                break
            }

            if trimmed.hasPrefix(">") {
                continue
            }

            kept.append(line)
        }

        return kept.joined(separator: "\n")
    }

    private static func hasReplyHeaderFollowup(in lines: [String], afterIndex idx: Int) -> Bool {
        let upper = min(lines.count - 1, idx + 4)
        guard idx + 1 <= upper else { return false }
        for nextIdx in (idx + 1)...upper {
            let candidate = lines[nextIdx].trimmingCharacters(in: .whitespaces)
            if matches(enReplyFollowupHeaderRegex, in: candidate) {
                return true
            }
        }
        return false
    }

    static func sanitizeLongUrls(in text: String) -> String {
        let ns = text as NSString
        let matches = urlRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }

        let trailingPunctuation = CharacterSet(charactersIn: ".,;:!?)")
        var mutable = text
        for match in matches.reversed() {
            guard let swiftRange = Range(match.range, in: mutable) else { continue }
            var candidate = String(mutable[swiftRange])
            var suffix = ""
            while let last = candidate.unicodeScalars.last,
                  trailingPunctuation.contains(last),
                  !candidate.isEmpty {
                suffix.insert(Character(last), at: suffix.startIndex)
                candidate.removeLast()
            }

            guard candidate.count > 40 else { continue }

            let replacement: String
            if let host = URL(string: candidate)?.host, !host.isEmpty {
                let cleanHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
                replacement = cleanHost + suffix
            } else {
                replacement = suffix
            }
            mutable.replaceSubrange(swiftRange, with: replacement)
        }
        return mutable
    }

    static func chunkParagraphs(_ text: String) -> [String] {
        let paragraphs = text.components(separatedBy: "\n")
        var chunks: [String] = []
        for rawParagraph in paragraphs {
            let cleaned = collapseInlineWhitespace(rawParagraph)
            guard !cleaned.isEmpty else { continue }
            chunks.append(contentsOf: splitAtSentenceBoundaries(cleaned, limit: maxChunkLength))
        }
        return chunks
    }

    private static func splitAtSentenceBoundaries(_ text: String, limit: Int) -> [String] {
        guard text.count > limit else { return [text] }

        let terminators: Set<Character> = [".", "!", "?", "。", "！", "？"]
        var sentences: [String] = []
        var current = ""

        for ch in text {
            current.append(ch)
            if terminators.contains(ch) {
                let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    sentences.append(trimmed)
                }
                current = ""
            }
        }
        let remainder = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty {
            sentences.append(remainder)
        }

        var chunks: [String] = []
        var buffer = ""

        for sentence in sentences {
            if sentence.count > limit {
                if !buffer.isEmpty {
                    chunks.append(buffer)
                    buffer = ""
                }
                chunks.append(contentsOf: splitHardLimit(sentence, limit: limit))
                continue
            }

            let candidate = buffer.isEmpty ? sentence : "\(buffer) \(sentence)"
            if candidate.count <= limit {
                buffer = candidate
            } else {
                if !buffer.isEmpty {
                    chunks.append(buffer)
                }
                buffer = sentence
            }
        }

        if !buffer.isEmpty {
            chunks.append(buffer)
        }
        return chunks
    }

    private static func splitHardLimit(_ text: String, limit: Int) -> [String] {
        var result: [String] = []
        var remaining = text.trimmingCharacters(in: .whitespacesAndNewlines)

        while remaining.count > limit {
            let endIdx = remaining.index(remaining.startIndex, offsetBy: limit)
            let prefix = remaining[..<endIdx]
            let splitIdx: String.Index
            if let lastSpace = prefix.lastIndex(where: \.isWhitespace),
               lastSpace > remaining.startIndex {
                splitIdx = lastSpace
            } else {
                splitIdx = endIdx
            }
            let part = remaining[..<splitIdx].trimmingCharacters(in: .whitespacesAndNewlines)
            if !part.isEmpty {
                result.append(part)
            }
            remaining = remaining[splitIdx...].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if !remaining.isEmpty {
            result.append(remaining)
        }
        return result
    }

    private static func collapseInlineWhitespace(_ text: String) -> String {
        text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func replaceMatches(
        of regex: NSRegularExpression,
        in text: String,
        with template: String
    ) -> String {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    private static func matches(_ regex: NSRegularExpression, in text: String) -> Bool {
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, range: range) != nil
    }
}
