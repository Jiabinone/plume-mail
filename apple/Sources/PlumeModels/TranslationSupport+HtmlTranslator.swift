import Foundation

public enum EmailHtmlTranslator {
    private static let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr",
    ]
    private static let skipTags: Set<String> = [
        "style", "script", "pre", "code", "kbd", "samp", "var",
        "svg", "math", "noscript", "template", "title", "head",
    ]
    private static let compactInlineAncestors: Set<String> = [
        "a", "button", "th", "label", "option", "sub", "sup", "dt", "summary",
    ]
    private static let inlineFlowTags: Set<String> = [
        "a", "span", "strong", "b", "em", "i", "u", "s", "del", "ins",
        "mark", "small", "abbr", "code", "kbd", "samp", "var", "font",
        "q", "cite", "sub", "sup", "label", "button",
    ]

    private enum RawToken {
        case markup(String, tagName: String?, isClosing: Bool, isSelfClosing: Bool, isCommentOrDecl: Bool)
        case text(
            raw: String,
            leadingWS: String,
            core: String,
            trailingWS: String,
            translatable: Bool,
            inCompactAncestor: Bool
        )
    }

    public static func prepare(html: String) -> PreparedHtmlTranslation {
        let rawTokens = tokenize(html)
        var pieces: [HtmlTranslationPiece] = []
        pieces.reserveCapacity(rawTokens.count)

        var uniqueTexts: [String] = []
        var uniqueIndexByText: [String: Int] = [:]

        for idx in rawTokens.indices {
            switch rawTokens[idx] {
            case .markup(let raw, _, _, _, _):
                pieces.append(.raw(raw))
            case .text(let raw, let leadingWS, let core, let trailingWS, let translatable, let inCompactAncestor):
                guard translatable else {
                    pieces.append(.raw(raw))
                    continue
                }
                let uniqueIdx: Int
                if let existing = uniqueIndexByText[core] {
                    uniqueIdx = existing
                } else {
                    uniqueIdx = uniqueTexts.count
                    uniqueTexts.append(core)
                    uniqueIndexByText[core] = uniqueIdx
                }
                let placement: HtmlBilingualPlacement =
                    (inCompactAncestor || hasSiblingInlineContent(at: idx, in: rawTokens))
                    ? .inline
                    : .block
                pieces.append(
                    .translatable(
                        HtmlTranslatableSegment(
                            uniqueIndex: uniqueIdx,
                            leadingWhitespace: leadingWS,
                            core: core,
                            trailingWhitespace: trailingWS,
                            placement: placement
                        ),
                        rawOriginal: raw
                    )
                )
            }
        }

        return PreparedHtmlTranslation(pieces: pieces, uniqueTexts: uniqueTexts)
    }

    public static func escapeHTML(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for ch in text {
            switch ch {
            case "&": out.append("&amp;")
            case "<": out.append("&lt;")
            case ">": out.append("&gt;")
            case "\"": out.append("&quot;")
            case "'": out.append("&#39;")
            default: out.append(ch)
            }
        }
        return out
    }

    private static func tokenize(_ html: String) -> [RawToken] {
        var tokens: [RawToken] = []
        var ancestorStack: [String] = []

        var i = html.startIndex
        let end = html.endIndex

        while i < end {
            if html[i] == "<" {
                let tagStart = i

                // HTML comment <!-- ... -->
                if html[i...].hasPrefix("<!--") {
                    if let closeRange = html.range(of: "-->", range: html.index(i, offsetBy: 4, limitedBy: end).map { $0..<end } ?? i..<end) {
                        i = closeRange.upperBound
                    } else {
                        i = end
                    }
                    tokens.append(.markup(String(html[tagStart..<i]), tagName: nil, isClosing: false, isSelfClosing: false, isCommentOrDecl: true))
                    continue
                }

                // Processing instruction <? ... ?>
                if html[i...].hasPrefix("<?") {
                    if let closeRange = html.range(of: "?>", range: html.index(i, offsetBy: 2, limitedBy: end).map { $0..<end } ?? i..<end) {
                        i = closeRange.upperBound
                    } else {
                        i = end
                    }
                    tokens.append(.markup(String(html[tagStart..<i]), tagName: nil, isClosing: false, isSelfClosing: false, isCommentOrDecl: true))
                    continue
                }

                // Declaration / DOCTYPE / CDATA <! ... >
                if html[i...].hasPrefix("<![CDATA[") {
                    if let closeRange = html.range(of: "]]>", range: html.index(i, offsetBy: 9, limitedBy: end).map { $0..<end } ?? i..<end) {
                        i = closeRange.upperBound
                    } else {
                        i = end
                    }
                    tokens.append(.markup(String(html[tagStart..<i]), tagName: nil, isClosing: false, isSelfClosing: false, isCommentOrDecl: true))
                    continue
                }

                if html[i...].hasPrefix("<!") {
                    i = advancePastTagEnd(in: html, from: i)
                    tokens.append(.markup(String(html[tagStart..<i]), tagName: nil, isClosing: false, isSelfClosing: false, isCommentOrDecl: true))
                    continue
                }

                // Regular opening/closing tag (respecting quotes)
                i = advancePastTagEnd(in: html, from: i)
                let rawTag = String(html[tagStart..<i])
                let parsed = parseTagHeader(rawTag)

                if let tagName = parsed.name {
                    // Raw-text elements <style> / <script>: scan straight to matching closing tag
                    if !parsed.isClosing && !parsed.isSelfClosing && (tagName == "style" || tagName == "script") {
                        let closingNeedle = "</\(tagName)"
                        if let closeStart = html.range(of: closingNeedle, options: [.caseInsensitive], range: i..<end) {
                            let closeEnd = advancePastTagEnd(in: html, from: closeStart.lowerBound)
                            let fullBlock = String(html[tagStart..<closeEnd])
                            i = closeEnd
                            tokens.append(.markup(fullBlock, tagName: tagName, isClosing: false, isSelfClosing: true, isCommentOrDecl: false))
                            continue
                        } else {
                            let fullBlock = String(html[tagStart..<end])
                            i = end
                            tokens.append(.markup(fullBlock, tagName: tagName, isClosing: false, isSelfClosing: true, isCommentOrDecl: false))
                            continue
                        }
                    }

                    if parsed.isClosing {
                        if let matchIdx = ancestorStack.lastIndex(of: tagName) {
                            ancestorStack.removeSubrange(matchIdx..<ancestorStack.count)
                        }
                    } else if !parsed.isSelfClosing && !voidTags.contains(tagName) {
                        ancestorStack.append(tagName)
                    }
                }

                tokens.append(.markup(
                    rawTag,
                    tagName: parsed.name,
                    isClosing: parsed.isClosing,
                    isSelfClosing: parsed.isSelfClosing,
                    isCommentOrDecl: false
                ))
            } else {
                let textStart = i
                while i < end && html[i] != "<" {
                    i = html.index(after: i)
                }
                let rawText = String(html[textStart..<i])
                let inSkip = ancestorStack.contains(where: { skipTags.contains($0) })
                if inSkip {
                    tokens.append(.text(raw: rawText, leadingWS: "", core: "", trailingWS: "", translatable: false, inCompactAncestor: false))
                    continue
                }

                let decoded = decodeEntities(rawText)
                let (leading, core, trailing) = splitWhitespace(decoded)
                let translatable = isTranslatableText(core)
                let inCompact = ancestorStack.contains(where: { compactInlineAncestors.contains($0) })
                tokens.append(.text(
                    raw: rawText,
                    leadingWS: leading,
                    core: core,
                    trailingWS: trailing,
                    translatable: translatable,
                    inCompactAncestor: inCompact
                ))
            }
        }

        return tokens
    }

    private static func hasSiblingInlineContent(at index: Int, in tokens: [RawToken]) -> Bool {
        // Check if within the current block (stopping at block tags, <br>, <hr>),
        // there is another non-whitespace text node in the same inline flow.
        func scan(direction: Int) -> Bool {
            var idx = index + direction
            var sawInlineTag = false
            while idx >= 0 && idx < tokens.count {
                switch tokens[idx] {
                case .markup(_, let tagName, _, _, let isCommentOrDecl):
                    if isCommentOrDecl {
                        idx += direction
                        continue
                    }
                    guard let name = tagName else {
                        idx += direction
                        continue
                    }
                    if inlineFlowTags.contains(name) {
                        sawInlineTag = true
                        idx += direction
                        continue
                    }
                    // Block tag or <br>/<hr>/<img> etc. terminates the inline run.
                    return false
                case .text(_, _, let core, _, _, _):
                    if core.isEmpty {
                        idx += direction
                        continue
                    }
                    return sawInlineTag
                }
            }
            return false
        }
        return scan(direction: -1) || scan(direction: 1)
    }

    private static func advancePastTagEnd(in html: String, from start: String.Index) -> String.Index {
        let end = html.endIndex
        var i = html.index(after: start)
        var quote: Character? = nil
        while i < end {
            let ch = html[i]
            if let q = quote {
                if ch == q { quote = nil }
            } else {
                if ch == "\"" || ch == "'" {
                    quote = ch
                } else if ch == ">" {
                    return html.index(after: i)
                }
            }
            i = html.index(after: i)
        }
        return end
    }

    private static func parseTagHeader(_ rawTag: String) -> (name: String?, isClosing: Bool, isSelfClosing: Bool) {
        guard rawTag.first == "<", rawTag.last == ">" else {
            return (nil, false, false)
        }
        let inner = rawTag.dropFirst().dropLast().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !inner.isEmpty else { return (nil, false, false) }

        var isClosing = false
        var scan = inner[...]
        if scan.first == "/" {
            isClosing = true
            scan = scan.dropFirst()
        }
        let isSelfClosing = !isClosing && inner.hasSuffix("/")

        var name = ""
        for ch in scan {
            if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == ":") {
                name.append(ch)
            } else {
                break
            }
        }
        guard !name.isEmpty else { return (nil, isClosing, isSelfClosing) }
        return (name.lowercased(), isClosing, isSelfClosing)
    }

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        var i = text.startIndex
        let end = text.endIndex
        while i < end {
            if text[i] == "&",
               let semi = text[i..<end].firstIndex(of: ";"),
               text.distance(from: i, to: semi) <= 10 {
                let entity = String(text[text.index(after: i)..<semi])
                if let decoded = decodeSingleEntity(entity) {
                    out.append(decoded)
                    i = text.index(after: semi)
                    continue
                }
            }
            out.append(text[i])
            i = text.index(after: i)
        }
        return out
    }

    private static func decodeSingleEntity(_ entity: String) -> String? {
        switch entity {
        case "nbsp": return " "
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        case "middot": return "·"
        case "mdash": return "—"
        case "ndash": return "–"
        case "copy": return "©"
        case "reg": return "®"
        case "trade": return "™"
        case "hellip": return "…"
        default:
            if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
                if let code = UInt32(entity.dropFirst(2), radix: 16), let scalar = UnicodeScalar(code) {
                    return String(scalar)
                }
            } else if entity.hasPrefix("#") {
                if let code = UInt32(entity.dropFirst(1), radix: 10), let scalar = UnicodeScalar(code) {
                    return String(scalar)
                }
            }
            return nil
        }
    }

    private static func splitWhitespace(_ text: String) -> (String, String, String) {
        var start = text.startIndex
        let end = text.endIndex
        while start < end && text[start].isWhitespace {
            start = text.index(after: start)
        }
        if start == end {
            return (text, "", "")
        }
        var lastNonWS = text.index(before: end)
        while lastNonWS > start && text[lastNonWS].isWhitespace {
            lastNonWS = text.index(before: lastNonWS)
        }
        let coreEnd = text.index(after: lastNonWS)
        return (String(text[..<start]), String(text[start..<coreEnd]), String(text[coreEnd...]))
    }

    private static func isTranslatableText(_ core: String) -> Bool {
        guard !core.isEmpty else { return false }

        // Must contain at least one Unicode letter
        guard core.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }) else {
            return false
        }

        // Skip single ASCII character (e.g. "X", "a")
        if core.count == 1 && core.unicodeScalars.allSatisfy({ $0.isASCII }) {
            return false
        }

        let hasWhitespace = core.contains(where: { $0.isWhitespace })
        if !hasWhitespace {
            let lower = core.lowercased()
            // Skip bare URLs
            if lower.hasPrefix("http://") || lower.hasPrefix("https://")
                || lower.hasPrefix("mailto:") || lower.hasPrefix("ftp://") {
                return false
            }
            // Skip bare email addresses
            if let at = lower.firstIndex(of: "@"),
               at > lower.startIndex,
               lower[lower.index(after: at)...].contains(".") {
                return false
            }
            // Skip bare version tags (e.g. v0.1.16, 1.2.3-rc.1)
            if lower.range(of: #"^v?\d+(?:\.\d+)+(?:[-+][a-z0-9._-]+)?$"#, options: .regularExpression) != nil {
                return false
            }
            // Skip bare git commit hashes (7..40 hex chars with at least one digit)
            if lower.range(of: #"^[0-9a-f]{7,40}$"#, options: .regularExpression) != nil,
               lower.contains(where: { $0.isNumber }) {
                return false
            }
        }

        return true
    }

    public struct AiSegmentChunk: Sendable, Equatable {
        public let indices: [Int]
        public let payload: String

        public init(indices: [Int], payload: String) {
            self.indices = indices
            self.payload = payload
        }
    }

    /// Encodes `uniqueTexts` into `[SEG N] ...` chunks sized safely for LLM structured translation.
    public static func encodeAiSegmentChunks(
        uniqueTexts: [String],
        maxSegmentsPerChunk: Int = 35,
        maxCharsPerChunk: Int = 3500
    ) -> [AiSegmentChunk] {
        guard !uniqueTexts.isEmpty else { return [] }
        let segLimit = max(1, maxSegmentsPerChunk)
        let charLimit = max(100, maxCharsPerChunk)

        var chunks: [AiSegmentChunk] = []
        var curIndices: [Int] = []
        var curLines: [String] = []
        var curChars = 0

        for (idx, raw) in uniqueTexts.enumerated() {
            let line = "[SEG \(idx)] \(raw)"
            let lineLen = line.count + 1
            if !curIndices.isEmpty && (curIndices.count >= segLimit || curChars + lineLen > charLimit) {
                chunks.append(AiSegmentChunk(indices: curIndices, payload: curLines.joined(separator: "\n")))
                curIndices = []
                curLines = []
                curChars = 0
            }
            curIndices.append(idx)
            curLines.append(line)
            curChars += lineLen
        }

        if !curIndices.isEmpty {
            chunks.append(AiSegmentChunk(indices: curIndices, payload: curLines.joined(separator: "\n")))
        }
        return chunks
    }

    /// Decodes `[SEG N] <translated>` blocks returned by an LLM back into `[segmentIndex: translatedText]`.
    public static func decodeAiSegmentPayload(
        _ payload: String,
        allowedIndices: Set<Int>? = nil
    ) -> [Int: String] {
        let normalized = payload
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let pattern = #"(?m)^\s*\[SEG\s+(\d+)\]\s*:?[ \t]*"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
        let ns = normalized as NSString
        let matches = regex.matches(in: normalized, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [:] }

        var result: [Int: String] = [:]
        for i in matches.indices {
            let match = matches[i]
            let idStr = ns.substring(with: match.range(at: 1))
            guard let idx = Int(idStr) else { continue }
            if let allowedIndices, !allowedIndices.contains(idx) { continue }

            let contentStart = match.range.location + match.range.length
            let contentEnd = (i + 1 < matches.count) ? matches[i + 1].range.location : ns.length
            guard contentEnd >= contentStart else { continue }
            let rawSegment = ns.substring(with: NSRange(location: contentStart, length: contentEnd - contentStart))
            let cleaned = rawSegment.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                result[idx] = cleaned
            }
        }
        return result
    }
}
