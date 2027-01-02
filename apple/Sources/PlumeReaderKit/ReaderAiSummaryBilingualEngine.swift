import Foundation
import PlumeModels

/// Pure, thread-safe engine for translating `AiSummaryResult` into a secondary language
/// with glossary preservation, resilient structured-JSON decoding, `--demo` deterministic
/// fallback, and one-click bilingual Markdown formatting.
public enum ReaderAiSummaryBilingualEngine: Sendable {
    public typealias LiveAiTextCompleter = @Sendable (
        _ system: String,
        _ prompt: String,
        _ outputLanguage: String,
        _ responseFormat: String,
        _ glossary: [TranslationGlossaryParam]
    ) async throws -> String

    // MARK: - Language & Glossary Helpers

    public static func detectedSourceBadge(for summary: AiSummaryResult) -> String {
        let sample = summary.tldr + " " + summary.bulletPoints.joined(separator: " ")
        if sample.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) {
            return "日本語"
        }
        if sample.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) {
            return "한국어"
        }
        if sample.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) {
            return "中文"
        }
        return "EN"
    }

    public static func detectGlossaryHits(
        in summary: AiSummaryResult,
        glossary: [TranslationGlossaryParam]
    ) -> [String] {
        guard !glossary.isEmpty else { return [] }
        let haystack = (summary.tldr + "\n" + summary.bulletPoints.joined(separator: "\n")).lowercased()
        var seen: Set<String> = []
        var hits: [String] = []
        for item in glossary {
            let term = item.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty else { continue }
            let key = term.lowercased()
            if !seen.contains(key), haystack.contains(key) {
                seen.insert(key)
                hits.append(term)
            }
        }
        return hits
    }

    // MARK: - Prompt Construction & Resilient JSON Parsing

    public static func buildSystemPrompt(targetLanguage: ReaderSummaryBilingualLanguage) -> String {
        """
        You are an executive email summary translator for Plume Mail.
        Translate the provided email summary (`tldr` and `bullet_points`) accurately and naturally into \(targetLanguage.promptLanguageDescription).
        Preserve all factual details (numbers, currencies, dates, tracking IDs, sender names, and product names).
        Honor any provided glossary rules verbatim.
        Return ONLY valid JSON matching: {"tldr": "...", "bullet_points": ["..."]} with the exact same number of bullet_points.
        """
    }

    public static func buildUserPrompt(
        summary: AiSummaryResult,
        detail: MessageDetail,
        targetLanguage: ReaderSummaryBilingualLanguage,
        glossaryTerms: [TranslationGlossaryParam]
    ) -> String {
        let bulletsBlock = summary.bulletPoints.enumerated()
            .map { idx, item in "\(idx + 1). \(item)" }
            .joined(separator: "\n")
        let glossaryNote: String
        if glossaryTerms.isEmpty {
            glossaryNote = ""
        } else {
            let lines = glossaryTerms.prefix(16).map { entry -> String in
                if entry.preserveOriginal || (entry.target?.isEmpty != false) {
                    return "- Keep \"\(entry.source)\" verbatim."
                }
                return "- Translate \"\(entry.source)\" as \"\(entry.target ?? entry.source)\"."
            }
            glossaryNote = "\nGlossary rules:\n" + lines.joined(separator: "\n")
        }

        return """
        Target language: \(targetLanguage.promptLanguageDescription)
        Email Subject: \(detail.summary.subject)
        Email Sender: \(detail.summary.from.displayLabel)

        Summary TL;DR:
        \(summary.tldr)

        Summary Bullet Points:
        \(bulletsBlock.isEmpty ? "(none)" : bulletsBlock)\(glossaryNote)

        Respond strictly as JSON: {"tldr": "...", "bullet_points": ["..."]}.
        """
    }

    public static func parseBilingualJson(_ raw: String) -> (tldr: String, bulletPoints: [String])? {
        let cleaned = stripCodeFences(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        struct DecodedSummary: Decodable {
            let tldr: String?
            let bullet_points: [String]?
            let bulletPoints: [String]?
        }

        let jsonSlice = extractJsonObject(from: cleaned) ?? cleaned
        if let data = jsonSlice.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(DecodedSummary.self, from: data) {
            let tldr = (decoded.tldr ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawBullets = decoded.bullet_points ?? decoded.bulletPoints ?? []
            let bullets = rawBullets
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !tldr.isEmpty || !bullets.isEmpty {
                return (tldr, bullets)
            }
        }

        // Plain-text line fallback if provider ignored JSON response_format.
        let lines = cleaned
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else { return nil }
        let bullets = lines.dropFirst().compactMap { line -> String? in
            let stripped = line.replacingOccurrences(
                of: #"^([-*•]|\d+[.)])\s*"#,
                with: "",
                options: .regularExpression
            ).trimmingCharacters(in: .whitespacesAndNewlines)
            return stripped.isEmpty ? nil : stripped
        }
        return (first, bullets)
    }

    // MARK: - Translation Execution (Live + Demo Fallback)

    public static func translateSummary(
        summary: AiSummaryResult,
        detail: MessageDetail,
        targetLanguage: ReaderSummaryBilingualLanguage,
        glossaryTerms: [TranslationGlossaryParam],
        localeCode: String,
        isLiveAiEnabled: Bool,
        isDemoMode: Bool,
        liveCompleter: LiveAiTextCompleter? = nil
    ) async throws -> ReaderSummaryBilingualResult {
        let startedAt = Date()
        let hits = detectGlossaryHits(in: summary, glossary: glossaryTerms)

        if isLiveAiEnabled, let liveCompleter {
            let system = buildSystemPrompt(targetLanguage: targetLanguage)
            let prompt = buildUserPrompt(
                summary: summary,
                detail: detail,
                targetLanguage: targetLanguage,
                glossaryTerms: glossaryTerms
            )
            do {
                let raw = try await liveCompleter(
                    system,
                    prompt,
                    targetLanguage.rawValue,
                    "json",
                    glossaryTerms
                )
                let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                if let parsed = parseBilingualJson(raw),
                   (!parsed.tldr.isEmpty || !parsed.bulletPoints.isEmpty) {
                    return ReaderSummaryBilingualResult(
                        targetLanguage: targetLanguage,
                        tldr: parsed.tldr,
                        bulletPoints: parsed.bulletPoints,
                        usedLiveAi: true,
                        glossaryHits: hits,
                        elapsedMs: elapsedMs
                    )
                }
                if !isDemoMode {
                    throw ReaderSummaryBilingualError.translationFailed(
                        ReaderAiReasoningL10n.formatted(
                            "bilingual.error.generic",
                            localeCode: localeCode,
                            "Empty translation payload"
                        )
                    )
                }
            } catch {
                if !isDemoMode {
                    if let typed = error as? ReaderSummaryBilingualError {
                        throw typed
                    }
                    throw ReaderSummaryBilingualError.translationFailed(
                        ReaderAiReasoningL10n.formatted(
                            "bilingual.error.generic",
                            localeCode: localeCode,
                            error.localizedDescription
                        )
                    )
                }
            }
        }

        if isDemoMode {
            return buildDemoResult(
                summary: summary,
                detail: detail,
                targetLanguage: targetLanguage,
                glossaryTerms: glossaryTerms,
                glossaryHits: hits
            )
        }

        throw ReaderSummaryBilingualError.aiDisabled(
            ReaderAiReasoningL10n.string("bilingual.error.ai_disabled", localeCode: localeCode)
        )
    }

    // MARK: - Bilingual Markdown Formatter

    public static func formatBilingualMarkdown(
        original: AiSummaryResult,
        translated: ReaderSummaryBilingualResult,
        detail: MessageDetail,
        localeCode: String
    ) -> String {
        let heading = ReaderAiReasoningL10n.string("bilingual.export.heading", localeCode: localeCode)
        let subjectLabel = ReaderAiReasoningL10n.string("bilingual.export.subject", localeCode: localeCode)
        let originalLabel = ReaderAiReasoningL10n.string("bilingual.export.original", localeCode: localeCode)
        let translatedLabel = ReaderAiReasoningL10n.formatted(
            "bilingual.export.translated",
            localeCode: localeCode,
            translated.targetLanguage.nativeName
        )

        var lines: [String] = [
            "## \(heading)",
            "- **\(subjectLabel)**: \(detail.summary.subject)",
            "",
            "### \(originalLabel)",
            original.tldr,
        ]
        for bp in original.bulletPoints {
            lines.append("- \(bp)")
        }

        lines.append("")
        lines.append("### \(translatedLabel)")
        lines.append(translated.tldr)
        for bp in translated.bulletPoints {
            lines.append("- \(bp)")
        }

        if !translated.glossaryHits.isEmpty {
            let glossaryLabel = ReaderAiReasoningL10n.string("bilingual.export.glossary", localeCode: localeCode)
            lines.append("")
            lines.append("> \(glossaryLabel): \(translated.glossaryHits.joined(separator: ", "))")
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Deterministic Demo Builder & Utilities

    private static func buildDemoResult(
        summary: AiSummaryResult,
        detail: MessageDetail,
        targetLanguage: ReaderSummaryBilingualLanguage,
        glossaryTerms: [TranslationGlossaryParam],
        glossaryHits: [String]
    ) -> ReaderSummaryBilingualResult {
        let sender = detail.summary.from.displayLabel
        let subject = detail.summary.subject
        let snippet = detail.summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseSnippet = snippet.isEmpty ? summary.tldr : snippet

        let (tldr, bullets): (String, [String])
        switch targetLanguage {
        case .en:
            tldr = "Executive summary of \"\(subject)\": \(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "Sender: \(sender)",
                "Key context: \(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "Action readiness: Review dates and confirm next steps directly from the reader.",
            ]
        case .zhHans:
            tldr = "核心要点（《\(subject)》）：\(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "发件人：\(sender)",
                "关键信息：\(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "后续建议：核对关键时间与术语后，可直接点击上方「起草回复」跟进。",
            ]
        case .ja:
            tldr = "要点（「\(subject)」）：\(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "送信者：\(sender)",
                "主な内容：\(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "次のアクション：日程と要件を確認のうえ、返信下書きから対応できます。",
            ]
        case .de:
            tldr = "Kurzfassung („\(subject)“): \(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "Absender: \(sender)",
                "Kernpunkt: \(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "Nächster Schritt: Details prüfen und bei Bedarf direkt eine Antwort entwerfen.",
            ]
        case .fr:
            tldr = "Synthèse (« \(subject) ») : \(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "Expéditeur : \(sender)",
                "Point clé : \(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "Suite recommandée : vérifier les échéances puis préparer une réponse rapide.",
            ]
        case .ko:
            tldr = "핵심 요약(\"\(subject)\"): \(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "보낸 사람: \(sender)",
                "주요 내용: \(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "후속 조치: 일정과 핵심 사항을 확인한 뒤 답장 초안을 바로 작성할 수 있습니다.",
            ]
        case .es:
            tldr = "Resumen ejecutivo («\(subject)»): \(applyDemoGlossary(baseSnippet, glossary: glossaryTerms))"
            bullets = [
                "Remitente: \(sender)",
                "Punto clave: \(applyDemoGlossary(summary.bulletPoints.first ?? baseSnippet, glossary: glossaryTerms))",
                "Siguiente paso: revisar los plazos y redactar una respuesta breve si corresponde.",
            ]
        }

        let trimmedBullets = summary.bulletPoints.isEmpty
            ? Array(bullets.prefix(2))
            : Array(bullets.prefix(max(2, min(bullets.count, summary.bulletPoints.count))))

        return ReaderSummaryBilingualResult(
            targetLanguage: targetLanguage,
            tldr: tldr,
            bulletPoints: trimmedBullets,
            usedLiveAi: false,
            glossaryHits: glossaryHits,
            elapsedMs: 120
        )
    }

    private static func applyDemoGlossary(
        _ text: String,
        glossary: [TranslationGlossaryParam]
    ) -> String {
        var result = text
        for term in glossary {
            guard !term.preserveOriginal,
                  let target = term.target?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !target.isEmpty,
                  !term.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            result = result.replacingOccurrences(
                of: term.source,
                with: target,
                options: [.caseInsensitive]
            )
        }
        return result
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            if let firstNewline = s.firstIndex(of: "\n") {
                s = String(s[s.index(after: firstNewline)...])
            }
            if s.hasSuffix("```") {
                s = String(s.dropLast(3))
            }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(text[start...end])
    }
}
