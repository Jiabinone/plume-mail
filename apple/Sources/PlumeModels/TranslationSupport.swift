import Foundation
import NaturalLanguage

public enum TranslationEngine: String, Codable, Sendable, CaseIterable, Identifiable {
    case system = "system"
    case ai = "ai"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("translation.engine.\(rawValue)", localeCode: localeCode)
    }
}

public enum TranslationDisplayMode: String, Sendable, CaseIterable, Identifiable {
    case translated
    case bilingual
    case original

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("translation.mode.\(rawValue)", localeCode: localeCode)
    }

    /// Deterministic reading-pane cycle for the `T` / `⇧⌘T` shortcut: Translated → Bilingual → Original → Translated.
    public var nextCycledMode: TranslationDisplayMode {
        switch self {
        case .translated: .bilingual
        case .bilingual: .original
        case .original: .translated
        }
    }
}

public enum TranslationTargetLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .zhHans: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }

    public var localeLanguage: Locale.Language {
        Locale.Language(identifier: rawValue)
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public static func from(code: String) -> TranslationTargetLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") {
            return .zhHans
        }
        if norm == "en" || norm.hasPrefix("en-") {
            return .en
        }
        if norm == "ja" || norm.hasPrefix("ja-") {
            return .ja
        }
        if norm == "ko" || norm.hasPrefix("ko-") {
            return .ko
        }
        if norm == "fr" || norm.hasPrefix("fr-") {
            return .fr
        }
        if norm == "de" || norm.hasPrefix("de-") {
            return .de
        }
        if norm == "es" || norm.hasPrefix("es-") {
            return .es
        }
        return .zhHans
    }
}

public struct TranslatedParagraph: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let original: String
    public let translated: String

    public init(id: Int, original: String, translated: String) {
        self.id = id
        self.original = original
        self.translated = translated
    }
}

public struct EmailTranslationResult: Codable, Sendable, Equatable {
    public let messageId: String
    public let engine: TranslationEngine
    public let sourceLanguageCode: String?
    public let targetLanguage: TranslationTargetLanguage
    public let translatedSubject: String
    public let paragraphs: [TranslatedParagraph]
    public let translatedHtml: String?
    public let bilingualHtml: String?

    public init(
        messageId: String,
        engine: TranslationEngine,
        sourceLanguageCode: String?,
        targetLanguage: TranslationTargetLanguage,
        translatedSubject: String,
        paragraphs: [TranslatedParagraph],
        translatedHtml: String? = nil,
        bilingualHtml: String? = nil
    ) {
        self.messageId = messageId
        self.engine = engine
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.paragraphs = paragraphs
        self.translatedHtml = translatedHtml
        self.bilingualHtml = bilingualHtml
    }
}

public enum HtmlBilingualPlacement: Sendable, Equatable {
    case block
    case inline
}

public struct HtmlTranslatableSegment: Sendable, Equatable {
    public let uniqueIndex: Int
    public let leadingWhitespace: String
    public let core: String
    public let trailingWhitespace: String
    public let placement: HtmlBilingualPlacement

    public init(
        uniqueIndex: Int,
        leadingWhitespace: String,
        core: String,
        trailingWhitespace: String,
        placement: HtmlBilingualPlacement
    ) {
        self.uniqueIndex = uniqueIndex
        self.leadingWhitespace = leadingWhitespace
        self.core = core
        self.trailingWhitespace = trailingWhitespace
        self.placement = placement
    }
}

public enum HtmlTranslationPiece: Sendable, Equatable {
    case raw(String)
    case translatable(HtmlTranslatableSegment, rawOriginal: String)
}

public struct PreparedHtmlTranslation: Sendable, Equatable {
    public let pieces: [HtmlTranslationPiece]
    public let uniqueTexts: [String]

    public init(pieces: [HtmlTranslationPiece], uniqueTexts: [String]) {
        self.pieces = pieces
        self.uniqueTexts = uniqueTexts
    }

    public var hasTranslatableContent: Bool {
        !uniqueTexts.isEmpty
    }

    public func renderTranslatedHtml(translations: [Int: String]) -> String {
        var output = ""
        output.reserveCapacity(pieces.count * 24)
        for piece in pieces {
            switch piece {
            case .raw(let text):
                output.append(text)
            case .translatable(let seg, let rawOriginal):
                if let translated = translations[seg.uniqueIndex]?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !translated.isEmpty {
                    output.append(seg.leadingWhitespace)
                    output.append(EmailHtmlTranslator.escapeHTML(translated))
                    output.append(seg.trailingWhitespace)
                } else {
                    output.append(rawOriginal)
                }
            }
        }
        return output
    }

