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
