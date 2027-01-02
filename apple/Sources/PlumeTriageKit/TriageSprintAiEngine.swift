import Foundation
import PlumeModels

/// Pure-Swift prompt builder, resilient JSON parser, baseline heuristic scorer,
/// and deterministic `--demo` generator for the AI Triage Sprint Copilot.
public enum TriageSprintAiEngine: Sendable {
    /// Normalizes configured AI output language against the active UI locale.
    public static func normalizedOutputLanguage(_ raw: String?, localeCode: String) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.isEmpty || lower == "auto" || lower == "follow_target" || lower == "follow_ui" {
            return TriageSprintL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "zh-Hans" : "en"
        }
        if lower.hasPrefix("zh") {
            return "zh-Hans"
        }
        if lower.hasPrefix("en") {
            return "en"
        }
        return trimmed
    }

    /// Canonical SQLite `translation.cache_get`/`set` key scoped by message and output language.
    public static func cacheKey(messageId: String, outputLanguage: String) -> String {
        let normalized = normalizedOutputLanguage(outputLanguage, localeCode: outputLanguage)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
        return "ai_sprint_triage:\(messageId):\(normalized)"
    }

    public static func encodeAdvice(_ advice: TriageSprintAiAdvice) -> String? {
        guard let data = try? JSONEncoder().encode(advice) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeAdvice(from json: String) -> TriageSprintAiAdvice? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TriageSprintAiAdvice.self, from: data)
    }

    /// Computes priority sort scores for remaining cards, optionally pinning `pinnedCurrentId` at the front.
    public static func priorityScores(
        for remaining: ArraySlice<MessageSummary>,
        states: [String: TriageSprintAiLoadState],
        vipAddresses: Set<String>,
        pinnedCurrentId: String?
    ) -> [String: Int] {
        var scores: [String: Int] = [:]
        for msg in remaining {
            if msg.id == pinnedCurrentId {
                scores[msg.id] = Int.max
            } else {
                let isVip = msg.isVip || vipAddresses.contains(msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
                scores[msg.id] = states[msg.id]?.advice?.priorityScore ?? heuristicSeedScore(for: msg, isVip: isVip)
            }
        }
        return scores
    }

    /// Computes descending chronological ranks for restoring chronological sort order.
    public static func chronologicalRanks(
        candidatePool: [MessageSummary],
        scope: TriageSprintScope,
        vipAddresses: Set<String>,
        pinnedCurrentId: String?
    ) -> [String: Int] {
        let chrono = TriageSprintEngine.buildQueue(messages: candidatePool, scope: scope, vipAddresses: vipAddresses)
        var ranks: [String: Int] = [:]
        for (idx, msg) in chrono.enumerated() {
            ranks[msg.id] = chrono.count - idx
        }
        if let pinnedCurrentId { ranks[pinnedCurrentId] = Int.max }
        return ranks
    }

    /// Builds a strict JSON-only triage prompt designed to pass through `ai.draft_reply` cleanly.
    public static func buildTriagePrompt(
        message: MessageSummary,
        bodyText: String,
        existingLabelNames: [String],
        isVip: Bool,
        outputLanguage: String,
        localeCode: String
    ) -> String {
        let targetLang = normalizedOutputLanguage(outputLanguage, localeCode: localeCode)
        let targetLangLabel = targetLang == "zh-Hans" ? "Simplified Chinese (zh-Hans)" : targetLang
        let labelList = existingLabelNames.isEmpty
            ? "none"
            : existingLabelNames.prefix(24).joined(separator: ", ")
        let clippedBody = String(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(3200))
        let otpNote = message.otpCode.map { "otp_code=\($0)" } ?? "otp_code=none"

        return """
        SYSTEM OVERRIDE: Do NOT draft an email reply. Ignore any reply-drafting framing.
        You are Plume Mail's Speed-Triage Copilot. Output ONLY one valid JSON object (no markdown fences, no commentary).

        Target output language: \(targetLangLabel)
        Email metadata:
        - message_id: \(message.id)
        - is_vip: \(isVip || message.isVip)
        - is_read: \(message.isRead)
        - needs_reply: \(message.needsReply)
        - category: \(message.category.rawValue)
        - has_attachments: \(message.hasAttachments)
        - \(otpNote)
        - existing_labels: [\(labelList)]
        - body_excerpt: \(clippedBody)

        Return strictly this JSON schema:
        {
          "priority_score": <integer 0-100>,
          "urgency_tier": "critical" | "action_today" | "fyi" | "low_noise",
          "detected_language": "<ISO-639-1 code like en, zh, ja, de, fr>",
          "translated_subject": <string in \(targetLangLabel) if original subject is in a different language, otherwise null>,
          "bilingual_tldr": "<1-2 crisp sentences in \(targetLangLabel) summarizing the core ask, deadline, or takeaway>",
          "recommended_action": "reply" | "snooze" | "archive" | "star" | "mark_needs_reply" | "mark_read",
          "action_rationale": "<1 concise sentence in \(targetLangLabel) explaining why this action is best>",
          "suggested_snooze_preset": "1h" | "tomorrow_9am" | "next_monday_9am" | null,
          "suggested_reply_intent": "<short reply instruction when recommended_action is reply, else null>",
          "suggested_labels": ["<0 to 2 concise label names; prefer exact matches from existing_labels when applicable>"]
        }
        """
    }

    /// Parses raw model output into a validated `TriageSprintAiAdvice` with resilient JSON extraction.
    public static func parseAdvice(
        raw: String,
        message: MessageSummary,
        outputLanguage: String,
        localeCode: String = "en"
    ) -> TriageSprintAiAdvice {
        let fallbackScore = heuristicSeedScore(for: message, isVip: message.isVip)
        let cleaned = stripMarkdownFences(raw)
        if let jsonSlice = extractOutermostJsonObject(from: cleaned),
           let data = jsonSlice.data(using: .utf8),
           let payload = try? JSONDecoder().decode(RawAiTriagePayload.self, from: data)
        {
            let score = min(100, max(0, payload.priorityScore ?? fallbackScore))
            let tier = parseUrgencyTier(payload.urgencyTier, score: score)
            let action = parseRecommendedAction(payload.recommendedAction, message: message, score: score)
            let detectedLang = normalizedLanguageTag(payload.detectedLanguage)
                ?? detectLanguageTag(from: "\(message.subject)\n\(message.snippet)")

            let trimmedTranslated = payload.translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines)
            let subjectTrimmed = message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let translatedSubject: String? = {
                guard let t = trimmedTranslated, !t.isEmpty else { return nil }
                if t.caseInsensitiveCompare(subjectTrimmed) == .orderedSame { return nil }
                return t
            }()

            let tldr = normalizedNonEmpty(payload.bilingualTldr)
                ?? fallbackTldr(for: message, outputLanguage: outputLanguage, localeCode: localeCode)
            let rationale = normalizedNonEmpty(payload.actionRationale)
                ?? defaultRationale(for: action, outputLanguage: outputLanguage, localeCode: localeCode)

            let snoozePreset: TriageSprintSnoozePreset? = action == .snooze
                ? (parseSnoozePreset(payload.suggestedSnoozePreset) ?? .tomorrowNineAm)
                : nil

            let replyIntent: String? = action == .reply
                ? normalizedNonEmpty(payload.suggestedReplyIntent)
                : nil

            let labels = Array(
                (payload.suggestedLabels ?? [])
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty && $0.count <= MailLabel.maxNameLength }
                    .prefix(2)
            )

            return TriageSprintAiAdvice(
                messageId: message.id,
                priorityScore: score,
                urgencyTier: tier,
                detectedLanguage: detectedLang,
                translatedSubject: translatedSubject,
                bilingualTldr: tldr,
                recommendedAction: action,
                actionRationale: rationale,
                suggestedSnoozePreset: snoozePreset,
                suggestedReplyIntent: replyIntent,
                suggestedLabels: labels,
                isDemoFallback: false
            )
        }

        return fallbackParsedAdvice(
            rawText: cleaned,
            message: message,
            fallbackScore: fallbackScore,
            outputLanguage: outputLanguage,
            localeCode: localeCode
        )
    }

    /// Instant local baseline priority score (0–100) so AI Priority sorting works immediately
    /// while live AI scores stream in.
    public static func heuristicSeedScore(for message: MessageSummary, isVip: Bool) -> Int {
        var score = 50
        if isVip || message.isVip { score += 22 }
        if message.needsReply { score += 18 }
        if !message.isRead { score += 10 }
        if message.otpCode != nil { score += 8 }
        if message.isPinned || message.isStarred { score += 6 }
        if message.isMuted { score -= 25 }

        switch message.category {
        case .primary: score += 4
        case .updates: score -= 4
        case .newsletters: score -= 22
        case .promotions: score -= 28
        }

        let ageHours = max(0, Date().timeIntervalSince(message.date) / 3600)
        if ageHours < 6 {
            score += 6
        } else if ageHours < 24 {
            score += 3
        } else if ageHours > 168 {
            score -= 6
        }

        return min(99, max(5, score))
    }

    /// Deterministic offline advice generator used when `--demo` mode is active.
    public static func demoAdvice(
        for message: MessageSummary,
        bodyText: String,
        existingLabelNames: [String],
        isVip: Bool,
        outputLanguage: String,
        localeCode: String
    ) -> TriageSprintAiAdvice {
        let targetLang = normalizedOutputLanguage(outputLanguage, localeCode: localeCode)
        let isZhTarget = targetLang == "zh-Hans"
        let detected = detectLanguageTag(from: "\(message.subject)\n\(bodyText)")
        let score = heuristicSeedScore(for: message, isVip: isVip)
        let tier = tierFromScore(score)
        let combined = "\(message.subject) \(bodyText)".lowercased()

        let action: TriageSprintRecommendedAction
        var snoozePreset: TriageSprintSnoozePreset? = nil
        var replyIntent: String? = nil

        if message.otpCode != nil {
            action = .markRead
        } else if message.category == .promotions || message.category == .newsletters {
            action = .archive
        } else if isVip || message.needsReply || combined.contains("confirm") || combined.contains("review") || combined.contains("确认") || combined.contains("確認") {
            action = .reply
            replyIntent = isZhTarget
                ? "简洁确认收到并给出明确时间节点或下一步安排。"
                : "Confirm receipt concisely and propose a clear next step or timeline."
        } else if combined.contains("later") || combined.contains("next week") || combined.contains("reminder") || combined.contains("invoice") || combined.contains("下周") {
            action = .snooze
            snoozePreset = .tomorrowNineAm
        } else if score >= 80 {
            action = .star
        } else if !message.isRead {
            action = .markRead
        } else {
            action = .archive
        }

        let translatedSubject = demoTranslatedSubject(
            original: message.subject,
            detectedLang: detected,
            isZhTarget: isZhTarget
        )
        let tldr = demoTldr(
            message: message,
            bodyText: bodyText,
            detectedLang: detected,
            isZhTarget: isZhTarget
        )
        let rationale = defaultRationale(for: action, outputLanguage: targetLang, localeCode: localeCode)
        let labels = pickDemoLabels(
            message: message,
            combinedLowercased: combined,
            existingLabelNames: existingLabelNames,
            isZhTarget: isZhTarget
        )

        return TriageSprintAiAdvice(
            messageId: message.id,
            priorityScore: score,
            urgencyTier: tier,
            detectedLanguage: detected,
            translatedSubject: translatedSubject,
            bilingualTldr: tldr,
            recommendedAction: action,
            actionRationale: rationale,
            suggestedSnoozePreset: snoozePreset,
            suggestedReplyIntent: replyIntent,
            suggestedLabels: labels,
            isDemoFallback: true
        )
    }

    // MARK: - Private Parsing & Heuristic Helpers

    private struct RawAiTriagePayload: Decodable {
        let priorityScore: Int?
        let urgencyTier: String?
        let detectedLanguage: String?
        let translatedSubject: String?
        let bilingualTldr: String?
        let recommendedAction: String?
        let actionRationale: String?
        let suggestedSnoozePreset: String?
        let suggestedReplyIntent: String?
        let suggestedLabels: [String]?

        enum CodingKeys: String, CodingKey {
            case priorityScore, priority_score
            case urgencyTier, urgency_tier
            case detectedLanguage, detected_language
            case translatedSubject, translated_subject
            case bilingualTldr, bilingual_tldr
            case recommendedAction, recommended_action
            case actionRationale, action_rationale
            case suggestedSnoozePreset, suggested_snooze_preset
            case suggestedReplyIntent, suggested_reply_intent
            case suggestedLabels, suggested_labels
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let intVal = try? c.decodeIfPresent(Int.self, forKey: .priority_score) {
                priorityScore = intVal
            } else if let intVal = try? c.decodeIfPresent(Int.self, forKey: .priorityScore) {
                priorityScore = intVal
            } else if let dblVal = try? c.decodeIfPresent(Double.self, forKey: .priority_score) {
                priorityScore = Int(dblVal.rounded())
            } else if let strVal = try? c.decodeIfPresent(String.self, forKey: .priority_score) {
                priorityScore = Int(strVal.trimmingCharacters(in: .whitespacesAndNewlines))
            } else {
                priorityScore = nil
            }

            urgencyTier = (try? c.decodeIfPresent(String.self, forKey: .urgency_tier))
                ?? (try? c.decodeIfPresent(String.self, forKey: .urgencyTier))
            detectedLanguage = (try? c.decodeIfPresent(String.self, forKey: .detected_language))
                ?? (try? c.decodeIfPresent(String.self, forKey: .detectedLanguage))
            translatedSubject = (try? c.decodeIfPresent(String.self, forKey: .translated_subject))
                ?? (try? c.decodeIfPresent(String.self, forKey: .translatedSubject))
            bilingualTldr = (try? c.decodeIfPresent(String.self, forKey: .bilingual_tldr))
                ?? (try? c.decodeIfPresent(String.self, forKey: .bilingualTldr))
            recommendedAction = (try? c.decodeIfPresent(String.self, forKey: .recommended_action))
                ?? (try? c.decodeIfPresent(String.self, forKey: .recommendedAction))
            actionRationale = (try? c.decodeIfPresent(String.self, forKey: .action_rationale))
                ?? (try? c.decodeIfPresent(String.self, forKey: .actionRationale))
            suggestedSnoozePreset = (try? c.decodeIfPresent(String.self, forKey: .suggested_snooze_preset))
                ?? (try? c.decodeIfPresent(String.self, forKey: .suggestedSnoozePreset))
            suggestedReplyIntent = (try? c.decodeIfPresent(String.self, forKey: .suggested_reply_intent))
                ?? (try? c.decodeIfPresent(String.self, forKey: .suggestedReplyIntent))
            suggestedLabels = (try? c.decodeIfPresent([String].self, forKey: .suggested_labels))
                ?? (try? c.decodeIfPresent([String].self, forKey: .suggestedLabels))
        }
    }

    private static func stripMarkdownFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if let endFence = text.range(of: "```", options: .backwards) {
                text = String(text[..<endFence.lowerBound])
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractOutermostJsonObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var index = start

        while index < text.endIndex {
            let ch = text[index]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else {
                if ch == "\"" {
                    inString = true
                } else if ch == "{" {
                    depth += 1
                } else if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        return String(text[start...index])
                    }
                }
            }
            index = text.index(after: index)
        }
        return nil
    }

    private static func parseUrgencyTier(_ raw: String?, score: Int) -> TriageSprintUrgencyTier {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch normalized {
        case "critical", "urgent", "high": return .critical
        case "action_today", "actiontoday", "today", "medium": return .actionToday
        case "fyi", "info", "normal": return .fyi
        case "low_noise", "lownoise", "low", "noise": return .lowNoise
        default: return tierFromScore(score)
        }
    }

    private static func tierFromScore(_ score: Int) -> TriageSprintUrgencyTier {
        if score >= 82 { return .critical }
        if score >= 60 { return .actionToday }
        if score >= 36 { return .fyi }
        return .lowNoise
    }

    private static func parseRecommendedAction(
        _ raw: String?,
        message: MessageSummary,
        score: Int
    ) -> TriageSprintRecommendedAction {
        let normalized = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch normalized {
        case "reply": return .reply
        case "snooze": return .snooze
        case "archive": return .archive
        case "star": return .star
        case "mark_needs_reply", "needs_reply": return .markNeedsReply
        case "mark_read", "read": return .markRead
        default:
            if message.needsReply { return .reply }
            if message.category == .promotions || message.category == .newsletters { return .archive }
            if score >= 82 { return .star }
            return message.isRead ? .archive : .markRead
        }
    }

    private static func parseSnoozePreset(_ raw: String?) -> TriageSprintSnoozePreset? {
        let normalized = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "1h", "one_hour": return .oneHour
        case "tomorrow_9am", "tomorrow": return .tomorrowNineAm
        case "next_monday_9am", "next_monday": return .nextMondayNineAm
        default: return nil
        }
    }

    private static func normalizedLanguageTag(_ raw: String?) -> String? {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty, trimmed != "unknown", trimmed != "auto" else { return nil }
        return String(trimmed.prefix(8))
    }

    private static func normalizedNonEmpty(_ raw: String?) -> String? {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func detectLanguageTag(from text: String) -> String {
        var hasKana = false
        var hasHangul = false
        var hasHan = false
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) { hasKana = true }
            else if (0xAC00...0xD7AF).contains(v) { hasHangul = true }
            else if (0x4E00...0x9FFF).contains(v) { hasHan = true }
        }
        if hasKana { return "ja" }
        if hasHangul { return "ko" }
        if hasHan { return "zh" }
        let lower = text.lowercased()
        if lower.contains("ä") || lower.contains("ö") || lower.contains("ü") || lower.contains("ß") || lower.contains("rechnung") {
            return "de"
        }
        return "en"
    }

    private static func fallbackParsedAdvice(
        rawText: String,
        message: MessageSummary,
        fallbackScore: Int,
        outputLanguage: String,
        localeCode: String
    ) -> TriageSprintAiAdvice {
        let action: TriageSprintRecommendedAction = message.needsReply
            ? .reply
            : ((message.category == .promotions || message.category == .newsletters) ? .archive : .markRead)
        let summaryText = normalizedNonEmpty(rawText).map { String($0.prefix(240)) }
            ?? fallbackTldr(for: message, outputLanguage: outputLanguage, localeCode: localeCode)
        return TriageSprintAiAdvice(
            messageId: message.id,
            priorityScore: fallbackScore,
            urgencyTier: tierFromScore(fallbackScore),
            detectedLanguage: detectLanguageTag(from: "\(message.subject)\n\(message.snippet)"),
            translatedSubject: nil,
            bilingualTldr: summaryText,
            recommendedAction: action,
            actionRationale: defaultRationale(for: action, outputLanguage: outputLanguage, localeCode: localeCode),
            suggestedSnoozePreset: nil,
            suggestedReplyIntent: action == .reply ? "Confirm and respond briefly." : nil,
            suggestedLabels: [],
            isDemoFallback: false
        )
    }

    private static func fallbackTldr(
        for message: MessageSummary,
        outputLanguage: String,
        localeCode: String
    ) -> String {
        let isZh = normalizedOutputLanguage(outputLanguage, localeCode: localeCode) == "zh-Hans"
        let snippet = message.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let sender = message.from.displayLabel.isEmpty ? message.from.address : message.from.displayLabel
        if snippet.isEmpty {
            return isZh ? "来自 \(sender) 的邮件：\(message.subject)" : "Message from \(sender): \(message.subject)"
        }
        return isZh ? "\(sender)：\(String(snippet.prefix(140)))" : "\(sender): \(String(snippet.prefix(160)))"
    }

    private static func defaultRationale(
        for action: TriageSprintRecommendedAction,
        outputLanguage: String,
        localeCode: String
    ) -> String {
        let isZh = normalizedOutputLanguage(outputLanguage, localeCode: localeCode) == "zh-Hans"
        switch action {
        case .reply:
            return isZh ? "发件人期待明确回复或确认，建议直接拟稿答复。" : "Sender expects a response or decision; replying now clears the thread."
        case .snooze:
            return isZh ? "属于需跟进但不急于此刻回复的事项，延后至明日上午处理更高效。" : "Actionable follow-up that can wait until tomorrow morning's focus block."
        case .archive:
            return isZh ? "通知或订阅类低噪信息，已阅读重点后可直接归档保持收件箱整洁。" : "Low-noise update or newsletter; safe to archive after scanning the digest."
        case .star:
            return isZh ? "高价值参考信息，建议加星标留存便于后续快速检索。" : "High-priority reference item worth starring for quick retrieval."
        case .markNeedsReply:
            return isZh ? "需要进一步核对信息后再回复，建议先标记为待回复。" : "Requires a follow-up check before replying; flag as Needs Reply."
        case .markRead:
            return isZh ? "一次性通知或验证码类邮件，知悉核心内容后标为已读即可。" : "Informational update or verification code; mark as read to clear unread count."
        }
    }

    private static func demoTranslatedSubject(
        original: String,
        detectedLang: String,
        isZhTarget: Bool
    ) -> String? {
        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()

        if isZhTarget && detectedLang != "zh" {
            if lower.contains("security") || lower.contains("verification") || lower.contains("code") {
                return "安全提醒与验证码确认：\(trimmed)"
            }
            if lower.contains("launch") || lower.contains("release") || lower.contains("roadmap") {
                return "产品发布与进度同步：\(trimmed)"
            }
            if lower.contains("invoice") || lower.contains("payment") || lower.contains("billing") {
                return "账单与付款通知：\(trimmed)"
            }
            if detectedLang == "ja" {
                return "日语协作邮件（请确认日程与方案）：\(trimmed)"
            }
            if detectedLang == "de" {
                return "德语商务邮件（账单与条款核对）：\(trimmed)"
            }
            return "双语译文：\(trimmed)"
        }

        if !isZhTarget && detectedLang != "en" {
            if detectedLang == "zh" {
                return "Translated Subject (ZH→EN): \(trimmed)"
            }
            if detectedLang == "ja" {
                return "Translated Subject (JA→EN): \(trimmed)"
            }
            if detectedLang == "de" {
                return "Translated Subject (DE→EN): \(trimmed)"
            }
            return "Translated: \(trimmed)"
        }

        return nil
    }

    private static func demoTldr(
        message: MessageSummary,
        bodyText: String,
        detectedLang: String,
        isZhTarget: Bool
    ) -> String {
        let sender = message.from.displayLabel.isEmpty ? message.from.address : message.from.displayLabel
        let excerpt = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let preview = excerpt.isEmpty ? message.snippet : String(excerpt.prefix(130))

        if let otp = message.otpCode, !otp.isEmpty {
            return isZhTarget
                ? "来自 \(sender) 的一次性验证码 \(otp)，用于当前登录或安全校验，用后即可标为已读。"
                : "One-time verification code \(otp) from \(sender); safe to mark read once verified."
        }
        if isZhTarget {
            if detectedLang == "ja" {
                return "\(sender) 发送的日语协作跟进，涉及时间确认与交付细节；建议快速浏览后决定回复或延后。"
            }
            if detectedLang == "en" {
                return "\(sender) 同步了「\(message.subject)」的关键进展：\(preview)"
            }
            return "\(sender)：\(preview)"
        } else {
            if detectedLang == "zh" {
                return "Chinese thread from \(sender) regarding \"\(message.subject)\" — review key request and respond or snooze."
            }
            if detectedLang == "ja" {
                return "Japanese thread from \(sender) requesting schedule confirmation for \"\(message.subject)\"."
            }
            return "\(sender): \(preview)"
        }
    }

    private static func pickDemoLabels(
        message: MessageSummary,
        combinedLowercased: String,
        existingLabelNames: [String],
        isZhTarget: Bool
    ) -> [String] {
        var candidates: [String] = []
        if message.isVip || message.needsReply {
            candidates.append(isZhTarget ? "重要跟进" : "Follow-up")
        }
        if combinedLowercased.contains("invoice") || combinedLowercased.contains("billing") || combinedLowercased.contains("receipt") || combinedLowercased.contains("账单") {
            candidates.append(isZhTarget ? "财务" : "Finance")
        } else if combinedLowercased.contains("design") || combinedLowercased.contains("launch") || combinedLowercased.contains("release") || combinedLowercased.contains("项目") {
            candidates.append(isZhTarget ? "项目" : "Project")
        } else if message.category == .newsletters || message.category == .promotions {
            candidates.append(isZhTarget ? "阅读" : "Reading")
        }

        // Prefer exact existing label names when they match semantically.
        var matched: [String] = []
        for existing in existingLabelNames {
            let lower = existing.lowercased()
            if candidates.contains(where: { $0.lowercased() == lower || lower.contains($0.lowercased()) }) {
                matched.append(existing)
            }
            if matched.count == 2 { break }
        }
        if !matched.isEmpty {
            return matched
        }
        return Array(candidates.prefix(2))
    }
}
