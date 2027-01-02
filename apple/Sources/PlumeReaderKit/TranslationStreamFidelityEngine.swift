import Foundation
import PlumeModels

/// Deterministic terminology glossary fidelity auditor and timing formatter for streaming
/// AI email translations.
package enum TranslationStreamFidelityEngine: Sendable {
    /// Audits every enabled glossary entry whose source term appears in the original email
    /// (subject + plain/HTML body) against the translated output, classifying each rule as
    /// `.verified` or `.drifted`.
    package static func audit(
        detail: MessageDetail,
        translation: EmailTranslationResult?,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> TranslationGlossaryFidelityAudit {
        guard let translation else { return .empty }

        let translatedCorpus = buildTranslatedCorpus(from: translation)
        guard !translatedCorpus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }

        let sourceCorpus = buildSourceCorpus(detail: detail, translation: translation)
        guard !sourceCorpus.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }

        let normalizedTranslatedCorpus = normalizePunctuationAndSpacing(translatedCorpus)
        var seenSources: Set<String> = []
        var drifted: [GlossaryTermAuditEntry] = []
        var verified: [GlossaryTermAuditEntry] = []

        for entry in glossaryEntries where entry.isEnabled {
            let source = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !source.isEmpty else { continue }

            let canonicalKey = source.lowercased()
            guard seenSources.insert(canonicalKey).inserted else { continue }
            guard containsTerm(source, in: sourceCorpus, caseSensitive: false) else { continue }

            let trimmedTarget = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let preserveOriginal = entry.effectivePreserveOriginal || trimmedTarget.isEmpty
            let expectedDisplay = preserveOriginal ? source : trimmedTarget

            let isVerified: Bool
            if preserveOriginal {
                if containsTerm(source, in: translatedCorpus, caseSensitive: true) {
                    isVerified = true
                } else if !isShortAllCapsAcronym(source) {
                    isVerified = containsTerm(source, in: translatedCorpus, caseSensitive: false)
                } else {
                    isVerified = false
                }
            } else {
                isVerified = matchesMappedTarget(
                    trimmedTarget,
                    in: translatedCorpus,
                    normalizedCorpus: normalizedTranslatedCorpus
                )
            }

            let auditEntry = GlossaryTermAuditEntry(
                id: entry.id.uuidString,
                source: source,
                expectedDisplay: expectedDisplay,
                preserveOriginal: preserveOriginal,
                status: isVerified ? .verified : .drifted,
                note: entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            if isVerified {
                verified.append(auditEntry)
            } else {
                drifted.append(auditEntry)
            }
        }

        // Surface drifted entries first so discrepancies are immediately noticeable.
        return TranslationGlossaryFidelityAudit(entries: drifted + verified)
    }

    /// Formats a duration in milliseconds as `420ms` (< 1s) or `1.4s` (>= 1s).
    package static func formatDurationMs(_ ms: Int) -> String {
        let clamped = max(0, ms)
        if clamped < 1000 {
            return "\(clamped)ms"
        }
        return String(format: "%.1fs", Double(clamped) / 1000.0)
    }

    // MARK: - Corpus Builders

    private static func buildSourceCorpus(
        detail: MessageDetail,
        translation: EmailTranslationResult
    ) -> String {
        var parts: [String] = []
        let subject = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !subject.isEmpty {
            parts.append(subject)
        }
        let plain = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty {
            parts.append(plain)
        }
        if let html = detail.sanitizedHtml ?? detail.htmlBody,
           !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let stripped = stripHtml(html)
            if !stripped.isEmpty {
                parts.append(stripped)
            }
        }
        let paragraphOriginals = translation.paragraphs
            .map(\.original)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !paragraphOriginals.isEmpty {
            parts.append(paragraphOriginals.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n")
    }

    private static func buildTranslatedCorpus(from translation: EmailTranslationResult) -> String {
        var parts: [String] = []
        let subject = translation.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !subject.isEmpty {
            parts.append(subject)
        }
        let paragraphTranslations = translation.paragraphs
            .map(\.translated)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if !paragraphTranslations.isEmpty {
            parts.append(paragraphTranslations.joined(separator: "\n"))
        }
        if let translatedHtml = translation.translatedHtml,
           !translatedHtml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let stripped = stripHtml(translatedHtml)
            if !stripped.isEmpty {
                parts.append(stripped)
            }
        }
        return parts.joined(separator: "\n")
    }

    // MARK: - Matching Helpers

    private static func matchesMappedTarget(
        _ target: String,
        in corpus: String,
        normalizedCorpus: String
    ) -> Bool {
        if containsTerm(target, in: corpus, caseSensitive: false) {
            return true
        }
        let normalizedTarget = normalizePunctuationAndSpacing(target)
        if !normalizedTarget.isEmpty,
           containsTerm(normalizedTarget, in: normalizedCorpus, caseSensitive: false) {
            return true
        }
        // Handle dual-form targets such as "服务级别协议 (SLA)" where the model emits
        // "服务级别协议（SLA）" or splits the parenthesized acronym cleanly in prose.
        if let openParen = normalizedTarget.firstIndex(of: "("),
           let closeParen = normalizedTarget.lastIndex(of: ")"),
           openParen < closeParen {
            let primary = normalizedTarget[..<openParen]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let parenthesized = normalizedTarget[normalizedTarget.index(after: openParen)..<closeParen]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if primary.count >= 2 && !parenthesized.isEmpty {
                return containsTerm(primary, in: normalizedCorpus, caseSensitive: false)
                    && containsTerm(parenthesized, in: normalizedCorpus, caseSensitive: false)
            }
        }
        return false
    }

    private static func containsTerm(
        _ term: String,
        in corpus: String,
        caseSensitive: Bool
    ) -> Bool {
        guard !term.isEmpty, !corpus.isEmpty else { return false }
        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        let enforceLeadingBoundary = term.unicodeScalars.first.map(isAsciiWordScalar) ?? false
        let enforceTrailingBoundary = term.unicodeScalars.last.map(isAsciiWordScalar) ?? false

        var searchStart = corpus.startIndex
        while searchStart < corpus.endIndex,
              let range = corpus.range(of: term, options: options, range: searchStart..<corpus.endIndex) {
            let leadingOk: Bool
            if enforceLeadingBoundary, range.lowerBound > corpus.startIndex {
                let prevIndex = corpus.index(before: range.lowerBound)
                let prevScalar = corpus[prevIndex].unicodeScalars.last
                leadingOk = !(prevScalar.map(isAsciiWordScalar) ?? false)
            } else {
                leadingOk = true
            }

            let trailingOk: Bool
            if enforceTrailingBoundary, range.upperBound < corpus.endIndex {
                let nextScalar = corpus[range.upperBound].unicodeScalars.first
                trailingOk = !(nextScalar.map(isAsciiWordScalar) ?? false)
            } else {
                trailingOk = true
            }

            if leadingOk && trailingOk {
                return true
            }
            searchStart = range.upperBound
        }
        return false
    }

    private static func isAsciiWordScalar(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (0x30...0x39).contains(v)
            || (0x41...0x5A).contains(v)
            || (0x61...0x7A).contains(v)
    }

    private static func isShortAllCapsAcronym(_ term: String) -> Bool {
        let scalars = term.unicodeScalars
        guard !scalars.isEmpty, scalars.count <= 5 else { return false }
        var hasUppercase = false
        for scalar in scalars {
            let v = scalar.value
            if (0x41...0x5A).contains(v) {
                hasUppercase = true
            } else if (0x30...0x39).contains(v) {
                continue
            } else {
                return false
            }
        }
        return hasUppercase
    }

    private static func normalizePunctuationAndSpacing(_ text: String) -> String {
        var out = text
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        out = out.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripHtml(_ html: String) -> String {
        var result = html
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let patterns: [(String, String)] = [
            ("(?is)<script[^>]*>.*?</script>", " "),
            ("(?is)<style[^>]*>.*?</style>", " "),
            ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</(p|div|li|tr|h[1-6]|blockquote)>", "\n"),
            ("<[^>]+>", " "),
        ]
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(
                    in: result,
                    range: range,
                    withTemplate: replacement
                )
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
