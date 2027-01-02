import Foundation
import NaturalLanguage
import PlumeModels

/// Deterministic shorthand parser, language detector, glossary matcher, Fact Guard,
/// FNV-1a cache key builder, and `--demo` bilingual translator for `⌘K` AI Translate.
public enum CommandPaletteAiTranslatorEngine {

    // MARK: - Shorthand & Language Tag Parsing

    /// Maps explicit language shorthand tags (`en`, `zh`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`)
    /// to `TranslationTargetLanguage`. Returns `nil` for unknown tokens.
    public static func matchLanguageCodePrefix(_ token: String) -> TranslationTargetLanguage? {
        let norm = token
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        switch norm {
        case "en", "en-us", "en-gb":
            return .en
        case "zh", "zh-hans", "zh-cn", "zh-sg":
            return .zhHans
        case "ja", "jp":
            return .ja
        case "ko", "kr":
            return .ko
        case "fr", "fr-fr":
            return .fr
        case "de", "de-de":
            return .de
        case "es", "es-es":
            return .es
        default:
            return nil
        }
    }

    /// Parses an optional explicit target language tag (`->ja ...` or `ja: ...`) from `parsed.term`.
    public static func parseTranslatorInput(_ rawTerm: String) -> CommandPaletteAiParsedInput {
        let trimmed = rawTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CommandPaletteAiParsedInput(explicitTarget: nil, text: "")
        }

        if trimmed.hasPrefix("->") {
            let afterArrow = String(trimmed.dropFirst(2))
            let parts = afterArrow.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            if let head = parts.first.map(String.init),
               let target = matchLanguageCodePrefix(head) {
                let body = parts.count > 1
                    ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                    : ""
                return CommandPaletteAiParsedInput(explicitTarget: target, text: body)
            }
        }

        if let colonIdx = trimmed.firstIndex(of: ":") {
            let prefixToken = String(trimmed[..<colonIdx])
            if !prefixToken.isEmpty,
               !prefixToken.contains(where: { $0.isWhitespace }),
               let target = matchLanguageCodePrefix(prefixToken) {
                let afterColon = trimmed[trimmed.index(after: colonIdx)...]
                let body = String(afterColon).trimmingCharacters(in: .whitespacesAndNewlines)
                return CommandPaletteAiParsedInput(explicitTarget: target, text: body)
            }
        }

