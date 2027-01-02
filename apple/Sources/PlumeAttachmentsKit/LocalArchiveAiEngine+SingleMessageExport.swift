import Foundation
import PlumeModels

/// Output format for exporting a single archived email's bilingual translation from `LocalArchiveAiDrawerView`.
public enum LocalArchiveSingleExportFormat: String, Sendable, CaseIterable, Identifiable {
    case markdown
    case plainText

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .plainText: "txt"
        }
    }
}

extension LocalArchiveAiEngine {
    /// Builds a sanitized, collision-safe filename for exporting a single archived message translation.
    public static func suggestedSingleMessageExportFilename(
        message: LocalArchiveMessage,
        targetLanguage: TranslationTargetLanguage,
        format: LocalArchiveSingleExportFormat
    ) -> String {
        let rawSubject = message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackStem = "archive-message-\(message.index + 1)"
        let safeStem: String
        if rawSubject.isEmpty {
            safeStem = fallbackStem
        } else {
            let cleaned = rawSubject
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: "\\", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let sanitized = LocalArchiveParser.sanitizeFilename(cleaned)
            let candidate = (sanitized == "attachment.bin" || sanitized.isEmpty) ? fallbackStem : sanitized
            safeStem = String(candidate.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let rawFilename = "\(safeStem.isEmpty ? fallbackStem : safeStem)-\(targetLanguage.rawValue).\(format.fileExtension)"
        return LocalArchiveParser.sanitizeFilename(rawFilename)
    }

    /// Formats a single archived message and its AI translation as Markdown (`.md`) or Plain Text (`.txt`)
    /// honoring the user's active reading `layout` (`.bilingual` vs `.translatedOnly`).
    public static func formatSingleMessageExport(
        message: LocalArchiveMessage,
        translation: LocalArchiveMessageAiTranslation,
        layout: LocalArchiveTranslationLayout,
        format: LocalArchiveSingleExportFormat,
        localeCode: String
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let l = { (key: String) in LocalArchiveAiL10n.string(key, localeCode: localeCode) }
        let originalSubject = message.displaySubject(localeCode: localeCode)
        let translatedSubject = translation.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let fromText = message.displaySender(localeCode: localeCode)
        let toText = message.to.trimmingCharacters(in: .whitespacesAndNewlines)
        let ccText = message.cc.trimmingCharacters(in: .whitespacesAndNewlines)
        let dateText = message.dateRaw.trimmingCharacters(in: .whitespacesAndNewlines)

        let subjectLabel = isZh ? "主题" : "Subject"
        let fromLabel = isZh ? "发件人" : "From"
        let toLabel = isZh ? "收件人" : "To"
        let ccLabel = isZh ? "抄送" : "Cc"
        let dateLabel = isZh ? "日期" : "Date"
        let bodyHeading = isZh ? "邮件正文" : "Message Body"

        switch format {
        case .markdown:
            let title = translatedSubject.isEmpty ? originalSubject : translatedSubject
            var lines: [String] = [
                "# \(title)",
                "",
                "- **\(subjectLabel)**: \(originalSubject)",
            ]
            if !translatedSubject.isEmpty {
                lines.append("- **\(l("local_archive_ai.drawer.subject_label"))**: \(translatedSubject)")
            }
            lines.append("- **\(fromLabel)**: \(fromText)")
            if !toText.isEmpty { lines.append("- **\(toLabel)**: \(toText)") }
            if !ccText.isEmpty { lines.append("- **\(ccLabel)**: \(ccText)") }
            if !dateText.isEmpty { lines.append("- **\(dateLabel)**: \(dateText)") }
            lines.append("- **\(l("local_archive_ai.md.language"))**: \(translation.targetLanguage.nativeName)")

            if !translation.briefBullets.isEmpty {
                lines.append(contentsOf: ["", "## \(l("local_archive_ai.drawer.brief_heading"))", ""])
                for bullet in translation.briefBullets {
                    lines.append("- \(bullet)")
                }
            }

            if !translation.keyFacts.isEmpty {
                lines.append("")
                for fact in translation.keyFacts {
                    lines.append("- **[\(l(fact.kind.l10nKey))] \(fact.label)**: `\(fact.value)`")
                }
            }

            lines.append(contentsOf: ["", "## \(bodyHeading)", ""])
            for pair in translation.paragraphs {
                switch layout {
                case .bilingual:
                    lines.append("> \(pair.sourceText.replacingOccurrences(of: "\n", with: "\n> "))")
                    lines.append("")
                    lines.append(pair.translatedText)
                    lines.append("")
                case .translatedOnly:
                    lines.append(pair.translatedText)
                    lines.append("")
                }
            }
            return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"

        case .plainText:
            var lines: [String] = [
                "\(subjectLabel): \(originalSubject)",
            ]
            if !translatedSubject.isEmpty {
                lines.append("\(l("local_archive_ai.drawer.subject_label")): \(translatedSubject)")
            }
            lines.append("\(fromLabel): \(fromText)")
            if !toText.isEmpty { lines.append("\(toLabel): \(toText)") }
            if !ccText.isEmpty { lines.append("\(ccLabel): \(ccText)") }
            if !dateText.isEmpty { lines.append("\(dateLabel): \(dateText)") }
            lines.append("\(l("local_archive_ai.md.language")): \(translation.targetLanguage.nativeName)")

            if !translation.briefBullets.isEmpty {
                lines.append(contentsOf: ["", "=== \(l("local_archive_ai.drawer.brief_heading")) ==="])
                for bullet in translation.briefBullets {
                    lines.append("• \(bullet)")
                }
            }

            if !translation.keyFacts.isEmpty {
                lines.append("")
                for fact in translation.keyFacts {
                    lines.append("- [\(l(fact.kind.l10nKey))] \(fact.label): \(fact.value)")
                }
            }

            lines.append(contentsOf: ["", "=== \(bodyHeading) ===", ""])
            for (idx, pair) in translation.paragraphs.enumerated() {
                switch layout {
                case .bilingual:
                    if idx > 0 { lines.append("---") }
                    lines.append("[\(l("local_archive_ai.drawer.source_label"))]")
                    lines.append(pair.sourceText)
                    lines.append("")
                    lines.append("[\(l("local_archive_ai.drawer.translated_label"))]")
                    lines.append(pair.translatedText)
                    lines.append("")
                case .translatedOnly:
                    lines.append(pair.translatedText)
                    lines.append("")
                }
            }
            return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        }
    }
}
