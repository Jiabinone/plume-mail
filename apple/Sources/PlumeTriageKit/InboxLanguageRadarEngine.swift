import Foundation
import NaturalLanguage
import PlumeModels

/// Deterministic multi-language census engine, AI Cross-Language Pulse prompt/parser,
/// and `--demo` bilingual pulse fixture generator for Inbox Language Radar.
public enum InboxLanguageRadarEngine: Sendable {
    public static let maxPulseMessages = 20
    public static let maxForeignSenders = 20

    // MARK: - Deterministic Language Detection

    private static let germanKeywords: Set<String> = [
        "und", "der", "die", "das", "bitte", "vielen", "dank", "sehr", "mit", "für",
        "zur", "zum", "anfrage", "rechnung", "vertrag", "termin", "dringend", "guten",
        "hallo", "liebe", "lieber", "bestellung", "ihre", "unsere", "bestätigen", "prüfen",
        "rückmeldung", "angebot", "unterlagen", "freigabe", "woche"
    ]

    private static let frenchKeywords: Set<String> = [
        "bonjour", "merci", "pour", "avec", "vous", "nous", "votre", "notre", "facture",
        "réunion", "veuillez", "cordialement", "demande", "contrat", "pièce", "jointe",
        "très", "équipe", "confirmation", "proposition", "rapport", "urgent", "salut"
    ]

    private static let spanishKeywords: Set<String> = [
        "hola", "gracias", "para", "con", "por", "favor", "solicitud", "factura",
        "reunión", "adjunto", "saludos", "urgente", "nuestro", "nuestra", "buenos",
        "días", "confirmar", "equipo", "propuesta", "contrato", "pendiente", "revisar"
    ]

    /// Detects the primary language of a message from its subject and snippet using
    /// deterministic Unicode script ranges, Western European diacritic/keyword heuristics,
    /// and `NLLanguageRecognizer` fallback.
    public static func detectLanguage(subject: String, snippet: String) -> InboxDetectedLanguage {
        let sample = "\(subject)\n\(snippet)"
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return .en }

