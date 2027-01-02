import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Foundation language heuristic, `[SEG N]` batch subject codec, `ai.complete_text`
/// prompt/parser engine, and deterministic `--demo` / offline fallback generators for Menu Bar AI.
public enum MenuBarAiEngine: Sendable {
    public static let maxBatchSubjects = 10

    // MARK: - Language Detection & Tag Mapping

    public static func detectLanguageTag(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "EN" }

        if containsScalar(trimmed, in: [(0x3040, 0x309F), (0x30A0, 0x30FF)]) {
            return "JA"
        }
        if containsScalar(trimmed, in: [(0xAC00, 0xD7AF), (0x1100, 0x11FF)]) {
            return "KO"
        }

        var cjkCount = 0
        var latinCount = 0
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) {
                latinCount += 1
            }
        }
        if cjkCount >= 2 && cjkCount * 2 >= latinCount {
            return "ZH"
        }

        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) {
            return shortTag(for: detected)
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return "ZH"
        case .japanese: return "JA"
        case .korean: return "KO"
        case .german: return "DE"
        case .french: return "FR"
        case .spanish: return "ES"
        default:
            return cjkCount >= 2 ? "ZH" : "EN"
        }
    }

    public static func shortTag(for code: String) -> String {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-") { return "ZH" }
        if norm == "ja" || norm.hasPrefix("ja-") { return "JA" }
        if norm == "ko" || norm.hasPrefix("ko-") { return "KO" }
        if norm == "de" || norm.hasPrefix("de-") { return "DE" }
        if norm == "fr" || norm.hasPrefix("fr-") { return "FR" }
        if norm == "es" || norm.hasPrefix("es-") { return "ES" }
        return "EN"
    }

    public static func targetTag(for target: TranslationTargetLanguage) -> String {
        shortTag(for: target.rawValue)
    }

    public static func translationTargetLanguage(forTag tag: String) -> TranslationTargetLanguage {
        switch tag.uppercased() {
        case "ZH": return .zhHans
        case "JA": return .ja
        case "KO": return .ko
        case "DE": return .de
        case "FR": return .fr
        case "ES": return .es
        default: return .en
        }
    }

    public static func languageLabel(forTag tag: String, localeCode: String) -> String {
        let upper = tag.uppercased()
        return MenuBarAiL10n.string("menubar.ai.lang.\(upper)", localeCode: localeCode)
    }

    public static func isForeign(text: String, relativeTo target: TranslationTargetLanguage) -> Bool {
        let clean = normalizeSingleLine(text)
        guard !clean.isEmpty else { return false }
        let sourceTag = detectLanguageTag(for: clean)
        return sourceTag != targetTag(for: target)
    }

    // MARK: - Cache Keys & Serialization

    public static func subjectCacheKey(
        messageId: String,
        targetTag: String,
        subject: String
    ) -> String {
        let normalizedSubject = normalizeSingleLine(subject)
        let hashHex = String(format: "%016llx", fnv1a64(normalizedSubject))
        return "menubar_subj_v1:\(messageId):\(targetTag.uppercased()):\(hashHex)"
    }

    public static func encodeCachedRowTranslation(_ row: MenuBarAiRowTranslation) -> String? {
        guard let data = try? JSONEncoder().encode(row) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCachedRowTranslation(from json: String) -> MenuBarAiRowTranslation? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(MenuBarAiRowTranslation.self, from: data)
    }

    // MARK: - Batch `[SEG N]` Subject Translation

    public struct BatchSegmentMapping: Sendable, Equatable {
        public let messageId: String
        public let sourceTag: String
        public let originalSubject: String
    }

    public static func buildBatchTranslatePayload(
        items: [(messageId: String, subject: String, sourceTag: String)]
    ) -> (payload: String, indexMap: [Int: BatchSegmentMapping]) {
        var lines: [String] = []
        var indexMap: [Int: BatchSegmentMapping] = [:]
        var idx = 0

        for item in items.prefix(maxBatchSubjects) {
            let clean = normalizeSingleLine(item.subject)
            guard !clean.isEmpty else { continue }
            lines.append("[SEG \(idx)] \(clean)")
            indexMap[idx] = BatchSegmentMapping(
                messageId: item.messageId,
                sourceTag: item.sourceTag,
                originalSubject: clean
            )
            idx += 1
        }

        return (lines.joined(separator: "\n"), indexMap)
    }

    public static func parseBatchTranslateResult(
        _ rawPayload: String,
        indexMap: [Int: BatchSegmentMapping],
        targetTag: String
    ) -> [MenuBarAiRowTranslation] {
        guard !indexMap.isEmpty else { return [] }
        var decoded = EmailHtmlTranslator.decodeAiSegmentPayload(
            rawPayload,
            allowedIndices: Set(indexMap.keys)
        )

        if decoded.isEmpty && indexMap.count == 1, let onlyKey = indexMap.keys.first {
            let fallbackLine = normalizeSingleLine(rawPayload)
            if !fallbackLine.isEmpty {
                decoded[onlyKey] = fallbackLine
            }
        }

        var rows: [MenuBarAiRowTranslation] = []
        rows.reserveCapacity(decoded.count)
        for segIdx in indexMap.keys.sorted() {
            guard let mapping = indexMap[segIdx],
                  let translated = decoded[segIdx].map(normalizeSingleLine),
                  !translated.isEmpty else {
                continue
            }
            rows.append(
                MenuBarAiRowTranslation(
                    messageId: mapping.messageId,
                    sourceLanguageTag: mapping.sourceTag,
                    targetLanguageTag: targetTag,
                    translatedSubject: translated,
                    isFromCache: false
                )
            )
        }
        return rows
    }

    // MARK: - Micro-Digest Prompt & Parser

    public static func buildMicroDigestPrompt(
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        vipAddresses: Set<String>
    ) -> (system: String, prompt: String) {
        let outputLangName = targetLanguage.nativeName
        let system = """
        You are Plume Mail's Menu Bar triage assistant. Summarize a compact unread/priority burst concisely.
        Always respond in \(outputLangName) (\(targetLanguage.rawValue)) and output ONLY valid JSON matching the requested schema.
        Preserve exact IDs, amounts, dates, and codes verbatim. Do not invent facts.
        """

        let normalizedVips = Set(vipAddresses.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let itemsText = messages.prefix(8).enumerated().map { idx, msg -> String in
            let isVip = msg.isVip || normalizedVips.contains(msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            let flags = [
                msg.isRead ? "read" : "unread",
                isVip ? "VIP" : nil,
                msg.needsReply ? "needs_reply" : nil,
                msg.otpCode != nil ? "has_otp" : nil
            ].compactMap { $0 }.joined(separator: ",")
            let snippet = normalizeSingleLine(String(msg.snippet.prefix(140)))
            return """
            \(idx + 1). id="\(msg.id)" | from="\(msg.from.displayLabel) <\(msg.from.address)>" | flags=[\(flags)] | subject="\(normalizeSingleLine(msg.subject))" | snippet="\(snippet)"
            """
        }.joined(separator: "\n")

        let prompt = """
        Analyze these Menu Bar emails (UI locale: \(localeCode)):
        \(itemsText.isEmpty ? "(no messages)" : itemsText)

        Return strictly:
        {
          "headline": "<max 10 words headline in \(outputLangName)>",
          "summary": "<1-2 concise sentences summarizing key priorities in \(outputLangName)>",
          "urgent_count": <integer count of high-priority items>,
          "top_pick_message_id": "<exact id from the list above, or null>",
          "top_pick_reason": "<short 1-sentence reason in \(outputLangName)>",
          "urgency": "high" | "medium" | "low"
        }
        """
        return (system, prompt)
    }

    public static func parseMicroDigestResponse(
        _ rawText: String,
        messages: [MessageSummary],
        targetLanguage: MenuBarAiTargetLanguage,
        resolvedTarget: TranslationTargetLanguage,
        localeCode: String,
        vipAddresses: Set<String>
    ) -> MenuBarAiMicroDigest {
        let fallback = buildFallbackMicroDigest(
            messages: messages,
            targetLanguage: targetLanguage,
            resolvedTarget: resolvedTarget,
            localeCode: localeCode,
            vipAddresses: vipAddresses,
            isDemo: false
        )

        guard let json = extractJsonObject(from: rawText),
              let data = json.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawMicroDigestPayload.self, from: data) else {
            return fallback
        }

        let matchedPick = raw.topPickMessageId.flatMap { pickId in
            messages.first(where: { $0.id == pickId })
        } ?? messages.first(where: { $0.id == fallback.topPickMessageId })

        return MenuBarAiMicroDigest(
            headline: nonEmpty(raw.headline) ?? fallback.headline,
            summary: nonEmpty(raw.summary) ?? fallback.summary,
            urgentCount: max(0, raw.urgentCount ?? fallback.urgentCount),
            topPickMessageId: matchedPick?.id ?? fallback.topPickMessageId,
            topPickSender: matchedPick?.from.displayLabel ?? fallback.topPickSender,
            topPickSubject: matchedPick?.subject ?? fallback.topPickSubject,
            topPickReason: nonEmpty(raw.topPickReason) ?? fallback.topPickReason,
            urgency: MenuBarAiPriorityUrgency.parse(raw.urgency) ?? fallback.urgency,
            targetLanguage: targetLanguage,
            isAiGenerated: true,
            isDemo: false,
            generatedAt: Date()
        )
    }

    // MARK: - Quick Cross-Language Reply Prompt & Parser

    public static func buildQuickReplyPrompt(
        message: MessageSummary,
        bodyExcerpt: String?,
        senderLanguageTag: String,
        userLanguage: TranslationTargetLanguage,
        tone: MenuBarAiReplyTone,
        intent: String,
        glossary: [TranslationGlossaryEntry]
    ) -> (system: String, prompt: String) {
        let replyTarget = translationTargetLanguage(forTag: senderLanguageTag)
        let replyLangName = replyTarget.nativeName
        let system = """
        You are Plume Mail's cross-language executive reply assistant.
        Draft a concise, natural email reply strictly in \(replyLangName) (\(replyTarget.rawValue)) to match the sender's language.
        Preserve exact dates, times, numbers, amounts, and IDs. Never include placeholders like [Your Name].
        Output ONLY valid JSON.
        """

        let cleanIntent = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        let excerpt = normalizeSingleLine(String((bodyExcerpt ?? message.snippet).prefix(380)))
        let glossaryLines = glossary
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(20)
            .map { entry -> String in
                let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
                let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
                return (entry.preserveOriginal || tgt.isEmpty) ? "- Keep \"\(src)\" verbatim" : "- Translate \"\(src)\" as \"\(tgt)\""
            }
            .joined(separator: "\n")

        let prompt = """
        Sender: \(message.from.displayLabel) <\(message.from.address)>
        Original Subject: \(normalizeSingleLine(message.subject))
        Context Excerpt: \(excerpt.isEmpty ? "(none)" : excerpt)
        User Intent (user native language \(userLanguage.nativeName)): \(cleanIntent.isEmpty ? "Acknowledge receipt cleanly and confirm next step" : cleanIntent)
        Requested Tone: \(tone.rawValue)
        Target Reply Language: \(replyLangName) (\(replyTarget.rawValue))
        \(glossaryLines.isEmpty ? "" : "Glossary Rules:\n\(glossaryLines)")

        Return strictly:
        {
          "subject": "<reply subject starting with Re: or localized equivalent in \(replyLangName)>",
          "body": "<2-4 sentence ready-to-send email body in \(replyLangName), without signature block>"
        }
        """
        return (system, prompt)
    }

    public static func parseQuickReplyResponse(
        _ rawText: String,
        message: MessageSummary,
        senderLanguageTag: String
    ) -> (subject: String, body: String)? {
        guard let json = extractJsonObject(from: rawText),
              let data = json.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawQuickReplyPayload.self, from: data),
              let body = nonEmpty(raw.body) else {
            return nil
        }
        let defaultSubj = senderLanguageTag == "ZH"
            ? (message.subject.hasPrefix("回复：") ? message.subject : "回复：\(message.subject)")
            : (message.subject.lowercased().hasPrefix("re:") ? message.subject : "Re: \(message.subject)")
        return (subject: nonEmpty(raw.subject) ?? defaultSubj, body: body)
    }

    // MARK: - Deterministic `--demo` & Offline Fallbacks

    public static func buildFallbackRowTranslations(
        messages: [MessageSummary],
        targetLanguage: TranslationTargetLanguage
    ) -> [MenuBarAiRowTranslation] {
        let targetTag = targetTag(for: targetLanguage)
        var results: [MenuBarAiRowTranslation] = []

        for msg in messages {
            guard isForeign(text: msg.subject, relativeTo: targetLanguage) else { continue }
            let sourceTag = detectLanguageTag(for: msg.subject)
            let translated = demoSubject(for: msg, targetLanguage: targetLanguage)
                ?? genericBilingualSubject(msg.subject, sourceTag: sourceTag, targetLanguage: targetLanguage)
            results.append(
                MenuBarAiRowTranslation(
                    messageId: msg.id,
                    sourceLanguageTag: sourceTag,
                    targetLanguageTag: targetTag,
                    translatedSubject: translated,
                    isFromCache: false
                )
            )
        }
        return results
    }

    public static func buildFallbackMicroDigest(
        messages: [MessageSummary],
        targetLanguage: MenuBarAiTargetLanguage,
        resolvedTarget: TranslationTargetLanguage,
        localeCode: String,
        vipAddresses: Set<String>,
        isDemo: Bool
    ) -> MenuBarAiMicroDigest {
        let outLocale = resolvedTarget == .zhHans ? "zh-Hans" : (resolvedTarget == .en ? "en" : localeCode)
        guard !messages.isEmpty else {
            return MenuBarAiMicroDigest(
                headline: MenuBarAiL10n.string("menubar.ai.digest.empty_headline", localeCode: outLocale),
                summary: MenuBarAiL10n.string("menubar.ai.digest.empty_summary", localeCode: outLocale),
                urgentCount: 0,
                topPickMessageId: nil,
                topPickSender: nil,
                topPickSubject: nil,
                topPickReason: nil,
                urgency: .low,
                targetLanguage: targetLanguage,
                isAiGenerated: false,
                isDemo: isDemo
            )
        }

        let normalizedVips = Set(vipAddresses.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let ranked = messages.sorted { lhs, rhs in
            priorityScore(lhs, vips: normalizedVips) > priorityScore(rhs, vips: normalizedVips)
        }
        let topPick = ranked.first!
        let urgentItems = ranked.filter { priorityScore($0, vips: normalizedVips) >= 40 }
        let urgentCount = max(urgentItems.count, (topPick.isVip || topPick.needsReply) ? 1 : 0)
        let urgency: MenuBarAiPriorityUrgency = urgentCount >= 2 ? .high : (urgentCount == 1 ? .medium : .low)

        let headline = urgentCount > 0
            ? MenuBarAiL10n.format("menubar.ai.digest.fallback.headline_many", localeCode: outLocale, Int64(messages.count), Int64(urgentCount))
            : MenuBarAiL10n.format("menubar.ai.digest.fallback.headline_calm", localeCode: outLocale, Int64(messages.count))

        let hasVip = ranked.contains { $0.isVip || normalizedVips.contains($0.from.address.lowercased()) }
        let summary = MenuBarAiL10n.string(
            hasVip ? "menubar.ai.digest.fallback.summary_vip" : "menubar.ai.digest.fallback.summary_normal",
            localeCode: outLocale
        )

        let reasonKey: String = {
            if topPick.isVip || normalizedVips.contains(topPick.from.address.lowercased()) {
                return "menubar.ai.digest.fallback.reason_vip"
            }
            if topPick.needsReply {
                return "menubar.ai.digest.fallback.reason_reply"
            }
            let lower = topPick.subject.lowercased()
            if lower.contains("verify") || lower.contains("failed") || lower.contains("alert") || lower.contains("异常") {
                return "menubar.ai.digest.fallback.reason_security"
            }
            return "menubar.ai.digest.fallback.reason_latest"
        }()

        return MenuBarAiMicroDigest(
            headline: headline,
            summary: summary,
            urgentCount: urgentCount,
            topPickMessageId: topPick.id,
            topPickSender: topPick.from.displayLabel,
            topPickSubject: topPick.subject,
            topPickReason: MenuBarAiL10n.string(reasonKey, localeCode: outLocale),
            urgency: urgency,
            targetLanguage: targetLanguage,
            isAiGenerated: false,
            isDemo: isDemo
        )
    }

    public static func buildFallbackQuickReply(
        message: MessageSummary,
        senderLanguageTag: String,
        userLanguage: TranslationTargetLanguage,
        tone: MenuBarAiReplyTone,
        intent: String,
        isDemo: Bool
    ) -> MenuBarAiQuickReplyDraft {
        let tag = senderLanguageTag.uppercased()
        let replyTarget = translationTargetLanguage(forTag: tag)
        let senderName = message.from.displayLabel
        let cleanSubject = normalizeSingleLine(message.subject)
        let cleanIntent = intent.trimmingCharacters(in: .whitespacesAndNewlines)

        let replySubject: String = tag == "ZH"
            ? (cleanSubject.hasPrefix("回复：") ? cleanSubject : "回复：\(cleanSubject)")
            : (cleanSubject.lowercased().hasPrefix("re:") ? cleanSubject : "Re: \(cleanSubject)")

        let replyBody = templateReplyBody(
            senderName: senderName,
            subject: cleanSubject,
            targetTag: tag,
            tone: tone,
            intent: cleanIntent
        )

        let userTag = targetTag(for: userLanguage)
        let backTranslation: String?
        if tag != userTag {
            backTranslation = templateReplyBody(
                senderName: senderName,
                subject: cleanSubject,
                targetTag: userTag,
                tone: tone,
                intent: cleanIntent
            )
        } else {
            backTranslation = nil
        }

        return MenuBarAiQuickReplyDraft(
            messageId: message.id,
            senderLanguageTag: tag,
            senderLanguageLabel: replyTarget.nativeName,
            tone: tone,
            replySubject: replySubject,
            replyBody: replyBody,
            backTranslation: backTranslation,
            backTranslationLanguageTag: backTranslation == nil ? nil : userTag,
            isAiGenerated: false,
            isDemo: isDemo
        )
    }

    // MARK: - Private Helpers

    private static func priorityScore(_ msg: MessageSummary, vips: Set<String>) -> Int {
        var score = msg.isRead ? 0 : 20
        if msg.isVip || vips.contains(msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
            score += 40
        }
        if msg.needsReply { score += 30 }
        let lower = msg.subject.lowercased()
        if lower.contains("urgent") || lower.contains("failed") || lower.contains("verify") || lower.contains("异常") || lower.contains("紧急") {
            score += 25
        }
        return score
    }

    private static func templateReplyBody(
        senderName: String,
        subject: String,
        targetTag: String,
        tone: MenuBarAiReplyTone,
        intent: String
    ) -> String {
        let hasIntent = !intent.isEmpty
        switch targetTag {
        case "ZH":
            let greeting = tone == .formal ? "\(senderName) 您好：" : "Hi \(senderName)，"
            let core = hasIntent
                ? "已收到您关于「\(subject)」的邮件。针对此事（\(intent)），我已确认并同步安排处理。"
                : "已收到您关于「\(subject)」的邮件，我已确认详情并会在今天内进一步跟进。"
            let closing = tone == .concise ? "谢谢！" : (tone == .formal ? "此致\n敬礼" : "感谢沟通，保持联系！")
            return "\(greeting)\n\n\(core)\n\n\(closing)"

        case "JA":
            let greeting = "\(senderName)様\n\nお世話になっております。"
            let core = hasIntent
                ? "「\(subject)」の件、ご連絡ありがとうございます。（\(intent)）の方向で対応いたします。"
                : "「\(subject)」につきまして確かに拝受いたしました。内容を確認のうえ、本日中に改めてご連絡いたします。"
            return "\(greeting)\n\n\(core)\n\n引き続きよろしくお願いいたします。"

        case "KO":
            let core = hasIntent
                ? "'\(subject)' 메일 잘 받았습니다. (\(intent)) 기준으로 확인 후 진행하겠습니다."
                : "'\(subject)' 메일 잘 받았습니다. 내용 확인 후 오늘 중으로 다시 회신드리겠습니다."
            return "안녕하세요 \(senderName)님,\n\n\(core)\n\n감사합니다."

        case "DE":
            let greeting = tone == .formal ? "Guten Tag \(senderName)," : "Hallo \(senderName),"
            let core = hasIntent
                ? "vielen Dank für Ihre Nachricht zu „\(subject)“. Wie gewünscht (\(intent)), kümmere ich mich direkt darum."
                : "vielen Dank für Ihre Nachricht zu „\(subject)“. Ich prüfe die Details und melde mich in Kürze zurück."
            let closing = tone == .formal ? "Viele Grüße" : "Danke und beste Grüße"
            return "\(greeting)\n\n\(core)\n\n\(closing)"

        case "FR":
            let greeting = tone == .formal ? "Bonjour \(senderName)," : "Bonjour \(senderName),"
            let core = hasIntent
                ? "Merci pour votre message concernant « \(subject) ». C'est bien noté (\(intent)), je m'en occupe."
                : "Merci pour votre message concernant « \(subject) ». Je vérifie cela et reviens vers vous rapidement."
            let closing = tone == .formal ? "Cordialement," : "Merci et à très vite,"
            return "\(greeting)\n\n\(core)\n\n\(closing)"

        default:
            let greeting = tone == .formal ? "Hello \(senderName)," : "Hi \(senderName),"
            let core = hasIntent
                ? "Thanks for your note regarding \"\(subject)\". Confirming on my side (\(intent)) — I'll follow up with any updates shortly."
                : "Thanks for reaching out about \"\(subject)\". I've received this and am reviewing the details now, and will follow up shortly."
            let closing = tone == .concise ? "Best," : (tone == .warm ? "Thanks again!" : "Best regards,")
            return "\(greeting)\n\n\(core)\n\n\(closing)"
        }
    }

    private static func demoSubject(for message: MessageSummary, targetLanguage: TranslationTargetLanguage) -> String? {
        if let first = ListTranslationEngine.demoTranslations(for: [message], target: targetLanguage).first {
            return first.translatedSubject
        }
        return nil
    }

    private static func genericBilingualSubject(
        _ subject: String,
        sourceTag: String,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        switch targetLanguage {
        case .zhHans:
            return "[\(sourceTag) 译] \(subject)"
        case .en:
            return "[\(sourceTag) Tr.] \(subject)"
        default:
            return "[\(sourceTag)] \(subject)"
        }
    }

    private static func extractJsonObject(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            return nil
        }
        return String(text[start...end])
    }

    private static func normalizeSingleLine(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func containsScalar(_ text: String, in ranges: [(UInt32, UInt32)]) -> Bool {
        text.unicodeScalars.contains { scalar in
            ranges.contains { scalar.value >= $0.0 && scalar.value <= $0.1 }
        }
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return hash
    }
}

private struct RawMicroDigestPayload: Decodable {
    let headline: String?
    let summary: String?
    let urgentCount: Int?
    let topPickMessageId: String?
    let topPickReason: String?
    let urgency: String?

    enum CodingKeys: String, CodingKey {
        case headline, summary, urgency
        case urgentCount = "urgent_count"
        case topPickMessageId = "top_pick_message_id"
        case topPickReason = "top_pick_reason"
    }
}

private struct RawQuickReplyPayload: Decodable {
    let subject: String?
    let body: String?
}
