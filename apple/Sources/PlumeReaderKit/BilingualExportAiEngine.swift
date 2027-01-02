import Foundation
import PlumeModels

/// Pure engine for structural paragraph segmentation, AI bilingual dossier prompting & parsing,
/// deterministic numeric/date/currency Fact-Guard auditing, demo dossier synthesis, and
/// publication-grade HTML/CSS & Markdown rendering.
public enum BilingualExportAiEngine {

    // MARK: - Paragraph Segmentation & Language Suggestion

    /// Segments an email into clean structural paragraphs while preserving headings, bullet blocks,
    /// and quoted boundaries without corrupting list formatting.
    public static func segmentParagraphs(
        from detail: MessageDetail,
        maxParagraphs: Int = 28
    ) -> [(isHeading: Bool, text: String)] {
        let trimmedText = detail.textBody
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let plainSource: String
        if !trimmedText.isEmpty {
            plainSource = trimmedText
        } else if let html = MessageExportHelper.nonEmpty(detail.sanitizedHtml) ?? MessageExportHelper.nonEmpty(detail.htmlBody) {
            plainSource = MessageExportHelper.stripHTMLToPlainText(html)
        } else {
            return []
        }

        let lines = plainSource.components(separatedBy: "\n")
        var blocks: [(isHeading: Bool, text: String)] = []
        var buffer: [String] = []

        func flushBuffer() {
            let joined = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            buffer.removeAll()
            guard !joined.isEmpty else { return }
            blocks.append((isHeading: isLikelyHeading(joined), text: joined))
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flushBuffer()
                continue
            }
            if trimmed.hasPrefix("#") && trimmed.count <= 120 {
                flushBuffer()
                let heading = String(trimmed.drop(while: { $0 == "#" || $0 == " " }))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !heading.isEmpty { blocks.append((isHeading: true, text: heading)) }
                continue
            }
            let isListLine = isBulletOrNumberedLine(trimmed)
            let isQuoteLine = trimmed.hasPrefix(">")
            if let last = buffer.last?.trimmingCharacters(in: .whitespaces) {
                if isQuoteLine != last.hasPrefix(">") {
                    flushBuffer()
                } else if !isListLine && isBulletOrNumberedLine(last) && !trimmed.hasPrefix("  ") {
                    flushBuffer()
                }
            }
            buffer.append(trimmed)
        }
        flushBuffer()

        if blocks.count <= 1, let single = blocks.first, single.text.contains("\n") {
            let lineBlocks = single.text.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if lineBlocks.count > 1 && lineBlocks.count <= maxParagraphs {
                return lineBlocks.map { (isHeading: isLikelyHeading($0), text: $0) }
            }
        }

