import Foundation
import PlumeModels

/// Pure domain engine supporting Ask My Inbox multi-turn conversations,
/// cross-language citation detection, fallback follow-ups, Markdown export,
/// compose draft handoff, and high-fidelity `--demo` offline citation translation.
public enum AskInboxConversationEngine: Sendable {
    // MARK: - Citation Language Detection & Target Resolution

    /// Detects the primary BCP-47 language identifier for a cited email's subject and snippet.
    public static func detectCitationLanguageCode(_ citation: InboxCitation) -> String? {
        let sample = [citation.subject, citation.snippet]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        guard !sample.isEmpty else { return nil }
        return EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample)
    }

    /// Returns `true` when the cited email is written in a different language than the active UI locale.
    public static func isForeignCitation(_ citation: InboxCitation, uiLocaleCode: String) -> Bool {
        let sample = [citation.subject, citation.snippet]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        guard !sample.isEmpty else { return false }
        let nativeTarget = TranslationTargetLanguage.from(code: uiLocaleCode)
        return EmailTranslationHelper.shouldAutoTranslateForeign(
            text: sample,
            nativeTarget: nativeTarget
        )
    }

    /// Resolves the best translation target language for a cited email: foreign emails translate
    /// into the UI language, while same-language emails flip between Simplified Chinese and English.
    public static func targetLanguage(
        for citation: InboxCitation,
        uiLocaleCode: String
    ) -> TranslationTargetLanguage {
        let sample = [citation.subject, citation.snippet]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let preferred = TranslationTargetLanguage.from(code: uiLocaleCode)
        return EmailTranslationHelper.smartTargetLanguage(
            for: sample,
            preferredDefault: preferred
        )
    }

    /// Compact badge text (`EN`, `中文`, `JA`, etc.) for a detected citation language identifier.
    public static func languageBadgeLabel(for languageCode: String?, localeCode: String) -> String? {
        guard let raw = languageCode?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let lower = raw.lowercased()
        let key: String
        if lower.hasPrefix("zh") {
            key = "ask_chat.citation.lang.zh"
        } else if lower.hasPrefix("en") {
            key = "ask_chat.citation.lang.en"
        } else if lower.hasPrefix("ja") {
            key = "ask_chat.citation.lang.ja"
        } else if lower.hasPrefix("ko") {
            key = "ask_chat.citation.lang.ko"
        } else if lower.hasPrefix("fr") {
            key = "ask_chat.citation.lang.fr"
        } else if lower.hasPrefix("de") {
            key = "ask_chat.citation.lang.de"
        } else if lower.hasPrefix("es") {
            key = "ask_chat.citation.lang.es"
        } else {
            return nil
        }
        return AskInboxConversationL10n.string(key, localeCode: localeCode)
    }

    // MARK: - Follow-Up Suggestion Fallback

    /// Returns up to 3 deduplicated contextual follow-up suggestions, preferring model-supplied
    /// suggestions and falling back to deterministic context-aware prompts when none were returned.
    public static func resolvedFollowUps(
        for turn: AskInboxChatTurn,
        priorQuestions: [String],
        localeCode: String
    ) -> [String] {
        let asked = Set(
            (priorQuestions + [turn.question])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )

        var seen = Set<String>()
        var result: [String] = []
        for suggestion in turn.suggestedFollowUps {
            let trimmed = suggestion.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, !asked.contains(key), seen.insert(key).inserted else { continue }
            result.append(trimmed)
            if result.count >= 3 { return result }
        }

        let isZh = localeCode.lowercased().hasPrefix("zh")
        let firstSender = turn.citations.first?.senderName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasForeign = turn.citations.contains { isForeignCitation($0, uiLocaleCode: localeCode) }

        var fallbacks: [String] = []
        if isZh {
            if hasForeign {
                fallbacks.append("把这些外语邮件的关键条款和数字翻成中文要点")
            }
            fallbacks.append("把上面提到的费用、截止时间或待办事项汇总成清单")
            if !firstSender.isEmpty {
                fallbacks.append("据此帮我起草一封发给 \(firstSender) 的跟进邮件")
            } else {
                fallbacks.append("据此帮我起草一封礼貌的跟进邮件")
            }
            fallbacks.append("其中哪一封最紧急，需要我今天优先回复？")
        } else {
            if hasForeign {
                fallbacks.append("Translate the key terms and numbers from these emails")
            }
            fallbacks.append("Summarize the amounts, deadlines, and action items above")
            if !firstSender.isEmpty {
                fallbacks.append("Draft a concise follow-up email to \(firstSender)")
            } else {
                fallbacks.append("Draft a concise follow-up email based on this answer")
            }
            fallbacks.append("Which of these emails needs my reply first today?")
        }

        for candidate in fallbacks {
            let key = candidate.lowercased()
            guard !asked.contains(key), seen.insert(key).inserted else { continue }
            result.append(candidate)
            if result.count >= 3 { break }
        }
        return result
    }

    // MARK: - Markdown Export & Follow-Up Draft Assembly

    /// Formats a completed Q&A turn into a clean Markdown summary for clipboard sharing.
    public static func markdownSummary(for turn: AskInboxChatTurn, localeCode: String) -> String {
        let qLabel = AskInboxConversationL10n.string("ask_chat.markdown.question", localeCode: localeCode)
        let sLabel = AskInboxConversationL10n.string("ask_chat.markdown.scope", localeCode: localeCode)
        let aLabel = AskInboxConversationL10n.string("ask_chat.markdown.answer", localeCode: localeCode)
        let cLabel = AskInboxConversationL10n.string("ask_chat.markdown.citations", localeCode: localeCode)

        var lines: [String] = []
        lines.append("### \(qLabel): \(turn.question)")
        if let scopeSummary = turn.appliedScope.summaryText(localeCode: localeCode) {
            lines.append("_\(sLabel): \(scopeSummary)_")
        }
        lines.append("")
        lines.append("**\(aLabel)**")
        lines.append(turn.answer.trimmingCharacters(in: .whitespacesAndNewlines))

        if !turn.citations.isEmpty {
            lines.append("")
            lines.append("**\(cLabel) (\(turn.citations.count))**")
            for citation in turn.citations {
                let subject = citation.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                let snippet = citation.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
                if snippet.isEmpty {
                    lines.append("- \(citation.senderName) — \(subject)")
                } else {
                    lines.append("- \(citation.senderName) — \(subject): \(snippet)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Assembles a prefilled follow-up email draft from a completed Q&A turn and loaded messages.
    public static func buildFollowUpDraft(
        for turn: AskInboxChatTurn,
        messages: [MessageSummary],
        localeCode: String
    ) -> AskInboxFollowUpDraftPayload {
        let messageById = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
        let primaryCitation = turn.citations.first
        let matchedMessage = primaryCitation.flatMap { messageById[$0.messageId] }

        let suggestedRecipient = matchedMessage?.from.address.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawSenderName = (primaryCitation?.senderName ?? matchedMessage?.from.name ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let rawSubject = primaryCitation?.subject.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let subject: String
        if !rawSubject.isEmpty {
            subject = AskInboxConversationL10n.format(
                "ask_chat.draft.subject_prefix",
                localeCode: localeCode,
                rawSubject
            )
        } else {
            let shortQ = String(turn.question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
            subject = shortQ.isEmpty
                ? AskInboxConversationL10n.string("ask_chat.draft.default_subject", localeCode: localeCode)
                : AskInboxConversationL10n.format("ask_chat.draft.subject_prefix", localeCode: localeCode, shortQ)
        }

        let greeting = rawSenderName.isEmpty
            ? AskInboxConversationL10n.string("ask_chat.draft.greeting_generic", localeCode: localeCode)
            : AskInboxConversationL10n.format("ask_chat.draft.greeting_named", localeCode: localeCode, rawSenderName)
        let intro = AskInboxConversationL10n.string("ask_chat.draft.intro", localeCode: localeCode)
        let closing = AskInboxConversationL10n.string("ask_chat.draft.closing", localeCode: localeCode)

        var bodySections: [String] = [
            greeting,
            "",
            intro,
            "",
            turn.answer.trimmingCharacters(in: .whitespacesAndNewlines),
        ]

        if !turn.citations.isEmpty {
            bodySections.append("")
            bodySections.append(AskInboxConversationL10n.string("ask_chat.draft.references_heading", localeCode: localeCode))
            for citation in turn.citations.prefix(3) {
                let title = citation.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                bodySections.append("- \(citation.senderName): \(title)")
            }
        }

        bodySections.append("")
        bodySections.append(closing)

        return AskInboxFollowUpDraftPayload(
            suggestedRecipient: suggestedRecipient,
            subject: subject,
            body: bodySections.joined(separator: "\n")
        )
    }

    // MARK: - Demo Offline Citation Translation

    /// Produces a deterministic, natural bilingual translation for `--demo` mode when no live AI
    /// provider is configured, so users can preview inline citation translation seamlessly.
    public static func demoOfflineTranslation(
        for citation: InboxCitation,
        targetLanguage: TranslationTargetLanguage
    ) -> AskInboxTranslatedCitation {
        let subject = citation.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let snippet = citation.snippet.trimmingCharacters(in: .whitespacesAndNewlines)

        let translatedSubject = demoTranslateLine(subject, to: targetLanguage)
        let translatedSnippet = demoTranslateLine(snippet, to: targetLanguage)

        return AskInboxTranslatedCitation(
            targetLanguage: targetLanguage.aiLanguageCode,
            translatedSubject: translatedSubject,
            translatedSnippet: translatedSnippet,
            isOfflineDemo: true
        )
    }

    private static func demoTranslateLine(_ text: String, to target: TranslationTargetLanguage) -> String {
        guard !text.isEmpty else { return "" }
        let lower = text.lowercased()

        if target == .zhHans {
            if lower.contains("invoice") || lower.contains("receipt") || lower.contains("billing") {
                return "【账单/发票】\(translateCommonEnglishTermsToZh(text))"
            }
            if lower.contains("contract") || lower.contains("agreement") || lower.contains("renewal") {
                return "【合同/续约】\(translateCommonEnglishTermsToZh(text))"
            }
            if lower.contains("quote") || lower.contains("pricing") || lower.contains("proposal") {
                return "【报价方案】\(translateCommonEnglishTermsToZh(text))"
            }
            if lower.contains("meeting") || lower.contains("invite") || lower.contains("sync") || lower.contains("review") {
                return "【会议/评审】\(translateCommonEnglishTermsToZh(text))"
            }
            if lower.contains("shipping") || lower.contains("delivery") || lower.contains("order") || lower.contains("flight") {
                return "【物流/行程】\(translateCommonEnglishTermsToZh(text))"
            }
            return "【中文译文】\(translateCommonEnglishTermsToZh(text))"
        }

        // Translating Chinese or other languages into English for demo preview.
        if text.contains("发票") || text.contains("账单") || text.contains("收据") {
            return "[Billing / Invoice] \(translateCommonChineseTermsToEn(text))"
        }
        if text.contains("合同") || text.contains("协议") || text.contains("续约") {
            return "[Contract / Renewal] \(translateCommonChineseTermsToEn(text))"
        }
        if text.contains("报价") || text.contains("预算") {
            return "[Quote / Budget] \(translateCommonChineseTermsToEn(text))"
        }
        if text.contains("会议") || text.contains("日程") || text.contains("评审") {
            return "[Meeting / Review] \(translateCommonChineseTermsToEn(text))"
        }
        return "[English Translation] \(translateCommonChineseTermsToEn(text))"
    }

    private static func translateCommonEnglishTermsToZh(_ text: String) -> String {
        let replacements: [(String, String)] = [
            ("Invoice", "发票"),
            ("invoice", "发票"),
            ("Receipt", "收据"),
            ("receipt", "收据"),
            ("Billing", "账单"),
            ("billing", "账单"),
            ("Contract", "合同"),
            ("contract", "合同"),
            ("Renewal", "续约"),
            ("renewal", "续约"),
            ("Quote", "报价"),
            ("quote", "报价"),
            ("Payment", "付款"),
            ("payment", "付款"),
            ("Attachment", "附件"),
            ("attachment", "附件"),
            ("Meeting", "会议"),
            ("meeting", "会议"),
            ("Deadline", "截止日期"),
            ("deadline", "截止日期"),
            ("Action required", "需要处理"),
            ("action required", "需要处理"),
            ("Follow-up", "跟进"),
            ("follow-up", "跟进"),
            ("Confirmed", "已确认"),
            ("confirmed", "已确认"),
        ]
        var out = text
        for (src, dst) in replacements {
            out = out.replacingOccurrences(of: src, with: dst)
        }
        return out
    }

    private static func translateCommonChineseTermsToEn(_ text: String) -> String {
        let replacements: [(String, String)] = [
            ("发票", "Invoice"),
            ("账单", "Billing Statement"),
            ("收据", "Receipt"),
            ("合同", "Contract"),
            ("续约", "Renewal"),
            ("报价单", "Quotation"),
            ("报价", "Quote"),
            ("附件", "Attachment"),
            ("会议", "Meeting"),
            ("截止日期", "Deadline"),
            ("请确认", "Please confirm"),
            ("跟进", "Follow-up"),
            ("付款", "Payment"),
        ]
        var out = text
        for (src, dst) in replacements {
            out = out.replacingOccurrences(of: src, with: dst)
        }
        return out
    }
}