        var hasKana = false
        var hasHangul = false
        var cjkCount = 0
        var latinCount = 0

        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                hasKana = true
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v) {
                hasHangul = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) || (0x00C0...0x024F).contains(v) {
                latinCount += 1
            }
        }

        if hasKana { return .ja }
        if hasHangul { return .ko }
        if cjkCount >= 2 && (cjkCount * 3 >= latinCount || cjkCount >= 4) {
            return .zhHans
        }

        let lower = sample.lowercased()
        let tokens = Set(
            lower.components(separatedBy: CharacterSet.letters.inverted)
                .filter { $0.count >= 2 }
        )

        var deScore = tokens.intersection(germanKeywords).count * 2
        var frScore = tokens.intersection(frenchKeywords).count * 2
        var esScore = tokens.intersection(spanishKeywords).count * 2

        if lower.contains("ß") { deScore += 4 }
        if lower.contains("ä") || lower.contains("ö") || lower.contains("ü") { deScore += 2 }
        if lower.contains("œ") || lower.contains("æ") || lower.contains("ç") || lower.contains("è") || lower.contains("ê") {
            frScore += 3
        }
        if lower.contains("é") || lower.contains("à") { frScore += 1 }
        if lower.contains("ñ") || lower.contains("¿") || lower.contains("¡") { esScore += 4 }
        if lower.contains("á") || lower.contains("í") || lower.contains("ó") || lower.contains("ú") {
            esScore += 1
        }

        let maxWestern = max(deScore, max(frScore, esScore))
        if maxWestern >= 3 {
            if deScore == maxWestern && deScore > frScore && deScore > esScore { return .de }
            if frScore == maxWestern && frScore > deScore && frScore > esScore { return .fr }
            if esScore == maxWestern && esScore > deScore && esScore > frScore { return .es }
        }

        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            let mapped = InboxDetectedLanguage.from(code: detected)
            if mapped != .other { return mapped }
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .japanese: return .ja
        case .korean: return .ko
        case .german: return .de
        case .french: return .fr
        case .spanish: return .es
        case .english: return .en
        default:
            return cjkCount >= 2 ? .zhHans : .en
        }
    }

    // MARK: - Real-Time Census

    public static func buildCensus(
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage,
        cachedMessageIds: Set<String>,
        senderPreferencesByAddress: [String: SenderPreference]
    ) -> InboxLanguageCensus {
        let nativeLang = InboxDetectedLanguage.from(targetLanguage: targetLanguage)
        var langByMessageId: [String: InboxDetectedLanguage] = [:]
        langByMessageId.reserveCapacity(messages.count)

        var bucketMessages: [InboxDetectedLanguage: [MessageSummary]] = [:]
        var foreignMessages: [MessageSummary] = []

        for msg in messages {
            let detected = detectLanguage(subject: msg.subject, snippet: msg.snippet)
            langByMessageId[msg.id] = detected
            bucketMessages[detected, default: []].append(msg)
            if detected != nativeLang {
                foreignMessages.append(msg)
            }
        }

        let totalCount = messages.count
        let buckets: [InboxLanguageBucket] = bucketMessages.map { lang, msgs in
            let unread = msgs.filter { !$0.isRead }.count
            let vip = msgs.filter { msg in
                let norm = SenderPreference.normalizedAddress(msg.from.address)
                return msg.isVip || senderPreferencesByAddress[norm]?.isVip == true
            }.count
            let cached = msgs.filter { cachedMessageIds.contains($0.id) }.count
            let share = totalCount > 0 ? Double(msgs.count) / Double(totalCount) : 0
            return InboxLanguageBucket(
                language: lang,
                count: msgs.count,
                share: share,
                unreadCount: unread,
                vipCount: vip,
                cachedCount: cached,
                messageIds: msgs.map(\.id)
            )
        }
        .sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            if lhs.unreadCount != rhs.unreadCount { return lhs.unreadCount > rhs.unreadCount }
            return lhs.language.rawValue < rhs.language.rawValue
        }

        let prioritizedForeign = sortMessagesByPriority(foreignMessages, senderPreferencesByAddress: senderPreferencesByAddress)

        // Aggregate frequent foreign senders
        var senderGroups: [String: [MessageSummary]] = [:]
        for msg in foreignMessages {
            let norm = SenderPreference.normalizedAddress(msg.from.address)
            guard !norm.isEmpty else { continue }
            senderGroups[norm, default: []].append(msg)
        }

        let foreignSenders: [InboxForeignSenderCandidate] = senderGroups.compactMap { norm, msgs in
            guard let newest = msgs.max(by: { $0.dateTs < $1.dateTs }) else { return nil }
            var langCounts: [InboxDetectedLanguage: Int] = [:]
            for m in msgs {
                if let l = langByMessageId[m.id] {
                    langCounts[l, default: 0] += 1
                }
            }
            let primaryLang = langCounts.max { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value < rhs.value }
                return lhs.key.rawValue > rhs.key.rawValue
            }?.key ?? .en

            let displayName = msgs
                .compactMap { $0.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? newest.from.displayLabel

            let pref = senderPreferencesByAddress[norm]
            let unread = msgs.filter { !$0.isRead }.count
            let vip = msgs.filter { $0.isVip || pref?.isVip == true }.count

            return InboxForeignSenderCandidate(
                senderAddress: norm,
                senderName: displayName,
                primaryLanguage: primaryLang,
                messageCount: msgs.count,
                unreadCount: unread,
                vipCount: vip,
                sampleSubject: newest.subject,
                sampleMessageId: newest.id,
                currentAutoTranslate: pref?.autoTranslate
            )
        }
        .sorted { lhs, rhs in
            if lhs.messageCount != rhs.messageCount { return lhs.messageCount > rhs.messageCount }
            if lhs.unreadCount != rhs.unreadCount { return lhs.unreadCount > rhs.unreadCount }
            if lhs.vipCount != rhs.vipCount { return lhs.vipCount > rhs.vipCount }
            return lhs.senderAddress < rhs.senderAddress
        }
        .prefix(maxForeignSenders)
        .map { $0 }

        return InboxLanguageCensus(
            totalCount: totalCount,
            targetLanguage: targetLanguage,
            nativeLanguage: nativeLang,
            foreignCount: foreignMessages.count,
            distinctLanguageCount: buckets.count,
            buckets: buckets,
            foreignSenders: foreignSenders,
            foreignMessageIds: prioritizedForeign.map(\.id),
            detectedLanguagesByMessageId: langByMessageId
        )
    }

    public static func sortMessagesByPriority(
        _ messages: [MessageSummary],
        senderPreferencesByAddress: [String: SenderPreference] = [:]
    ) -> [MessageSummary] {
        messages.sorted { lhs, rhs in
            let lScore = priorityScore(lhs, senderPreferencesByAddress: senderPreferencesByAddress)
            let rScore = priorityScore(rhs, senderPreferencesByAddress: senderPreferencesByAddress)
            if lScore != rScore { return lScore > rScore }
            return lhs.dateTs > rhs.dateTs
        }
    }

    private static func priorityScore(
        _ msg: MessageSummary,
        senderPreferencesByAddress: [String: SenderPreference]
    ) -> Int {
        let norm = SenderPreference.normalizedAddress(msg.from.address)
        let isVip = msg.isVip || senderPreferencesByAddress[norm]?.isVip == true
        var score = 0
        if !msg.isRead { score += 40 }
        if isVip { score += 30 }
        if msg.needsReply { score += 20 }
        if msg.isStarred { score += 10 }
        return score
    }

    // MARK: - AI Cross-Language Pulse Prompt & Parser

    public static func buildPulsePrompt(
        census: InboxLanguageCensus,
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (system: String, prompt: String) {
        let byId = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
        let prioritized = census.foreignMessageIds
            .prefix(maxPulseMessages)
            .compactMap { byId[$0] }

        let targetLabel = "\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))"
        let uiLangHint = localeCode.lowercased().hasPrefix("zh") ? "Simplified Chinese (zh-CN)" : "English"

        let system = """
        You are an executive cross-language email triage analyst inside Plume Mail.
        Analyze the foreign-language emails in the user's inbox and return STRICT JSON ONLY (no markdown, no explanation).
        Every highlight MUST reference an exact `message_id` from the provided list, and every sender policy tip MUST reference an exact `sender_address` from the provided list.
        Write `executive_headline`, `executive_summary`, `title_bilingual`, `summary_bilingual`, `recommended_action`, and `rationale` primarily in \(targetLabel) (UI locale: \(uiLangHint)), preserving key original foreign terms in parentheses where helpful.
        """

        var emailLines: [String] = []
        for msg in prioritized {
            let lang = census.detectedLanguagesByMessageId[msg.id]?.isoCode ?? "other"
            let flags = [
                msg.isRead ? "read" : "UNREAD",
                msg.isVip ? "VIP" : nil,
                msg.needsReply ? "NEEDS_REPLY" : nil,
                "cat:\(msg.category.rawValue)"
            ].compactMap { $0 }.joined(separator: ",")
            let cleanSubject = sanitizeSingleLine(msg.subject, limit: 140)
            let cleanSnippet = sanitizeSingleLine(msg.snippet, limit: 220)
            let senderAddr = SenderPreference.normalizedAddress(msg.from.address)
            emailLines.append(
                "- message_id: \(msg.id) | lang: \(lang) | from: \(msg.from.displayLabel) <\(senderAddr)> | flags: [\(flags)] | subject: \(cleanSubject) | snippet: \(cleanSnippet)"
            )
        }

        var senderLines: [String] = []
        for sender in census.foreignSenders.prefix(8) {
            let status = switch sender.currentAutoTranslate {
            case true: "always"
            case false: "never"
            default: "unset"
            }
            senderLines.append(
                "- sender_address: \(sender.senderAddress) | name: \(sender.senderName) | lang: \(sender.primaryLanguage.isoCode) | count: \(sender.messageCount) | unread: \(sender.unreadCount) | current_rule: \(status)"
            )
        }

        let prompt = """
        Target user language: \(targetLabel)
        Inbox summary: total=\(census.totalCount), foreign=\(census.foreignCount), languages=\(census.buckets.map { "\($0.language.badgeCode):\($0.count)" }.joined(separator: ", "))

        Foreign emails (prioritized, max \(maxPulseMessages)):
        \(emailLines.isEmpty ? "(none)" : emailLines.joined(separator: "\n"))

        Frequent foreign senders:
        \(senderLines.isEmpty ? "(none)" : senderLines.joined(separator: "\n"))

        Output strict JSON matching this schema:
        {
          "executive_headline": "Concise 1-line summary of foreign inbox pulse",
          "executive_summary": "2-3 sentence synthesis across languages with priorities",
          "highlights": [
            {
              "message_id": "<exact message_id from input>",
              "language_code": "<iso code e.g. en, ja, de, fr, es, ko, zh-Hans>",
              "sender_label": "<sender name or address>",
              "title_bilingual": "Translated concise title (with key original phrase if useful)",
              "summary_bilingual": "1-2 sentence bilingual takeaway",
              "urgency": "urgent | action | fyi",
              "recommended_action": "Short concrete next step"
            }
          ],
          "sender_policy_tips": [
            {
              "sender_address": "<exact sender_address from input>",
              "recommended_auto_translate": true,
              "rationale": "Why Always Bilingual or Never Auto-Translate fits this sender"
            }
          ]
        }
        Include up to 6 highlights sorted by urgency, and up to 4 sender_policy_tips.
        """

        return (system: system, prompt: prompt)
    }

    public static func parsePulseResponse(
        _ rawText: String,
        validMessageIds: Set<String>
    ) -> InboxLanguagePulseResult? {
        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let dto = try? JSONDecoder().decode(RawPulseDTO.self, from: data) else {
            return nil
        }

        let headline = dto.resolvedHeadline.trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = dto.resolvedSummary.trimmingCharacters(in: .whitespacesAndNewlines)

        let highlights: [InboxLanguagePulseHighlight] = dto.resolvedHighlights.compactMap { item in
            let msgId = item.resolvedMessageId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !msgId.isEmpty, validMessageIds.contains(msgId) else { return nil }
            let title = item.resolvedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = item.resolvedSummary.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty || !body.isEmpty else { return nil }
            return InboxLanguagePulseHighlight(
                messageId: msgId,
                languageCode: item.resolvedLang.isEmpty ? "en" : item.resolvedLang,
                senderLabel: item.resolvedSender,
                titleBilingual: title.isEmpty ? body : title,
                summaryBilingual: body.isEmpty ? title : body,
                urgency: InboxLanguagePulseUrgency.from(raw: item.resolvedUrgency),
                recommendedAction: item.resolvedAction
            )
        }

        guard !headline.isEmpty || !highlights.isEmpty else { return nil }

        let tips: [InboxLanguageSenderPolicyTip] = dto.resolvedTips.compactMap { tip in
            let addr = SenderPreference.normalizedAddress(tip.resolvedSenderAddress)
            guard !addr.isEmpty else { return nil }
            return InboxLanguageSenderPolicyTip(
                senderAddress: addr,
                recommendedAutoTranslate: tip.resolvedAutoTranslate,
                rationale: tip.resolvedRationale
            )
        }

        return InboxLanguagePulseResult(
            executiveHeadline: headline.isEmpty ? summary : headline,
            executiveSummary: summary.isEmpty ? headline : summary,
            highlights: highlights,
            senderPolicyTips: tips,
            usedDemoFallback: false
        )
    }

    // MARK: - Demo Bilingual Pulse Generator

    public static func buildDemoPulse(
        census: InboxLanguageCensus,
        messages: [MessageSummary],
        localeCode: String
    ) -> InboxLanguagePulseResult {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let byId = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
        let foreignMessages = census.foreignMessageIds.compactMap { byId[$0] }

        if foreignMessages.isEmpty {
            let nativeName = census.nativeLanguage.localizedName(localeCode: localeCode)
            return InboxLanguagePulseResult(
                executiveHeadline: InboxLanguageRadarL10n.format(
                    "lang_radar.demo.headline_native",
                    localeCode: localeCode,
                    Int64(census.totalCount),
                    nativeName
                ),
                executiveSummary: InboxLanguageRadarL10n.string(
                    "lang_radar.demo.summary_native",
                    localeCode: localeCode
                ),
                highlights: [],
                senderPolicyTips: [],
                usedDemoFallback: true
            )
        }

        let demoRows = ListTranslationEngine.demoTranslations(
            for: Array(foreignMessages.prefix(maxPulseMessages)),
            target: census.targetLanguage
        )
        let demoById = Dictionary(uniqueKeysWithValues: demoRows.map { ($0.messageId, $0) })

        let highlights: [InboxLanguagePulseHighlight] = foreignMessages.prefix(6).map { msg in
            let lang = census.detectedLanguagesByMessageId[msg.id] ?? .en
            let urgency = heuristicUrgency(for: msg)
            let demoRow = demoById[msg.id]
            let translatedTitle = demoRow?.translatedSubject ?? msg.subject
            let translatedSnippet = demoRow?.translatedSnippet ?? msg.snippet
            let bilingualTitle = translatedTitle == msg.subject
                ? msg.subject
                : "\(translatedTitle) · \(msg.subject)"
            let actionKey: String = switch urgency {
            case .urgent:
                msg.otpCode != nil ? "lang_radar.demo.action_verify" : "lang_radar.demo.action_reply"
            case .actionNeeded:
                "lang_radar.demo.action_reply"
            case .fyi:
                "lang_radar.demo.action_fyi"
            }
            return InboxLanguagePulseHighlight(
                messageId: msg.id,
                languageCode: lang.isoCode,
                senderLabel: msg.from.displayLabel,
                titleBilingual: bilingualTitle,
                summaryBilingual: translatedSnippet.isEmpty ? msg.subject : translatedSnippet,
                urgency: urgency,
                recommendedAction: InboxLanguageRadarL10n.string(actionKey, localeCode: localeCode)
            )
        }

        let highPriorityCount = highlights.filter { $0.urgency != .fyi }.count
        let foreignLangCount = census.buckets.filter { $0.language != census.nativeLanguage }.count
        let headline = InboxLanguageRadarL10n.format(
            "lang_radar.demo.headline_foreign",
            localeCode: localeCode,
            Int64(census.foreignCount),
            Int64(max(1, foreignLangCount)),
            Int64(highPriorityCount)
        )
        let summary = InboxLanguageRadarL10n.string("lang_radar.demo.summary_foreign", localeCode: localeCode)

        let tips: [InboxLanguageSenderPolicyTip] = census.foreignSenders.prefix(4).map { sender in
            let sampleMsg = byId[sender.sampleMessageId]
            let isPromoOrNewsletter = sampleMsg?.category == .promotions || sampleMsg?.category == .newsletters
            let recommendAlways = !isPromoOrNewsletter && (sender.vipCount > 0 || sender.unreadCount > 0 || sender.messageCount >= 2)
            let langName = sender.primaryLanguage.localizedName(localeCode: isZh ? "zh-Hans" : "en")
            let rationale = recommendAlways
                ? InboxLanguageRadarL10n.format("lang_radar.demo.tip_always_reason", localeCode: localeCode, langName)
                : InboxLanguageRadarL10n.string("lang_radar.demo.tip_never_reason", localeCode: localeCode)
            return InboxLanguageSenderPolicyTip(
                senderAddress: sender.senderAddress,
                recommendedAutoTranslate: recommendAlways,
                rationale: rationale
            )
        }

        return InboxLanguagePulseResult(
            executiveHeadline: headline,
            executiveSummary: summary,
            highlights: highlights,
            senderPolicyTips: tips,
            usedDemoFallback: true
        )
    }

    // MARK: - Helpers

    private static func heuristicUrgency(for msg: MessageSummary) -> InboxLanguagePulseUrgency {
        let lower = "\(msg.subject) \(msg.snippet)".lowercased()
        let urgentMarkers = [
            "urgent", "action required", "verify", "failed", "ci -", "sign-off", "deadline",
            "验证码", "紧急", "失败", "验证", "确认"
        ]
        if msg.isVip || urgentMarkers.contains(where: { lower.contains($0) }) {
            return .urgent
        }
        if msg.needsReply || !msg.isRead {
            return .actionNeeded
        }
        return .fyi
    }

    private static func sanitizeSingleLine(_ text: String, limit: Int) -> String {
        let cleaned = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count > limit else { return cleaned }
        return String(cleaned.prefix(max(0, limit - 1))) + "…"
    }

    private static func extractJsonObject(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines)
            let stripped = lines.dropFirst().reversed().drop(while: {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```")
            }).reversed()
            text = stripped.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let firstBrace = text.firstIndex(of: "{"),
              let lastBrace = text.lastIndex(of: "}"),
              firstBrace <= lastBrace else {
            return nil
        }
        return String(text[firstBrace...lastBrace])
    }
}

// MARK: - Flexible JSON DTOs

private struct RawPulseDTO: Decodable {
    let executive_headline, executiveHeadline: String?
    let executive_summary, executiveSummary: String?
    let highlights: [RawPulseHighlightDTO]?
    let sender_policy_tips, senderPolicyTips: [RawSenderTipDTO]?

    var resolvedHeadline: String { executive_headline ?? executiveHeadline ?? "" }
    var resolvedSummary: String { executive_summary ?? executiveSummary ?? "" }
    var resolvedHighlights: [RawPulseHighlightDTO] { highlights ?? [] }
    var resolvedTips: [RawSenderTipDTO] { sender_policy_tips ?? senderPolicyTips ?? [] }
}

private struct RawPulseHighlightDTO: Decodable {
    let message_id, messageId: String?
    let language_code, languageCode: String?
    let sender_label, senderLabel: String?
    let title_bilingual, titleBilingual: String?
    let summary_bilingual, summaryBilingual: String?
    let urgency: String?
    let recommended_action, recommendedAction: String?

    var resolvedMessageId: String { message_id ?? messageId ?? "" }
    var resolvedLang: String { language_code ?? languageCode ?? "" }
    var resolvedSender: String { sender_label ?? senderLabel ?? "" }
    var resolvedTitle: String { title_bilingual ?? titleBilingual ?? "" }
    var resolvedSummary: String { summary_bilingual ?? summaryBilingual ?? "" }
    var resolvedUrgency: String { urgency ?? "fyi" }
    var resolvedAction: String { recommended_action ?? recommendedAction ?? "" }
}

private struct RawSenderTipDTO: Decodable {
    let sender_address, senderAddress: String?
    let recommended_auto_translate, recommendedAutoTranslate: Bool?
    let rationale: String?

    var resolvedSenderAddress: String { sender_address ?? senderAddress ?? "" }
    var resolvedAutoTranslate: Bool { recommended_auto_translate ?? recommendedAutoTranslate ?? true }
    var resolvedRationale: String { rationale ?? "" }
}
