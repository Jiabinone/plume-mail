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
    case original
    case bilingual
    case translated

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("translation.mode.\(rawValue)", localeCode: localeCode)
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

public struct TranslatedParagraph: Identifiable, Sendable, Equatable {
    public let id: Int
    public let original: String
    public let translated: String

    public init(id: Int, original: String, translated: String) {
        self.id = id
        self.original = original
        self.translated = translated
    }
}

public struct EmailTranslationResult: Sendable, Equatable {
    public let messageId: String
    public let engine: TranslationEngine
    public let sourceLanguageCode: String?
    public let targetLanguage: TranslationTargetLanguage
    public let translatedSubject: String
    public let paragraphs: [TranslatedParagraph]

    public init(
        messageId: String,
        engine: TranslationEngine,
        sourceLanguageCode: String?,
        targetLanguage: TranslationTargetLanguage,
        translatedSubject: String,
        paragraphs: [TranslatedParagraph]
    ) {
        self.messageId = messageId
        self.engine = engine
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguage = targetLanguage
        self.translatedSubject = translatedSubject
        self.paragraphs = paragraphs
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

    public static func smartTargetLanguage(
        for text: String,
        preferredDefault: TranslationTargetLanguage
    ) -> TranslationTargetLanguage {
        let sample = String(text.prefix(1000)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return preferredDefault }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let dominant = recognizer.dominantLanguage else {
            return preferredDefault
        }

        if (dominant == .simplifiedChinese || dominant == .traditionalChinese) && preferredDefault == .zhHans {
            return .en
        }
        if dominant == .english && preferredDefault == .en {
            return .zhHans
        }
        return preferredDefault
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