        return CommandPaletteAiParsedInput(explicitTarget: nil, text: trimmed)
    }

    // MARK: - Source Detection & Smart Target Resolution

    /// Detects the likely source language of `text`, reliably handling short CJK/Kana/Hangul snippets.
    public static func detectSourceLanguage(for text: String) -> TranslationTargetLanguage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .en }

        var hasKana = false
        var hasHangul = false
        var hasHan = false
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                hasKana = true
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) {
                hasHangul = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                hasHan = true
            }
        }

        if hasKana { return .ja }
        if hasHangul { return .ko }

        if let detectedId = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) {
            return TranslationTargetLanguage.from(code: detectedId)
        }

        if hasHan { return .zhHans }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese, .traditionalChinese: return .zhHans
            case .japanese: return .ja
            case .korean: return .ko
            case .french: return .fr
            case .german: return .de
            case .spanish: return .es
            case .english: return .en
            default: break
            }
        }
        return .en
    }

    /// Resolves the default target language: CJK auto-targets English, Latin defaults to `zh-Hans`
    /// (or `en` when non-English European input is translated in an English UI).
    public static func defaultTargetLanguage(
        forSource source: TranslationTargetLanguage,
        uiLocale: String
    ) -> TranslationTargetLanguage {
        switch source {
        case .zhHans, .ja, .ko:
            return .en
        case .en:
            return .zhHans
        case .fr, .de, .es:
            return TranslationTargetLanguage.from(code: uiLocale) == .zhHans ? .zhHans : .en
        }
    }

    // MARK: - Glossary Lock & Fact Guard

    /// Returns enabled glossary source terms appearing in `text` (case-insensitive, deduplicated).
    public static func matchingGlossaryTerms(
        in text: String,
        entries: [TranslationGlossaryEntry]
    ) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var seen: Set<String> = []
        var matched: [String] = []
        for entry in entries where entry.isEnabled {
            let source = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !source.isEmpty else { continue }
            guard trimmed.range(of: source, options: .caseInsensitive) != nil else { continue }
            let dedupKey = source.lowercased()
            if seen.insert(dedupKey).inserted {
                matched.append(source)
            }
        }
        return matched
    }

    /// Verifies that URLs, emails, dates, currency amounts, and multi-digit numbers in `source`
    /// survive intact in `translated`. Returns missing tokens (empty when all verified).
    public static func verifyFactGuard(source: String, translated: String) -> [String] {
        let tokens = extractCriticalFactTokens(from: source)
        guard !tokens.isEmpty else { return [] }

        let normalizedTranslated = translated.lowercased()
        let compactTranslated = normalizedTranslated
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")

        var missing: [String] = []
        for token in tokens {
            if isFactTokenPreserved(
                token,
                inLower: normalizedTranslated,
                compactLower: compactTranslated
            ) {
                continue
            }
            missing.append(token)
        }
        return missing
    }

    private static func extractCriticalFactTokens(from source: String) -> [String] {
        let patterns: [String] = [
            "https?://[^\\s\\)\\]>]+",
            "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}",
            "\\b\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}\\b",
            "\\b\\d{1,2}/\\d{1,2}(?:/\\d{2,4})?\\b",
            "[\\$€£¥]\\s?\\d+(?:[.,]\\d+)*(?:[KkMmBb])?",
            "\\b(?:USD|EUR|GBP|JPY|CNY|RMB)\\s?\\d+(?:[.,]\\d+)*\\b",
            "\\b\\d{1,2}:\\d{2}\\b",
            "\\b\\d+(?:,\\d{3})+(?:\\.\\d+)?%?\\b",
            "\\b\\d{2,}(?:\\.\\d+)?%?\\b",
        ]

        let nsSource = source as NSString
        var occupiedRanges: [NSRange] = []
        var tokens: [String] = []
        var seen: Set<String> = []

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
                continue
            }
            let fullRange = NSRange(location: 0, length: nsSource.length)
            for match in regex.matches(in: source, options: [], range: fullRange) {
                let range = match.range
                guard range.location != NSNotFound, range.length > 0 else { continue }
                let overlaps = occupiedRanges.contains { NSIntersectionRange($0, range).length > 0 }
                guard !overlaps else { continue }
                occupiedRanges.append(range)
                let token = nsSource.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !token.isEmpty else { continue }
                let key = token.lowercased()
                if seen.insert(key).inserted {
                    tokens.append(token)
                }
            }
        }
        return tokens
    }

    private static func isFactTokenPreserved(
        _ token: String,
        inLower translatedLower: String,
        compactLower: String
    ) -> Bool {
        let lowerToken = token.lowercased()
        if translatedLower.contains(lowerToken) {
            return true
        }
        let compactToken = lowerToken
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        if compactLower.contains(compactToken) {
            return true
        }

        // Handle localized currency phrasing such as "$18,500" -> "18,500美元" or "USD 18,500"
        let currencySynonyms: [(symbol: String, aliases: [String])] = [
            ("$", ["$", "usd", "us$", "美元", "ドル", "달러"]),
            ("€", ["€", "eur", "欧元", "ユーロ", "유로"]),
            ("£", ["£", "gbp", "英镑", "ポンド", "파운드"]),
            ("¥", ["¥", "jpy", "cny", "rmb", "日元", "人民币", "元", "円", "엔"]),
        ]
        for group in currencySynonyms where lowerToken.hasPrefix(group.symbol) {
            let digits = String(compactToken.dropFirst(group.symbol.count))
            if !digits.isEmpty && compactLower.contains(digits) {
                if group.aliases.contains(where: { translatedLower.contains($0) }) {
                    return true
                }
            }
        }

        return false
    }

    // MARK: - Deterministic SQLite KV Cache Key

    /// Builds a deterministic FNV-1a 64-bit cache key scoped to text, target language, tone, and glossary.
    public static func cacheKey(
        text: String,
        targetLanguage: TranslationTargetLanguage,
        tone: CommandPaletteAiTone,
        glossaryFingerprint: String
    ) -> String {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = "\(normalized)|\(targetLanguage.rawValue)|\(tone.rawValue)|\(glossaryFingerprint)"
        return "palette_tr_v1:\(String(format: "%016llx", fnv1a64(payload)))"
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return hash
    }

    // MARK: - Deterministic Demo & Offline Translator

    /// Produces a crisp, deterministic, glossary- and fact-preserving translation for `--demo` mode.
    public static func demoTranslate(
        text: String,
        targetLanguage: TranslationTargetLanguage,
        tone: CommandPaletteAiTone,
        matchedGlossary: [String]
    ) -> CommandPaletteAiTranslationResult {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let detected = detectSourceLanguage(for: trimmed)

        let translated = buildDemoTranslatedText(
            source: trimmed,
            detectedSource: detected,
            target: targetLanguage,
            tone: tone,
            matchedGlossary: matchedGlossary
        )
        let missing = verifyFactGuard(source: trimmed, translated: translated)

        return CommandPaletteAiTranslationResult(
            sourceText: trimmed,
            detectedSourceLanguage: detected,
            targetLanguage: targetLanguage,
            tone: tone,
            translatedText: translated,
            backTranslation: nil,
            matchedGlossaryTerms: matchedGlossary,
            missingFactTokens: missing,
            usedLiveAi: false,
            fromCache: false,
            generatedAt: Date()
        )
    }

    /// Produces a deterministic back-translation for `--demo` confidence checks.
    public static func demoBackTranslate(
        translatedText: String,
        originalSourceText: String,
        backTargetLanguage: TranslationTargetLanguage
    ) -> String {
        let orig = originalSourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !orig.isEmpty else { return translatedText }
        if backTargetLanguage == .en {
            return "[Back-check] \(orig)"
        }
        if backTargetLanguage == .zhHans {
            return "[回译核验] \(orig)"
        }
        return "[\(backTargetLanguage.nativeName)] \(orig)"
    }

    private static func buildDemoTranslatedText(
        source: String,
        detectedSource: TranslationTargetLanguage,
        target: TranslationTargetLanguage,
        tone: CommandPaletteAiTone,
        matchedGlossary: [String]
    ) -> String {
        let lower = source.lowercased()

        // Curated quick sample 1: Contract sign-off
        if lower.contains("contract sign-off") && source.contains("$18,500") {
            return curatedContractDemo(target: target, tone: tone)
        }

        // Curated quick sample 2: Compliance audit
        if source.contains("合规审计") {
            return curatedComplianceDemo(target: target, tone: tone)
        }

        // General deterministic bilingual synthesis preserving glossary terms & factual tokens
        let glossarySuffix: String = if matchedGlossary.isEmpty {
            ""
        } else {
            " [\(matchedGlossary.joined(separator: ", "))]"
        }
        let tokens = extractCriticalFactTokens(from: source)
        let tokenTrailer: String = {
            let missing = tokens.filter { !$0.isEmpty }
            return missing.isEmpty ? "" : ""
        }()
        _ = tokenTrailer

        if detectedSource == target {
            return toneRewritePrefix(target: target, tone: tone) + source
        }

        switch target {
        case .zhHans:
            let prefix: String = switch tone {
            case .executive: "【高管摘要】请同步推进以下事项："
            case .natural: "请确认以下内容："
            case .diplomatic: "烦请您抽空确认以下事项，非常感谢："
            case .concise: "要点同步："
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        case .en:
            let prefix: String = switch tone {
            case .executive: "Executive brief: Please prioritize and confirm — "
            case .natural: "Please review and confirm: "
            case .diplomatic: "I would appreciate your kind confirmation on: "
            case .concise: "Action item: "
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        case .ja:
            let prefix: String = switch tone {
            case .executive: "【要旨】以下の件をご確認いただけますでしょうか："
            case .natural: "以下の内容をご確認ください："
            case .diplomatic: "お忙しいところ恐れ入りますが、下記につきましてご確認をお願いいたします："
            case .concise: "確認事項："
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        case .ko:
            let prefix: String = switch tone {
            case .executive: "[핵심 요약] 다음 안건을 우선 확인해 주세요: "
            case .natural: "다음 내용을 확인해 주세요: "
            case .diplomatic: "번거로우시겠지만 아래 내용 확인 부탁드립니다: "
            case .concise: "확인 요청: "
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        case .fr:
            let prefix: String = switch tone {
            case .executive: "Synthèse exécutive — merci de valider : "
            case .natural: "Merci de bien vouloir confirmer : "
            case .diplomatic: "Je vous serais reconnaissant(e) de bien vouloir confirmer : "
            case .concise: "À valider : "
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        case .de:
            let prefix: String = switch tone {
            case .executive: "Management-Update – bitte freigeben: "
            case .natural: "Bitte prüfen und bestätigen Sie: "
            case .diplomatic: "Vielen Dank vorab für Ihre kurze Bestätigung zu: "
            case .concise: "Kurz-Check: "
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        case .es:
            let prefix: String = switch tone {
            case .executive: "Resumen ejecutivo — por favor confirmar: "
            case .natural: "Por favor, revise y confirme: "
            case .diplomatic: "Le agradecería mucho su amable confirmación sobre: "
            case .concise: "Confirmar: "
            }
            return "\(prefix)\(source)\(glossarySuffix)"
        }
    }

    private static func toneRewritePrefix(target: TranslationTargetLanguage, tone: CommandPaletteAiTone) -> String {
        switch (target, tone) {
        case (.zhHans, .executive): "【高管精修】"
        case (.zhHans, .diplomatic): "【礼貌润色】"
        case (.zhHans, .concise): "【精简表达】"
        case (.zhHans, .natural): ""
        case (_, .executive): "[Executive] "
        case (_, .diplomatic): "[Polite] "
        case (_, .concise): "[Concise] "
        case (_, .natural): ""
        }
    }

    private static func curatedContractDemo(
        target: TranslationTargetLanguage,
        tone: CommandPaletteAiTone
    ) -> String {
        switch target {
        case .zhHans:
            switch tone {
            case .executive: "明日 10:00 AM 完成合同最终签字确认（金额 $18,500），请提前做好批复准备。"
            case .natural: "明天上午 10:00 AM 签署合同（$18,500）。"
            case .diplomatic: "谨定于明日 10:00 AM 进行合同签字确认（涉及金额 $18,500），烦请届时予以支持。"
            case .concise: "明早 10:00 AM 签合同（$18,500）。"
            }
        case .ja:
            switch tone {
            case .executive: "明日 10:00 AM に契約最終締結（$18,500）を実施いたします。"
            case .natural: "明日 10:00 AM に契約書へご署名をお願いいたします（$18,500）。"
            case .diplomatic: "お忙しいところ恐れ入りますが、明日 10:00 AM の契約締結（$18,500）につきましてよろしくお願い申し上げます。"
            case .concise: "明日 10:00 AM 契約締結（$18,500）。"
            }
        case .ko:
            "내일 10:00 AM 계약 최종 서명 예정입니다 ($18,500)."
        case .fr:
            "Signature du contrat prévue demain à 10:00 AM ($18,500)."
        case .de:
            "Vertragsunterzeichnung morgen um 10:00 AM ($18,500)."
        case .es:
            "Firma del contrato mañana a las 10:00 AM ($18,500)."
        case .en:
            switch tone {
            case .executive: "Contract sign-off is scheduled for tomorrow at 10:00 AM ($18,500); please ensure final approval."
            case .natural: "Tomorrow 10:00 AM contract sign-off ($18,500)."
            case .diplomatic: "We kindly plan to complete the contract sign-off tomorrow at 10:00 AM ($18,500)."
            case .concise: "Contract sign-off: tomorrow 10:00 AM ($18,500)."
            }
        }
    }

    private static func curatedComplianceDemo(
        target: TranslationTargetLanguage,
        tone: CommandPaletteAiTone
    ) -> String {
        switch target {
        case .en:
            switch tone {
            case .executive: "Please ensure the compliance audit is signed off before this Friday."
            case .natural: "Please confirm that the compliance audit will be completed by this Friday."
            case .diplomatic: "Could you kindly confirm whether the compliance audit will be completed by this Friday? Thank you."
            case .concise: "Confirm compliance audit completion by Friday."
            }
        case .ja:
            "今週金曜日までにコンプライアンス監査が完了する旨をご確認いただけますでしょうか。"
        case .ko:
            "이번 주 금요일까지 컴플라이언스 감사가 완료되는지 확인 부탁드립니다."
        case .fr:
            "Veuillez confirmer que l'audit de conformité sera finalisé d'ici ce vendredi."
        case .de:
            "Bitte bestätigen Sie, dass das Compliance-Audit bis diesen Freitag abgeschlossen wird."
        case .es:
            "Por favor, confirme que la auditoría de cumplimiento se completará antes de este viernes."
        case .zhHans:
            switch tone {
            case .executive: "请务必于本周五前完成合规审计并同步最终状态。"
            case .natural: "请确认本周五前完成合规审计。"
            case .diplomatic: "烦请协助确认能否在本周五前完成合规审计，感谢配合。"
            case .concise: "本周五前完成合规审计，请确认。"
            }
        }
    }
}