    public func renderBilingualHtml(translations: [Int: String]) -> String {
        var output = ""
        output.reserveCapacity(pieces.count * 36)
        for piece in pieces {
            switch piece {
            case .raw(let text):
                output.append(text)
            case .translatable(let seg, let rawOriginal):
                guard let rawTr = translations[seg.uniqueIndex]?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !rawTr.isEmpty,
                      rawTr.caseInsensitiveCompare(seg.core) != .orderedSame else {
                    output.append(rawOriginal)
                    continue
                }
                let escapedTr = EmailHtmlTranslator.escapeHTML(rawTr)
                switch seg.placement {
                case .inline:
                    output.append(seg.leadingWhitespace)
                    output.append(EmailHtmlTranslator.escapeHTML(seg.core))
                    output.append("<span class=\"plume-bi-tr-inline\"> · \(escapedTr)</span>")
                    output.append(seg.trailingWhitespace)
                case .block:
                    output.append(rawOriginal)
                    output.append("<span class=\"plume-bi-tr-wrap\"><span class=\"plume-bi-tr-block\">\(escapedTr)</span></span>")
                }
            }
        }
        return output
    }
}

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

public enum EmailTranslationHelper {
    public static func extractParagraphs(textBody: String, fallbackHTML: String? = nil) -> [String] {
        let normalizedPlain = normalizeNewlines(textBody).trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceText: String
        if !normalizedPlain.isEmpty {
            sourceText = normalizedPlain
        } else if let html = fallbackHTML, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sourceText = stripHTML(html)
        } else {
            return []
        }
        return splitParagraphs(sourceText)
    }

    public static func detectSourceLanguageIdentifier(for text: String) -> String? {
        let sample = cleanedLanguageDetectionSample(from: text)
        guard !sample.isEmpty else { return nil }

        var cjkCount = 0
        var latinCount = 0
        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) {
                latinCount += 1
            }
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        let dominant = recognizer.dominantLanguage

        // Mixed-brand Chinese emails (e.g. "您与 “X” 共享了一些 Google 账号数据") often have
        // high Latin brand counts; prioritize Chinese when meaningful CJK prose is present
        // (unless Apple's recognizer clearly identified Japanese or Korean).
        if dominant != .japanese && dominant != .korean && cjkCount >= 4 && cjkCount * 3 >= latinCount {
            if dominant == .traditionalChinese {
                return "zh-Hant"
            }
            return "zh-Hans"
        }

        switch dominant {
        case .simplifiedChinese: return "zh-Hans"
        case .traditionalChinese: return "zh-Hant"
        case .english: return "en"
        case .japanese: return "ja"
        case .korean: return "ko"
        case .french: return "fr"
        case .german: return "de"
        case .spanish: return "es"
        default:
            return cjkCount >= 4 ? "zh-Hans" : nil
        }
    }

    /// Returns `true` when `text` has a confidently detected language distinct from `nativeTarget`.
    public static func shouldAutoTranslateForeign(
        text: String,
        nativeTarget: TranslationTargetLanguage
    ) -> Bool {
        guard let sourceId = detectSourceLanguageIdentifier(for: text) else {
            return false
        }
        if nativeTarget == .zhHans && (sourceId == "zh-Hans" || sourceId == "zh-Hant") {
            return false
        }
        return sourceId != nativeTarget.rawValue
    }

    public static func smartTargetLanguage(
        for text: String,
        preferredDefault: TranslationTargetLanguage
    ) -> TranslationTargetLanguage {
        guard let sourceId = detectSourceLanguageIdentifier(for: text) else {
            return preferredDefault
        }
        if (sourceId == "zh-Hans" || sourceId == "zh-Hant") && preferredDefault == .zhHans {
            return .en
        }
        if sourceId == "en" && preferredDefault == .en {
            return .zhHans
        }
        return preferredDefault
    }

    private static func cleanedLanguageDetectionSample(from text: String) -> String {
        var cleaned = String(text.prefix(4000))
        cleaned = cleaned.replacingOccurrences(
            of: "<!--([\\s\\S]*?)-->",
            with: " ",
            options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(
            of: "<[^>]+>",
            with: " ",
            options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(
            of: "https?://\\S+",
            with: " ",
            options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(
            of: "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}",
            with: " ",
            options: .regularExpression
        )
        cleaned = cleaned.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        )
        return String(cleaned.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
    }

    public static func pairParagraphs(
        originals: [String],
        translatedBody: String
    ) -> [TranslatedParagraph] {
        let translated = splitParagraphs(normalizeNewlines(translatedBody))
        if originals.isEmpty {
            return translated.enumerated().map { idx, text in
                TranslatedParagraph(id: idx, original: "", translated: text)
            }
        }
        if translated.isEmpty {
            return originals.enumerated().map { idx, text in
                TranslatedParagraph(id: idx, original: text, translated: "")
            }
        }
        if originals.count == translated.count {
            return zip(originals, translated).enumerated().map { idx, pair in
                TranslatedParagraph(id: idx, original: pair.0, translated: pair.1)
            }
        }
        if translated.count == 1 && originals.count > 1 {
            return [
                TranslatedParagraph(
                    id: 0,
                    original: originals.joined(separator: "\n\n"),
                    translated: translated[0]
                )
            ]
        }
        let maxCount = max(originals.count, translated.count)
        return (0..<maxCount).map { idx in
            let orig = idx < originals.count ? originals[idx] : ""
            let tr = idx < translated.count ? translated[idx] : ""
            return TranslatedParagraph(id: idx, original: orig, translated: tr)
        }
    }

    private static func normalizeNewlines(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func splitParagraphs(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let doubleSplit = trimmed
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if doubleSplit.count > 1 {
            return doubleSplit
        }
        let singleSplit = trimmed
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return singleSplit.isEmpty ? [trimmed] : singleSplit
    }

    private static func stripHTML(_ html: String) -> String {
        var result = normalizeNewlines(html)
        let patterns: [(String, String)] = [
            ("(?is)<script[^>]*>.*?</script>", " "),
            ("(?is)<style[^>]*>.*?</style>", " "),
            ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</(p|div|li|tr|h[1-6]|blockquote)>", "\n\n"),
            ("<[^>]+>", ""),
        ]
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: replacement)
            }
        }
        let entities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
        ]
        for (entity, value) in entities {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension AiConfig {
    private var parsedEndpointURL: URL? {
        let trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") {
            return URL(string: trimmed)
        }
        if trimmed == "::1" {
            return URL(string: "http://[::1]")
        }
        return URL(string: "http://\(trimmed)")
    }

    var isLocalEndpoint: Bool {
        guard backend == .api else { return false }
        guard let rawHost = parsedEndpointURL?.host?.lowercased() else { return false }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return host == "localhost"
            || host == "127.0.0.1"
            || host == "::1"
            || host.hasSuffix(".local")
    }

    var endpointDisplayHost: String {
        switch backend {
        case .cli:
            return cliPreset.rawValue
        case .api:
            let trimmed = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            if let host = parsedEndpointURL?.host, !host.isEmpty {
                return host
            }
            return trimmed.isEmpty ? "AI" : trimmed
        }
    }
}

public func detectComposeTargetLanguage(from text: String) -> TranslationTargetLanguage? {
    let sample = String(text.prefix(1500)).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !sample.isEmpty else { return nil }

    let recognizer = NLLanguageRecognizer()
    recognizer.processString(sample)

    let hypotheses = recognizer.languageHypotheses(withMaximum: 2)
    guard let dominant = recognizer.dominantLanguage,
          let confidence = hypotheses[dominant],
          confidence >= 0.5 else {
        return nil
    }

    switch dominant {
    case .simplifiedChinese, .traditionalChinese:
        return .zhHans
    case .english:
        return .en
    case .japanese:
        return .ja
    case .korean:
        return .ko
    case .french:
        return .fr
    case .german:
        return .de
    case .spanish:
        return .es
    default:
        return nil
    }
}

public struct SenderPreference: Codable, Sendable, Equatable, Identifiable {
    public var id: String { senderAddr }
    public var senderAddr: String
    public var autoTranslate: Bool?
    public var displayMode: String?
    public var engine: String?
    public var forceLightPaper: Bool?
    public var defaultCategory: MailCategory?
    public var isVip: Bool?
    public var unsubscribedAtTs: Int64?
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case senderAddr = "sender_addr"
        case autoTranslate = "auto_translate"
        case displayMode = "display_mode"
        case engine
        case forceLightPaper = "force_light_paper"
        case defaultCategory = "default_category"
        case isVip = "is_vip"
        case unsubscribedAtTs = "unsubscribed_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        senderAddr: String,
        autoTranslate: Bool? = nil,
        displayMode: String? = nil,
        engine: String? = nil,
        forceLightPaper: Bool? = nil,
        defaultCategory: MailCategory? = nil,
        isVip: Bool? = nil,
        unsubscribedAtTs: Int64? = nil,
        updatedAtTs: Int64 = 0
    ) {
        self.senderAddr = senderAddr
        self.autoTranslate = autoTranslate
        self.displayMode = displayMode
        self.engine = engine
        self.forceLightPaper = forceLightPaper
        self.defaultCategory = defaultCategory
        self.isVip = isVip
        self.unsubscribedAtTs = unsubscribedAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.senderAddr = try c.decode(String.self, forKey: .senderAddr)
        self.autoTranslate = try c.decodeIfPresent(Bool.self, forKey: .autoTranslate)
        self.displayMode = try c.decodeIfPresent(String.self, forKey: .displayMode)
        self.engine = try c.decodeIfPresent(String.self, forKey: .engine)
        self.forceLightPaper = try c.decodeIfPresent(Bool.self, forKey: .forceLightPaper)
        self.defaultCategory = try c.decodeIfPresent(MailCategory.self, forKey: .defaultCategory)
        self.isVip = try c.decodeIfPresent(Bool.self, forKey: .isVip)
        self.unsubscribedAtTs = try c.decodeIfPresent(Int64.self, forKey: .unsubscribedAtTs)
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(senderAddr, forKey: .senderAddr)
        if let autoTranslate {
            try c.encode(autoTranslate, forKey: .autoTranslate)
        } else {
            try c.encodeNil(forKey: .autoTranslate)
        }
        if let displayMode {
            try c.encode(displayMode, forKey: .displayMode)
        } else {
            try c.encodeNil(forKey: .displayMode)
        }
        if let engine {
            try c.encode(engine, forKey: .engine)
        } else {
            try c.encodeNil(forKey: .engine)
        }
        if let forceLightPaper {
            try c.encode(forceLightPaper, forKey: .forceLightPaper)
        } else {
            try c.encodeNil(forKey: .forceLightPaper)
        }
        if let defaultCategory {
            try c.encode(defaultCategory, forKey: .defaultCategory)
        } else {
            try c.encodeNil(forKey: .defaultCategory)
        }
        if let isVip {
            try c.encode(isVip, forKey: .isVip)
        } else {
            try c.encodeNil(forKey: .isVip)
        }
        if let unsubscribedAtTs {
            try c.encode(unsubscribedAtTs, forKey: .unsubscribedAtTs)
        } else {
            try c.encodeNil(forKey: .unsubscribedAtTs)
        }
        try c.encode(updatedAtTs, forKey: .updatedAtTs)
    }

    public var isEmpty: Bool {
        autoTranslate == nil
            && displayMode == nil
            && engine == nil
            && forceLightPaper == nil
            && defaultCategory == nil
            && isVip == nil
            && unsubscribedAtTs == nil
    }

    public var parsedDisplayMode: TranslationDisplayMode? {
        displayMode.flatMap { TranslationDisplayMode(rawValue: $0) }
    }

    public var parsedEngine: TranslationEngine? {
        engine.flatMap { TranslationEngine(rawValue: $0) }
    }

    public static func normalizedAddress(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

public struct ResolvedReadingBehavior: Sendable, Equatable {
    public let shouldAutoTranslate: Bool
    public let targetLanguage: TranslationTargetLanguage
    public let engine: TranslationEngine
    public let displayMode: TranslationDisplayMode
    public let forceLightPaper: Bool

    public init(
        shouldAutoTranslate: Bool,
        targetLanguage: TranslationTargetLanguage,
        engine: TranslationEngine,
        displayMode: TranslationDisplayMode,
        forceLightPaper: Bool
    ) {
        self.shouldAutoTranslate = shouldAutoTranslate
        self.targetLanguage = targetLanguage
        self.engine = engine
        self.displayMode = displayMode
        self.forceLightPaper = forceLightPaper
    }
}

public enum SenderPreferenceResolver {
    public static func resolve(
        senderPreference: SenderPreference?,
        globalAutoTranslateForeign: Bool,
        globalEngine: TranslationEngine,
        textSample: String,
        nativeTarget: TranslationTargetLanguage,
        sessionManualAutoTranslate: Bool? = nil,
        sessionManualDisplayMode: TranslationDisplayMode? = nil,
        sessionManualEngine: TranslationEngine? = nil,
        sessionManualForceLightPaper: Bool? = nil
    ) -> ResolvedReadingBehavior {
        let targetLanguage = EmailTranslationHelper.smartTargetLanguage(
            for: textSample,
            preferredDefault: nativeTarget
        )

        let shouldAutoTranslate: Bool
        if let manual = sessionManualAutoTranslate {
            shouldAutoTranslate = manual
        } else if let prefAuto = senderPreference?.autoTranslate {
            shouldAutoTranslate = prefAuto
        } else {
            shouldAutoTranslate = globalAutoTranslateForeign
                && EmailTranslationHelper.shouldAutoTranslateForeign(
                    text: textSample,
                    nativeTarget: nativeTarget
                )
        }

        let engine = sessionManualEngine ?? senderPreference?.parsedEngine ?? globalEngine
        let displayMode = sessionManualDisplayMode ?? senderPreference?.parsedDisplayMode ?? .translated
        let forceLightPaper = sessionManualForceLightPaper ?? senderPreference?.forceLightPaper ?? false

        return ResolvedReadingBehavior(
            shouldAutoTranslate: shouldAutoTranslate,
            targetLanguage: targetLanguage,
            engine: engine,
            displayMode: displayMode,
            forceLightPaper: forceLightPaper
        )
    }
}