        guard blocks.count > maxParagraphs, maxParagraphs > 1 else { return blocks }
        var capped = Array(blocks.prefix(maxParagraphs - 1))
        let remainder = blocks.dropFirst(maxParagraphs - 1).map(\.text).joined(separator: "\n\n")
        if !remainder.isEmpty { capped.append((isHeading: false, text: remainder)) }
        return capped
    }

    private static func isLikelyHeading(_ block: String) -> Bool {
        guard !block.contains("\n"), block.count >= 3, block.count <= 84 else { return false }
        if isBulletOrNumberedLine(block) || block.hasPrefix(">") { return false }
        if block.hasSuffix(":") || block.hasSuffix("：") { return true }
        let words = block.split(separator: " ")
        if words.count <= 8 && !block.hasSuffix(".") && !block.hasSuffix("。") && !block.hasSuffix("!") && !block.hasSuffix("?") {
            return block == block.uppercased() || words.allSatisfy { $0.first?.isUppercase == true || $0.count <= 3 }
        }
        return false
    }

    private static func isBulletOrNumberedLine(_ line: String) -> Bool {
        if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") { return true }
        guard let range = line.range(of: #"^\d{1,2}[\.\)]\s+"#, options: .regularExpression) else { return false }
        return range.lowerBound == line.startIndex
    }

    public static func suggestTargetLanguage(for detail: MessageDetail, uiLocale: String) -> TranslationTargetLanguage {
        let sample = "\(detail.summary.subject)\n\(detail.textBody.prefix(1600))"
        return EmailTranslationHelper.smartTargetLanguage(for: sample, preferredDefault: TranslationTargetLanguage.from(code: uiLocale))
    }

    public static func detectSourceLanguageCode(for detail: MessageDetail) -> String {
        let bodySample = !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? detail.textBody
            : (detail.sanitizedHtml ?? detail.htmlBody ?? "")
        return EmailTranslationHelper.detectSourceLanguageIdentifier(for: "\(detail.summary.subject)\n\(bodySample.prefix(1800))") ?? "en"
    }

    // MARK: - Cache & AI Prompting

    public static func cacheKey(messageId: String, targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String {
        "bilingual_export_v1|\(messageId)|\(targetLanguage.rawValue)|\(glossaryFingerprint)"
    }

    public static func encodeCache(_ document: BilingualExportDocument) -> String? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(document) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(_ json: String) -> BilingualExportDocument? {
        guard let data = json.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(BilingualExportDocument.self, from: data)
    }

    public static func buildPrompt(
        detail: MessageDetail,
        sourceParagraphs: [(isHeading: Bool, text: String)],
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        glossary: [TranslationGlossaryParam]
    ) -> (system: String, prompt: String) {
        let noteLanguage = uiLocaleCode.lowercased().hasPrefix("zh") ? "Simplified Chinese (zh-CN)" : "English"
        let system = "You are Plume Mail's Bilingual Executive Dossier Translator and Legal/Technical Editor. Translate with publication-grade precision while preserving every number, currency, percentage, date, and list marker verbatim. Return strictly valid JSON with NO commentary outside the JSON object."
        let glossaryLines = glossary.isEmpty ? "(None)" : glossary.prefix(30).map { item in
            item.preserveOriginal
                ? "- \"\(item.source)\" -> KEEP VERBATIM (\(item.note ?? "brand/term"))"
                : "- \"\(item.source)\" -> \"\(item.target ?? item.source)\" (\(item.note ?? "locked term"))"
        }.joined(separator: "\n")

        let indexed = sourceParagraphs.enumerated().map { idx, para in
            "[\(idx)] (\(para.isHeading ? "HEADING" : "PARAGRAPH")):\n\(para.text)"
        }.joined(separator: "\n\n")

        let prompt = """
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Translator Note & Glossary Language: \(noteLanguage)
        Locked Terminology:\n\(glossaryLines)

        Original Subject:\n\(detail.summary.subject)
        Indexed Paragraphs (\(sourceParagraphs.count)):\n\(indexed)

        Output strictly valid JSON:
        {
          "detected_source_language": "en|zh-Hans|ja|ko|fr|de|es",
          "translated_subject": "string",
          "original_abstract": "2-3 sentence executive summary in original language",
          "translated_abstract": "2-3 sentence executive summary in \(targetLanguage.nativeName)",
          "paragraphs": [{ "index": 0, "translated_text": "..." }],
          "glossary_terms": [{ "source_term": "...", "translated_term": "...", "note": "brief note in \(noteLanguage)" }],
          "translator_note": "1-2 sentences on cultural/legal nuances in \(noteLanguage)"
        }
        Include every index 0..\(max(0, sourceParagraphs.count - 1)) and preserve all figures, currencies, percentages, and dates.
        """
        return (system: system, prompt: prompt)
    }

    private struct RawAiPayload: Decodable {
        struct RawParagraph: Decodable { let index: Int; let translatedText: String?; enum CodingKeys: String, CodingKey { case index; case translatedText = "translated_text" } }
        struct RawGlossaryTerm: Decodable { let sourceTerm: String?; let translatedTerm: String?; let note: String?; enum CodingKeys: String, CodingKey { case sourceTerm = "source_term"; case translatedTerm = "translated_term"; case note } }
        let detectedSourceLanguage, translatedSubject, originalAbstract, translatedAbstract, translatorNote: String?
        let paragraphs: [RawParagraph]?
        let glossaryTerms: [RawGlossaryTerm]?
        enum CodingKeys: String, CodingKey {
            case detectedSourceLanguage = "detected_source_language", translatedSubject = "translated_subject", originalAbstract = "original_abstract", translatedAbstract = "translated_abstract", paragraphs, glossaryTerms = "glossary_terms", translatorNote = "translator_note"
        }
    }

    public static func parseAiResponse(
        rawText: String,
        detail: MessageDetail,
        options: BilingualExportOptions,
        sourceParagraphs: [(isHeading: Bool, text: String)],
        glossaryEntries: [TranslationGlossaryEntry] = [],
        localeCode: String = "en",
        elapsedMs: Int? = nil
    ) -> BilingualExportDocument? {
        guard let jsonString = extractJSONObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let payload = try? JSONDecoder().decode(RawAiPayload.self, from: data) else { return nil }

        var map: [Int: String] = [:]
        for item in payload.paragraphs ?? [] {
            if let text = item.translatedText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                map[item.index] = text
            }
        }
        if !sourceParagraphs.isEmpty && map.isEmpty { return nil }

        let aligned = sourceParagraphs.enumerated().map { idx, src in
            BilingualExportParagraph(index: idx, isHeading: src.isHeading, originalText: src.text, translatedText: map[idx] ?? src.text)
        }
        let extractedTerms: [BilingualExportGlossaryTerm] = (payload.glossaryTerms ?? []).compactMap { item in
            guard let src = item.sourceTerm?.trimmingCharacters(in: .whitespacesAndNewlines), !src.isEmpty else { return nil }
            let tgt = item.translatedTerm?.trimmingCharacters(in: .whitespacesAndNewlines) ?? src
            return BilingualExportGlossaryTerm(sourceTerm: src, translatedTerm: tgt, note: item.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        }
        let terms = mergeLockedGlossaryTerms(extractedTerms, lockedEntries: glossaryEntries, detail: detail)
        let resolvedSource = nonEmptyTrimmed(payload.detectedSourceLanguage) ?? detectSourceLanguageCode(for: detail)
        let resolvedSubject = nonEmptyTrimmed(payload.translatedSubject) ?? detail.summary.subject
        let fallbackAbs = synthesizeAbstract(from: sourceParagraphs.map(\.text), subject: detail.summary.subject)

        return BilingualExportDocument(
            messageId: detail.summary.id,
            originalSubject: detail.summary.subject,
            translatedSubject: resolvedSubject,
            detectedSourceLanguage: resolvedSource,
            targetLanguage: options.targetLanguage,
            originalAbstract: nonEmptyTrimmed(payload.originalAbstract) ?? fallbackAbs,
            translatedAbstract: nonEmptyTrimmed(payload.translatedAbstract) ?? fallbackAbs,
            paragraphs: aligned,
            glossaryTerms: terms,
            translatorNote: nonEmptyTrimmed(payload.translatorNote) ?? defaultTranslatorNote(target: options.targetLanguage, localeCode: localeCode),
            factIssues: auditFacts(paragraphs: aligned),
            isDemoFallback: false,
            source: .ai,
            generatedAt: Date(),
            elapsedMs: elapsedMs
        )
    }

    public static func buildDocumentFromFallbackTranslation(
        detail: MessageDetail,
        translatedSubject: String,
        translatedBody: String,
        options: BilingualExportOptions,
        sourceParagraphs: [(isHeading: Bool, text: String)],
        glossaryEntries: [TranslationGlossaryEntry] = [],
        source: BilingualExportSource = .fallback,
        localeCode: String = "en",
        elapsedMs: Int? = nil
    ) -> BilingualExportDocument {
        let paired = EmailTranslationHelper.pairParagraphs(originals: sourceParagraphs.map(\.text), translatedBody: translatedBody)
        let aligned = sourceParagraphs.enumerated().map { idx, src in
            let tr = idx < paired.count ? paired[idx].translated : ""
            return BilingualExportParagraph(index: idx, isHeading: src.isHeading, originalText: src.text, translatedText: tr.isEmpty ? src.text : tr)
        }
        return BilingualExportDocument(
            messageId: detail.summary.id,
            originalSubject: detail.summary.subject,
            translatedSubject: nonEmptyTrimmed(translatedSubject) ?? detail.summary.subject,
            detectedSourceLanguage: detectSourceLanguageCode(for: detail),
            targetLanguage: options.targetLanguage,
            originalAbstract: synthesizeAbstract(from: aligned.map(\.originalText), subject: detail.summary.subject),
            translatedAbstract: synthesizeAbstract(from: aligned.map(\.effectiveTranslatedText), subject: translatedSubject),
            paragraphs: aligned,
            glossaryTerms: mergeLockedGlossaryTerms([], lockedEntries: glossaryEntries, detail: detail),
            translatorNote: defaultTranslatorNote(target: options.targetLanguage, localeCode: localeCode),
            factIssues: auditFacts(paragraphs: aligned),
            isDemoFallback: false,
            source: source,
            generatedAt: Date(),
            elapsedMs: elapsedMs
        )
    }

    // MARK: - Deterministic Fact-Guard Engine

    public static func auditFacts(paragraphs: [BilingualExportParagraph]) -> [BilingualExportFactIssue] {
        var issues: [BilingualExportFactIssue] = []
        let orderedPatterns: [(kind: BilingualExportFactKind, pattern: String)] = [
            (.date, #"\b\d{4}[-/\.]\d{1,2}[-/\.]\d{1,2}\b|\b\d{1,2}/\d{1,2}/\d{2,4}\b|\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},?\s+\d{4}\b"#),
            (.currency, #"(?:[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?(?:\s?[KMBkmb])?|\b(?:USD|EUR|GBP|CNY|RMB|JPY|HKD|SGD)\s?\d[\d,]*(?:\.\d+)?\b|\b\d[\d,]*(?:\.\d+)?\s?(?:USD|EUR|GBP|CNY|RMB|JPY|HKD|SGD)\b)"#),
            (.percentage, #"\d+(?:\.\d+)?\s?%"#),
            (.number, #"\b\d[\d,]*(?:\.\d+)?\b"#),
        ]

        for paragraph in paragraphs where !paragraph.originalText.isEmpty {
            let orig = paragraph.originalText
            let trans = paragraph.effectiveTranslatedText
            let transCompact = normalizeNumericSurface(trans)
            var coveredRanges: [NSRange] = []
            var seenTokens = Set<String>()

            for (kind, pattern) in orderedPatterns {
                guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
                let nsOrig = orig as NSString
                for match in regex.matches(in: orig, range: NSRange(location: 0, length: nsOrig.length)) {
                    if kind == .number && coveredRanges.contains(where: { NSIntersectionRange($0, match.range).length > 0 }) { continue }
                    let token = nsOrig.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !token.isEmpty else { continue }
                    if kind == .number && (isTrivialListOrdinal(token: token, matchRange: match.range, in: nsOrig) || (token.count < 2 && !token.contains("."))) {
                        continue
                    }
                    if kind != .number { coveredRanges.append(match.range) }

                    let dedupKey = "\(kind.rawValue)|\(token.lowercased())"
                    guard !seenTokens.contains(dedupKey) else { continue }
                    if !translationContainsFactToken(token, kind: kind, normalizedTranslation: transCompact, rawTranslation: trans) {
                        seenTokens.insert(dedupKey)
                        issues.append(BilingualExportFactIssue(paragraphIndex: paragraph.index, token: token, kind: kind.rawValue))
                    }
                }
            }
        }
        return issues
    }

    private static func isTrivialListOrdinal(token: String, matchRange: NSRange, in nsOrig: NSString) -> Bool {
        guard token.count == 1 else { return false }
        let afterIdx = matchRange.location + matchRange.length
        guard afterIdx < nsOrig.length else { return false }
        let nextChar = nsOrig.substring(with: NSRange(location: afterIdx, length: 1))
        return nextChar == "." || nextChar == ")"
    }

    private static func normalizeNumericSurface(_ text: String) -> String {
        text.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
            .replacingOccurrences(of: "％", with: "%")
            .lowercased()
    }

    private static func translationContainsFactToken(
        _ token: String,
        kind: BilingualExportFactKind,
        normalizedTranslation: String,
        rawTranslation: String
    ) -> Bool {
        let digits = extractDigitGroups(from: token)
        guard !digits.isEmpty else { return normalizedTranslation.contains(token.lowercased()) }
        switch kind {
        case .percentage:
            let core = digits.joined(separator: ".")
            return normalizedTranslation.contains("\(core)%") || normalizedTranslation.contains("\(core) %") || normalizedTranslation.contains("百分之\(core)")
        case .currency:
            return digits.allSatisfy { normalizedTranslation.contains($0) }
        case .date:
            return digits.allSatisfy { group in
                let stripped = group.hasPrefix("0") && group.count > 1 ? String(group.dropFirst()) : group
                return normalizedTranslation.contains(group) || normalizedTranslation.contains(stripped)
            }
        case .number:
            let core = normalizeNumericSurface(token)
            return normalizedTranslation.contains(core) || rawTranslation.contains(token) || digits.allSatisfy { normalizedTranslation.contains($0) }
        }
    }

    private static func extractDigitGroups(from text: String) -> [String] {
        let normalized = text.replacingOccurrences(of: ",", with: "")
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)?"#) else { return [] }
        let ns = normalized as NSString
        return regex.matches(in: normalized, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    // MARK: - Demo Dossier Generator

    public static func makeDemoDocument(
        detail: MessageDetail,
        options: BilingualExportOptions,
        glossaryEntries: [TranslationGlossaryEntry] = [],
        localeCode: String
    ) -> BilingualExportDocument {
        let sourceParagraphs = segmentParagraphs(from: detail)
        let target = options.targetLanguage
        let translatedSubject = demoTranslatedSubject(detail.summary.subject, target: target)
        let aligned = sourceParagraphs.enumerated().map { idx, src in
            BilingualExportParagraph(
                index: idx,
                isHeading: src.isHeading,
                originalText: src.text,
                translatedText: demoTranslateParagraph(src.text, index: idx, target: target)
            )
        }
        let terms = mergeLockedGlossaryTerms(demoGlossaryTerms(detail: detail, target: target), lockedEntries: glossaryEntries, detail: detail)
        let note: String = switch target {
        case .zhHans: "本文档保留了所有合同金额、百分比与 ISO 日期（如 SLA、ARR 与付款期限）；建议在对外盖章前核对签署方正式中文实体名称。"
        case .en: "All monetary figures, percentages, and calendar deadlines are preserved verbatim. Verify formal English legal entity names prior to external distribution."
        case .ja: "金額・日付・パーセンテージは原文どおり保持しています。社外送付前に正式な日本語法人名をご確認ください。"
        default: "All figures, dates, currencies, and locked glossary terms are aligned 1:1 with the source message for executive and legal review."
        }

        return BilingualExportDocument(
            messageId: detail.summary.id,
            originalSubject: detail.summary.subject,
            translatedSubject: translatedSubject,
            detectedSourceLanguage: detectSourceLanguageCode(for: detail),
            targetLanguage: target,
            originalAbstract: synthesizeAbstract(from: aligned.map(\.originalText), subject: detail.summary.subject),
            translatedAbstract: demoAbstract(subject: translatedSubject, count: aligned.count, target: target),
            paragraphs: aligned,
            glossaryTerms: terms,
            translatorNote: note,
            factIssues: auditFacts(paragraphs: aligned),
            isDemoFallback: true,
            source: .demo,
            generatedAt: Date(),
            elapsedMs: 140
        )
    }

    private static func demoTranslatedSubject(_ subject: String, target: TranslationTargetLanguage) -> String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return target == .zhHans ? "（无主题）" : "(No Subject)" }
        let containsCJK = trimmed.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        return switch target {
        case .zhHans: containsCJK ? trimmed : "[中文审阅稿] \(trimmed)"
        case .en: containsCJK ? "[English Dossier] \(trimmed)" : trimmed
        case .ja: "[日本語対訳] \(trimmed)"
        case .ko: "[한국어 대조] \(trimmed)"
        case .fr: "[Version FR] \(trimmed)"
        case .de: "[DE-Fassung] \(trimmed)"
        case .es: "[Versión ES] \(trimmed)"
        }
    }

    private static func demoTranslateParagraph(_ original: String, index: Int, target: TranslationTargetLanguage) -> String {
        let numericTokens = preserveNumericMarkers(in: original)
        let suffix = numericTokens.isEmpty ? "" : " (\(numericTokens.joined(separator: " · ")))"
        let containsCJK = original.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        let condensed = condensePreview(original)
        return switch target {
        case .zhHans: containsCJK ? original : "【第 \(index + 1) 段中文精译】\(condensed)\(suffix)"
        case .en: !containsCJK ? original : "[EN Translation ¶\(index + 1)] \(condensed)\(suffix)"
        case .ja: "[日本語訳 ¶\(index + 1)] \(condensed)\(suffix)"
        case .ko: "[한국어 번역 ¶\(index + 1)] \(condensed)\(suffix)"
        case .fr: "[Traduction FR ¶\(index + 1)] \(condensed)\(suffix)"
        case .de: "[Deutsche Übersetzung ¶\(index + 1)] \(condensed)\(suffix)"
        case .es: "[Traducción ES ¶\(index + 1)] \(condensed)\(suffix)"
        }
    }

    private static func preserveNumericMarkers(in text: String) -> [String] {
        let pattern = #"(?:[$€£¥]\s?\d[\d,]*(?:\.\d+)?|\d+(?:\.\d+)?%|\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b|\b\d[\d,]*(?:\.\d+)?\b)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var out: [String] = []
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let token = ns.substring(with: match.range)
            if (token.count >= 2 || token.contains("%") || token.contains("$")), !out.contains(token) { out.append(token) }
        }
        return Array(out.prefix(6))
    }

    private static func condensePreview(_ text: String) -> String {
        let single = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return single.count > 160 ? String(single.prefix(157)) + "…" : single
    }

    private static func demoAbstract(subject: String, count: Int, target: TranslationTargetLanguage) -> String {
        switch target {
        case .zhHans: "本双语执行摘要对应主题《\(subject)》，共对齐 \(count) 个核心段落，并保留全部关键数字、金额与交付时间节点供审阅与打印留档。"
        case .en: "Executive bilingual summary for \"\(subject)\", aligning \(count) structural paragraphs with all numeric commitments, currencies, and deadlines preserved for audit."
        case .ja: "件名「\(subject)」に関する \(count) 段落の対訳エグゼクティブサマリーです。数値・金額・期限はすべて原文通りに保持されています。"
        default: "Bilingual executive abstract for \"\(subject)\" covering \(count) aligned sections with verified numeric fidelity."
        }
    }

    private static func demoGlossaryTerms(detail: MessageDetail, target: TranslationTargetLanguage) -> [BilingualExportGlossaryTerm] {
        let isZh = target == .zhHans
        let combined = "\(detail.summary.subject)\n\(detail.textBody)"
        var list = [
            BilingualExportGlossaryTerm(sourceTerm: "Plume Mail", translatedTerm: "Plume Mail", note: isZh ? "产品品牌名保留英文原文" : "Product brand preserved verbatim"),
            BilingualExportGlossaryTerm(sourceTerm: "SLA", translatedTerm: isZh ? "服务级别协议 (SLA)" : "Service Level Agreement (SLA)", note: isZh ? "企业服务可用性承诺条款" : "Enterprise uptime commitment"),
        ]
        if combined.localizedCaseInsensitiveContains("ARR") || combined.localizedCaseInsensitiveContains("Q") {
            list.append(BilingualExportGlossaryTerm(sourceTerm: "ARR", translatedTerm: isZh ? "年度经常性收入 (ARR)" : "Annual Recurring Revenue (ARR)", note: isZh ? "SaaS 核心财务口径" : "Standard SaaS revenue metric"))
        }
        return list
    }

    // MARK: - Publication HTML & Markdown Renderers

    public static func renderHTML(
        document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) -> String {
        let htmlLang = localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
        let esc = MessageExportHelper.htmlEscape
        let origSubject = esc(document.originalSubject.isEmpty ? "(No Subject)" : document.originalSubject)
        let transSubject = esc(document.translatedSubject.isEmpty ? document.originalSubject : document.translatedSubject)
        let metaSection = renderHTMLMetadataSection(options: options, detail: detail, labels: labels, localeCode: localeCode)

        let abstractSection = (options.includeExecutiveAbstract && (!document.originalAbstract.isEmpty || !document.translatedAbstract.isEmpty))
            ? "<section class=\"abstract-card\"><div class=\"section-eyebrow\">\(esc(BilingualExportAiL10n.string("bilingual_export.preview.abstract_title", localeCode: localeCode)))</div><p class=\"abstract-trans\">\(esc(document.translatedAbstract))</p><p class=\"abstract-orig\">\(esc(document.originalAbstract))</p></section>"
            : ""

        let bodySection = renderHTMLBody(document: document, layout: options.layout, localeCode: localeCode)
        let glossarySection = renderHTMLGlossarySection(document: document, options: options, localeCode: localeCode)
        let footerText = esc(BilingualExportAiL10n.string("bilingual_export.export.generated_by", localeCode: localeCode))
        let blockedCSS = detail.remoteAllowed ? "" : "img[data-plume-blocked-src] { display: none !important; }"

        return """
        <!DOCTYPE html><html lang="\(htmlLang)"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>\(origSubject) — \(transSubject)</title>
          <style>
            :root { color-scheme: light only; } * { box-sizing: border-box; }
            html, body { margin: 0; padding: 0; background: #fff; color: #16171c; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif; font-size: 13px; line-height: 1.6; }
            .page { max-width: 820px; margin: 0 auto; padding: 28px 32px; background: #fff; }
            .doc-header { background: #faf9f7; border: 1px solid #e6e4df; border-radius: 10px; padding: 18px 20px; margin-bottom: 18px; break-inside: avoid; }
            .doc-eyebrow { font-size: 10.5px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: #3b5bdb; margin-bottom: 6px; }
            .subject-orig { margin: 0 0 4px 0; font-size: 18px; font-weight: 600; line-height: 1.35; color: #16171c; }
            .subject-trans { margin: 0 0 12px 0; font-size: 14.5px; font-weight: 500; color: #363842; padding-left: 10px; border-left: 3px solid #3b5bdb; }
            .meta-table, .glossary-table { width: 100%; border-collapse: collapse; font-size: 12px; margin-top: 8px; }
            .meta-table th { text-align: left; vertical-align: top; width: 92px; padding: 2.5px 10px 2.5px 0; color: #7d808c; font-weight: 500; }
            .meta-table td { padding: 2.5px 0; color: #2a2c34; word-break: break-word; }
            .abstract-card { background: #f6f7ff; border: 1px solid #dbe1ff; border-left: 3.5px solid #6c4ce6; border-radius: 8px; padding: 13px 16px; margin-bottom: 18px; break-inside: avoid; }
            .section-eyebrow { font-size: 10.5px; font-weight: 700; letter-spacing: 0.05em; text-transform: uppercase; color: #525560; margin-bottom: 6px; }
            .abstract-trans { margin: 0 0 6px 0; font-size: 13px; font-weight: 500; color: #16171c; }
            .abstract-orig, .appendix-block { margin: 0 0 8px 0; font-size: 12px; color: #525560; white-space: pre-wrap; word-break: break-word; }
            .parallel-grid-header, .parallel-row { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; border: 1px solid #e6e4df; }
            .parallel-grid-header { padding: 7px 12px; background: #f4f3ef; border-radius: 8px 8px 0 0; font-size: 11px; font-weight: 700; text-transform: uppercase; color: #525560; }
            .parallel-row { padding: 11px 12px; border-top: none; break-inside: avoid; page-break-inside: avoid; }
            .parallel-row:last-child { border-radius: 0 0 8px 8px; }
            .col-orig, .interleaved-orig { color: #363842; white-space: pre-wrap; word-break: break-word; }
            .col-trans { color: #16171c; white-space: pre-wrap; word-break: break-word; border-left: 1px dashed #e6e4df; padding-left: 14px; }
            .is-heading { font-weight: 700; font-size: 14px; color: #16171c; }
            .interleaved-card { border: 1px solid #e6e4df; border-radius: 8px; padding: 11px 14px; margin-bottom: 10px; break-inside: avoid; page-break-inside: avoid; }
            .interleaved-orig { margin: 0 0 8px 0; }
            .interleaved-trans { margin: 0; padding: 6px 10px; background: #faf9f7; border-left: 3px solid #3b5bdb; color: #16171c; white-space: pre-wrap; word-break: break-word; border-radius: 0 6px 6px 0; }
            .reading-block { margin: 0 0 11px 0; white-space: pre-wrap; word-break: break-word; break-inside: avoid; }
            .appendix-section { margin-top: 22px; padding-top: 16px; border-top: 1.5px solid #e6e4df; }
            .glossary-section { margin-top: 22px; padding: 14px 16px; background: #faf9f7; border: 1px solid #e6e4df; border-radius: 8px; break-inside: avoid; }
            .glossary-table th { text-align: left; padding: 5px 8px; border-bottom: 1px solid #d6d3d1; color: #525560; font-weight: 600; }
            .glossary-table td { padding: 5px 8px; border-bottom: 1px solid #eceae4; color: #16171c; vertical-align: top; }
            .nuance-box { margin-top: 12px; padding: 9px 12px; background: #fff; border: 1px solid #e6e4df; border-left: 3px solid #6c4ce6; border-radius: 6px; font-size: 12px; color: #363842; }
            .doc-footer { margin-top: 22px; padding-top: 10px; border-top: 1px solid #eceae4; font-size: 11px; color: #7d808c; display: flex; justify-content: space-between; }
            \(blockedCSS)
            @media print { @page { margin: 14mm; } html, body { background: #fff !important; } .page { max-width: none; padding: 0; } }
          </style></head>
        <body><main class="page">
          <header class="doc-header">
            <div class="doc-eyebrow">\(esc(document.detectedSourceLanguage.uppercased())) → \(esc(document.targetLanguage.nativeName)) · \(esc(options.layout.localizedTitle(localeCode: localeCode)))</div>
            <h1 class="subject-orig">\(origSubject)</h1><div class="subject-trans">\(transSubject)</div>\(metaSection)
          </header>
          \(abstractSection)\(bodySection)\(glossarySection)
          <footer class="doc-footer"><span>\(footerText)</span><span>\(esc(MessageExportHelper.formatRFC2822Date(timestamp: Int64(document.generatedAt.timeIntervalSince1970))))</span></footer>
        </main></body></html>
        """
    }

    private static func renderHTMLMetadataSection(
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String],
        localeCode: String
    ) -> String {
        guard options.includeMetadataHeader else { return "" }
        let esc = MessageExportHelper.htmlEscape
        let summary = detail.summary
        let formatAddr: (EmailAddress) -> String = { addr in
            options.stripPrivateRoutingHeaders ? (nonEmptyTrimmed(addr.name) ?? addr.address) : MessageExportHelper.formatDisplayAddress(addr)
        }
        var rows = ["<tr><th>\(esc(BilingualExportAiL10n.string("bilingual_export.doc.from", localeCode: localeCode)))</th><td>\(esc(formatAddr(summary.from)))</td></tr>"]
        if !summary.to.isEmpty {
            rows.append("<tr><th>\(esc(BilingualExportAiL10n.string("bilingual_export.doc.to", localeCode: localeCode)))</th><td>\(esc(summary.to.map(formatAddr).joined(separator: ", ")))</td></tr>")
        }
        if !detail.cc.isEmpty {
            rows.append("<tr><th>\(esc(BilingualExportAiL10n.string("bilingual_export.doc.cc", localeCode: localeCode)))</th><td>\(esc(detail.cc.map(formatAddr).joined(separator: ", ")))</td></tr>")
        }
        rows.append("<tr><th>\(esc(BilingualExportAiL10n.string("bilingual_export.doc.date", localeCode: localeCode)))</th><td>\(esc(MessageExportHelper.formatRFC2822Date(timestamp: summary.dateTs)))</td></tr>")
        if !options.stripPrivateRoutingHeaders, let msgId = nonEmptyTrimmed(summary.messageIdHeader) {
            rows.append("<tr><th>\(esc(BilingualExportAiL10n.string("bilingual_export.doc.message_id", localeCode: localeCode)))</th><td>\(esc(msgId))</td></tr>")
        }
        if !labels.isEmpty {
            rows.append("<tr><th>\(esc(BilingualExportAiL10n.string("bilingual_export.doc.labels", localeCode: localeCode)))</th><td>\(esc(labels.joined(separator: ", ")))</td></tr>")
        }
        return "<table class=\"meta-table\">\(rows.joined(separator: "\n"))</table>"
    }

    private static func renderHTMLBody(document: BilingualExportDocument, layout: BilingualExportLayout, localeCode: String) -> String {
        let esc = MessageExportHelper.htmlEscape
        let origLabel = esc(BilingualExportAiL10n.string("bilingual_export.preview.original_col", localeCode: localeCode))
        let transLabel = esc(BilingualExportAiL10n.string("bilingual_export.preview.translated_col", localeCode: localeCode))

        switch layout {
        case .sideBySide:
            let rows = document.paragraphs.map { p in
                let cls = p.isHeading ? " is-heading" : ""
                return "<div class=\"parallel-row\"><div class=\"col-orig\(cls)\">\(esc(p.originalText))</div><div class=\"col-trans\(cls)\">\(esc(p.effectiveTranslatedText))</div></div>"
            }.joined(separator: "\n")
            return "<section><div class=\"parallel-grid-header\"><div>\(origLabel)</div><div>\(transLabel) (\(esc(document.targetLanguage.nativeName)))</div></div>\(rows)</section>"
        case .interleaved:
            return document.paragraphs.map { p in
                let cls = p.isHeading ? " is-heading" : ""
                return "<article class=\"interleaved-card\"><p class=\"interleaved-orig\(cls)\">\(esc(p.originalText))</p><p class=\"interleaved-trans\(cls)\">\(esc(p.effectiveTranslatedText))</p></article>"
            }.joined(separator: "\n")
        case .translationFirstWithAppendix:
            let transBlocks = document.paragraphs.map { "<p class=\"reading-block\($0.isHeading ? " is-heading" : "")\">\(esc($0.effectiveTranslatedText))</p>" }.joined(separator: "\n")
            let appendixTitle = esc(BilingualExportAiL10n.string("bilingual_export.preview.appendix_title", localeCode: localeCode))
            let origBlocks = document.paragraphs.map { "<p class=\"appendix-block\">\(esc($0.originalText))</p>" }.joined(separator: "\n")
            return "<section>\(transBlocks)</section><section class=\"appendix-section\"><div class=\"section-eyebrow\">\(appendixTitle)</div>\(origBlocks)</section>"
        }
    }

    private static func renderHTMLGlossarySection(document: BilingualExportDocument, options: BilingualExportOptions, localeCode: String) -> String {
        guard options.includeGlossaryFootnotes else { return "" }
        let hasTerms = !document.glossaryTerms.isEmpty
        let hasNote = !document.translatorNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasTerms || hasNote else { return "" }

        let esc = MessageExportHelper.htmlEscape
        let title = esc(BilingualExportAiL10n.string("bilingual_export.preview.glossary_title", localeCode: localeCode))
        let tableHTML: String
        if hasTerms {
            let c1 = esc(BilingualExportAiL10n.string("bilingual_export.preview.glossary_col_source", localeCode: localeCode))
            let c2 = esc(BilingualExportAiL10n.string("bilingual_export.preview.glossary_col_target", localeCode: localeCode))
            let c3 = esc(BilingualExportAiL10n.string("bilingual_export.preview.glossary_col_note", localeCode: localeCode))
            let rows = document.glossaryTerms.map { "<tr><td><strong>\(esc($0.sourceTerm))</strong></td><td>\(esc($0.translatedTerm))</td><td>\(esc($0.note))</td></tr>" }.joined(separator: "\n")
            tableHTML = "<table class=\"glossary-table\"><thead><tr><th>\(c1)</th><th>\(c2)</th><th>\(c3)</th></tr></thead><tbody>\(rows)</tbody></table>"
        } else {
            tableHTML = ""
        }

        let nuanceHTML = hasNote
            ? "<div class=\"nuance-box\"><strong>\(esc(BilingualExportAiL10n.string("bilingual_export.preview.nuance_title", localeCode: localeCode))):</strong> \(esc(document.translatorNote))</div>"
            : ""
        return "<section class=\"glossary-section\"><div class=\"section-eyebrow\">\(title)</div>\(tableHTML)\(nuanceHTML)</section>"
    }

    public static func renderMarkdown(
        document: BilingualExportDocument,
        options: BilingualExportOptions,
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String
    ) -> String {
        var lines: [String] = []
        let summary = detail.summary

        if options.includeMetadataHeader {
            let formatAddr: (EmailAddress) -> String = { addr in
                options.stripPrivateRoutingHeaders ? (nonEmptyTrimmed(addr.name) ?? addr.address) : MessageExportHelper.formatDisplayAddress(addr)
            }
            lines.append("---")
            lines.append("original_subject: \(MessageExportHelper.yamlQuote(document.originalSubject))")
            lines.append("translated_subject: \(MessageExportHelper.yamlQuote(document.translatedSubject))")
            lines.append("source_language: \(MessageExportHelper.yamlQuote(document.detectedSourceLanguage))")
            lines.append("target_language: \(MessageExportHelper.yamlQuote(document.targetLanguage.rawValue))")
            lines.append("from: \(MessageExportHelper.yamlQuote(formatAddr(summary.from)))")
            if !summary.to.isEmpty {
                lines.append("to:")
                summary.to.forEach { lines.append("  - \(MessageExportHelper.yamlQuote(formatAddr($0)))") }
            }
            lines.append("date: \(MessageExportHelper.yamlQuote(MessageExportHelper.formatRFC2822Date(timestamp: summary.dateTs)))")
            if !options.stripPrivateRoutingHeaders, let msgId = nonEmptyTrimmed(summary.messageIdHeader) {
                lines.append("message_id: \(MessageExportHelper.yamlQuote(msgId))")
            }
            if !labels.isEmpty { lines.append("labels: \(MessageExportHelper.yamlQuote(labels.joined(separator: ", ")))") }
            lines.append("---\n")
        }

        let titleOrig = document.originalSubject.isEmpty ? "(No Subject)" : document.originalSubject
        lines.append("# \(titleOrig)")
        if !document.translatedSubject.isEmpty && document.translatedSubject != titleOrig {
            lines.append("### \(document.translatedSubject)")
        }
        lines.append("")

        if options.includeExecutiveAbstract && (!document.originalAbstract.isEmpty || !document.translatedAbstract.isEmpty) {
            lines.append("## \(BilingualExportAiL10n.string("bilingual_export.preview.abstract_title", localeCode: localeCode))\n")
            if !document.translatedAbstract.isEmpty { lines.append("> \(document.translatedAbstract)\n>") }
            if !document.originalAbstract.isEmpty { lines.append("> *\(document.originalAbstract)*") }
            lines.append("")
        }

        switch options.layout {
        case .sideBySide:
            let colOrig = BilingualExportAiL10n.string("bilingual_export.preview.original_col", localeCode: localeCode)
            let colTrans = BilingualExportAiL10n.string("bilingual_export.preview.translated_col", localeCode: localeCode)
            lines.append("| \(colOrig) | \(colTrans) (\(document.targetLanguage.nativeName)) |")
            lines.append("| --- | --- |")
            for p in document.paragraphs {
                lines.append("| \(escapeMarkdownTableCell(p.originalText)) | \(escapeMarkdownTableCell(p.effectiveTranslatedText)) |")
            }
        case .interleaved:
            for p in document.paragraphs {
                lines.append(p.isHeading ? "### \(p.originalText)" : p.originalText)
                lines.append("")
                lines.append(p.effectiveTranslatedText.components(separatedBy: "\n").map { "> \($0)" }.joined(separator: "\n"))
                lines.append("")
            }
        case .translationFirstWithAppendix:
            for p in document.paragraphs {
                lines.append(p.isHeading ? "### \(p.effectiveTranslatedText)" : p.effectiveTranslatedText)
                lines.append("")
            }
            lines.append("---\n\n## \(BilingualExportAiL10n.string("bilingual_export.preview.appendix_title", localeCode: localeCode))\n")
            for p in document.paragraphs { lines.append("\(p.originalText)\n") }
        }

        if options.includeGlossaryFootnotes && (!document.glossaryTerms.isEmpty || !document.translatorNote.isEmpty) {
            lines.append("\n## \(BilingualExportAiL10n.string("bilingual_export.preview.glossary_title", localeCode: localeCode))\n")
            if !document.glossaryTerms.isEmpty {
                let c1 = BilingualExportAiL10n.string("bilingual_export.preview.glossary_col_source", localeCode: localeCode)
                let c2 = BilingualExportAiL10n.string("bilingual_export.preview.glossary_col_target", localeCode: localeCode)
                let c3 = BilingualExportAiL10n.string("bilingual_export.preview.glossary_col_note", localeCode: localeCode)
                lines.append("| \(c1) | \(c2) | \(c3) |\n| --- | --- | --- |")
                for term in document.glossaryTerms {
                    lines.append("| \(escapeMarkdownTableCell(term.sourceTerm)) | \(escapeMarkdownTableCell(term.translatedTerm)) | \(escapeMarkdownTableCell(term.note)) |")
                }
                lines.append("")
            }
            if !document.translatorNote.isEmpty {
                lines.append("> **\(BilingualExportAiL10n.string("bilingual_export.preview.nuance_title", localeCode: localeCode)):** \(document.translatorNote)")
            }
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    // MARK: - Private Utilities

    private static func extractJSONObject(from raw: String) -> String? {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if working.hasPrefix("```") {
            if let newlineIdx = working.firstIndex(of: "\n") { working = String(working[working.index(after: newlineIdx)...]) }
            if working.hasSuffix("```") { working = String(working.dropLast(3)) }
        }
        guard let start = working.firstIndex(of: "{"), let end = working.lastIndex(of: "}"), start < end else { return nil }
        return String(working[start...end])
    }

    private static func mergeLockedGlossaryTerms(
        _ extracted: [BilingualExportGlossaryTerm],
        lockedEntries: [TranslationGlossaryEntry],
        detail: MessageDetail
    ) -> [BilingualExportGlossaryTerm] {
        var seen = Set<String>()
        var result: [BilingualExportGlossaryTerm] = []
        for term in extracted {
            let key = term.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !key.isEmpty, seen.insert(key).inserted { result.append(term) }
        }
        let corpus = "\(detail.summary.subject)\n\(detail.textBody)"
        for entry in lockedEntries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, corpus.localizedCaseInsensitiveContains(src), seen.insert(src.lowercased()).inserted else { continue }
            result.append(BilingualExportGlossaryTerm(sourceTerm: src, translatedTerm: entry.effectivePreserveOriginal ? src : entry.target, note: entry.note))
        }
        return result
    }

    private static func synthesizeAbstract(from paragraphs: [String], subject: String) -> String {
        let nonEmpty = paragraphs.map { $0.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else { return subject }
        let joined = nonEmpty.prefix(2).joined(separator: " ")
        return joined.count > 240 ? String(joined.prefix(237)) + "…" : joined
    }

    private static func defaultTranslatorNote(target: TranslationTargetLanguage, localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh")
            ? "已按 \(target.nativeName) 商务与审阅口径完成段落对齐；请结合上方 Fact-Guard 核验所有数字、日期与金额。"
            : "Aligned paragraph-by-paragraph for \(target.nativeName); verify any flagged numbers, dates, or currencies in Fact-Guard above."
    }

    private static func nonEmptyTrimmed(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func escapeMarkdownTableCell(_ raw: String) -> String {
        raw.replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
