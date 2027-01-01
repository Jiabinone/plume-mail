import Foundation
import PlumeModels

/// Language detected for smart reply chip generation.
public enum SmartReplyLanguage: String, Equatable, Hashable, Sendable, CaseIterable {
    case en
    case zh

    var l10nLocaleCode: String {
        switch self {
        case .en: "en"
        case .zh: "zh-Hans"
        }
    }
}

/// Deterministic reply intent category used to select context-appropriate chips.
public enum SmartReplyIntent: String, Equatable, Hashable, Sendable, CaseIterable {
    case calendarInvite = "calendar_invite"
    case scheduling = "scheduling"
    case documentReview = "document_review"
    case questionOrApproval = "question_or_approval"
    case generalFollowUp = "general_follow_up"
}

/// A single zero-latency reply suggestion chip displayed above the Quick Reply bar.
public struct SmartReplyChip: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let body: String
    public let icon: String
    public let intent: SmartReplyIntent

    public init(id: String, label: String, body: String, icon: String, intent: SmartReplyIntent) {
        self.id = id
        self.label = label
        self.body = body
        self.icon = icon
        self.intent = intent
    }
}

/// Zero-latency deterministic engine that classifies email reply intent, detects EN/ZH
/// language, and suppresses risky or non-replyable messages.
public enum SmartReplyChipEngine {
    private static let automatedLocalPartSubstrings: [String] = [
        "noreply",
        "no-reply",
        "no_reply",
        "donotreply",
        "do-not-reply",
        "do_not_reply",
        "mailer-daemon",
    ]

    private static let automatedLocalPartExact: Set<String> = [
        "notifications",
        "notification",
        "automated",
        "autoreply",
        "auto-reply",
        "postmaster",
        "bounce",
        "bounces",
    ]

    private static let suppressedFolderTokens: Set<String> = [
        "sent",
        "sent mail",
        "sent items",
        "sent messages",
        "trash",
        "deleted",
        "deleted items",
        "deleted messages",
        "bin",
        "draft",
        "drafts",
        "已发送",
        "已删除",
        "废纸篓",
        "草稿箱",
    ]

    /// Returns `true` when security reports caution or high risk, domain policy marks the
    /// sender suspicious or blocked, or an existing message exclusion applies.
    public static func shouldSuppress(detail: MessageDetail, selfEmail: String?) -> Bool {
        let security = detail.security
        // 已信任域名仍可能收到有风险的邮件，单封邮件的风险需独立判断。
        if security.riskLevel == .caution || security.riskLevel == .high
            || security.appliedPolicy == .suspicious || security.appliedPolicy == .blocked
        {
            return true
        }

        let summary = detail.summary
        if summary.isDraft {
            return true
        }
        if summary.otpCode?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            return true
        }
        if summary.category == .newsletters || summary.category == .promotions {
            return true
        }
        if isSuppressedFolder(summary.folderPath) {
            return true
        }

        let fromAddr = summary.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = fromAddr.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            return true
        }

        if let selfEmail {
            let normalizedSelf = selfEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !normalizedSelf.isEmpty, fromAddr == normalizedSelf {
                return true
            }
        }

        let localPart = String(parts[0])
        if automatedLocalPartExact.contains(localPart) {
            return true
        }
        if automatedLocalPartSubstrings.contains(where: { localPart.contains($0) }) {
            return true
        }
        return false
    }

    /// Detects message language (`zh` if CJK characters cross threshold in subject/body, else `en`).
    public static func detectLanguage(subject: String, body: String) -> SmartReplyLanguage {
        let counts = scriptCounts(in: subject + "\n" + body)
        if counts.cjk >= 2 || (counts.cjk >= 1 && counts.asciiLetters == 0) {
            return .zh
        }
        return .en
    }

    /// Classifies reply intent deterministically from calendar invites, attachments, subject, and body.
    public static func detectIntent(detail: MessageDetail) -> SmartReplyIntent {
        let bodyText = effectiveBodyText(for: detail)
        let combinedLower = (detail.summary.subject + "\n" + bodyText).lowercased()

        // 1. Calendar invite (.ics / parsed invite / meeting invite cues)
        let hasCalendarAttachment = detail.attachments.contains { att in
            att.filename.lowercased().hasSuffix(".ics")
                || att.contentType.lowercased().contains("text/calendar")
        }
        if !detail.calendarInvites.isEmpty
            || hasCalendarAttachment
            || containsAnyKeyword(calendarKeywords, in: combinedLower)
        {
            return .calendarInvite
        }

        // 2. Scheduling / time availability
        if containsAnyKeyword(schedulingKeywords, in: combinedLower) {
            return .scheduling
        }

        // 3. Document / PR / invoice review
        if !detail.attachments.isEmpty
            || detail.summary.hasAttachments
            || containsAnyKeyword(documentReviewKeywords, in: combinedLower)
        {
            return .documentReview
        }

        // 4. Question or approval request (ignore `?` inside URLs)
        let withoutUrls = strippingUrls(from: combinedLower)
        if withoutUrls.contains("?")
            || withoutUrls.contains("？")
            || containsAnyKeyword(questionOrApprovalKeywords, in: withoutUrls)
        {
            return .questionOrApproval
        }

        // 5. Fallback for normal human emails
        return .generalFollowUp
    }

    /// Generates 3 concise, distinct, localized smart reply chips, or `[]` when suppressed.
    public static func suggestions(
        for detail: MessageDetail,
        selfEmail: String?,
        fallbackLocaleCode: String
    ) -> [SmartReplyChip] {
        guard !shouldSuppress(detail: detail, selfEmail: selfEmail) else {
            return []
        }

        let bodyText = effectiveBodyText(for: detail)
        let counts = scriptCounts(in: detail.summary.subject + "\n" + bodyText)
        let language: SmartReplyLanguage = if counts.cjk == 0 && counts.asciiLetters == 0 {
            fallbackLocaleCode.lowercased().hasPrefix("zh") ? .zh : .en
        } else {
            detectLanguage(subject: detail.summary.subject, body: bodyText)
        }

        let intent = detectIntent(detail: detail)
        let localeCode = language.l10nLocaleCode
        let greetingName = extractHumanGreetingName(from: detail.summary.from)
        let specs = chipSpecs(for: intent)

        return specs.enumerated().map { idx, spec in
            let index = idx + 1
            let prefix = "quick_reply.smart_chips.\(intent.rawValue).\(index)"
            let label = SmartReplyChipsL10n.string("\(prefix).label", localeCode: localeCode)
            let rawBody = SmartReplyChipsL10n.string("\(prefix).body", localeCode: localeCode)
            let body = applyGreeting(greetingName, to: rawBody, language: language)
            return SmartReplyChip(
                id: "\(intent.rawValue).\(index)",
                label: label,
                body: body,
                icon: spec.icon,
                intent: intent
            )
        }
    }

    // MARK: - Classification & Greeting Helpers

    private static let calendarKeywords: [String] = [
        "meeting invite",
        "calendar invite",
        "calendar event",
        "invitation:",
        "invite.ics",
        "rsvp",
        "zoom.us/",
        "meet.google.com/",
        "teams.microsoft.com/",
        "腾讯会议",
        "飞书会议",
        "会议邀请",
        "邀请你参加",
        "邀请您参加",
        "日程邀请",
        "评审会",
        "邀请：",
    ]

    private static let schedulingKeywords: [String] = [
        "reschedule",
        "availability",
        "what time",
        "which time",
        "work for you",
        "works for you",
        "free on",
        "free this",
        "free next",
        "time slot",
        "another slot",
        "schedule a",
        "let's meet",
        "15-min chat",
        "15-minute chat",
        "coffee chat",
        "catch up",
        "改期",
        "有空",
        "方便吗",
        "方便见面",
        "什么时候",
        "几点",
        "哪天",
        "约个时间",
        "约时间",
        "来得及吗",
        "路线确认",
        "时间合适",
        "换个时间",
    ]

    private static let documentReviewKeywords: [String] = [
        "please review",
        "for review",
        "pull request",
        "merge request",
        "attached",
        "attachment",
        "document",
        "proposal",
        "contract",
        "agreement",
        "invoice",
        "quote",
        "specification",
        "figma",
        "take a look",
        "feedback on",
        "sign off",
        "评审",
        "审阅",
        "走查",
        "附件",
        "文档",
        "方案",
        "合同",
        "协议",
        "报价",
        "发票",
        "定稿",
        "对照表",
        "清单",
        "请查收",
        "看一下",
    ]

    private static let questionOrApprovalKeywords: [String] = [
        "could you",
        "can you",
        "would you",
        "please confirm",
        "approve",
        "approval",
        "let me know",
        "lgtm",
        "sign-off",
        "quick question",
        "是否",
        "确认",
        "审批",
        "批准",
        "拍板",
        "麻烦",
        "请帮忙",
        "请问",
        "能不能",
        "可以吗",
        "可行吗",
        "没问题吧",
        "怎么看",
    ]

    private static let nonHumanDisplayNameTokens: Set<String> = [
        "calendar",
        "team",
        "support",
        "billing",
        "admin",
        "info",
        "notifications",
        "notification",
        "noreply",
        "system",
        "bot",
    ]

    private static let parenthesizedServiceSuffixes: Set<String> = [
        "calendar",
        "google calendar",
        "outlook calendar",
        "feishu calendar",
        "lark calendar",
        "zoom",
        "teams",
        "meet",
        "slack",
        "notion",
        "github",
        "jira",
        "linear",
        "figma",
        "日历",
        "飞书日历",
        "钉钉日历",
        "企业微信",
        "会议",
        "通知",
    ]

    private struct ChipSpec {
        let icon: String
    }

    private static func chipSpecs(for intent: SmartReplyIntent) -> [ChipSpec] {
        switch intent {
        case .calendarInvite:
            [
                ChipSpec(icon: "checkmark.circle"),
                ChipSpec(icon: "questionmark.circle"),
                ChipSpec(icon: "calendar.badge.clock"),
            ]
        case .scheduling:
            [
                ChipSpec(icon: "calendar.badge.checkmark"),
                ChipSpec(icon: "clock"),
                ChipSpec(icon: "calendar"),
            ]
        case .documentReview:
            [
                ChipSpec(icon: "doc.text.magnifyingglass"),
                ChipSpec(icon: "hand.thumbsup"),
                ChipSpec(icon: "clock.arrow.circlepath"),
            ]
        case .questionOrApproval:
            [
                ChipSpec(icon: "checkmark.seal"),
                ChipSpec(icon: "arrow.uturn.left.circle"),
                ChipSpec(icon: "bubble.left.and.bubble.right"),
            ]
        case .generalFollowUp:
            [
                ChipSpec(icon: "checkmark"),
                ChipSpec(icon: "clock"),
                ChipSpec(icon: "hand.thumbsup"),
            ]
        }
    }

    private static func effectiveBodyText(for detail: MessageDetail) -> String {
        let trimmedBody = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBody.isEmpty {
            return trimmedBody
        }
        return detail.summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func containsAnyKeyword(_ keywords: [String], in lowercasedText: String) -> Bool {
        keywords.contains { lowercasedText.contains($0) }
    }

    private static func strippingUrls(from text: String) -> String {
        text.replacingOccurrences(
            of: #"https?://\S+"#,
            with: " ",
            options: .regularExpression
        )
    }

    private static func scriptCounts(in text: String) -> (cjk: Int, asciiLetters: Int) {
        var cjk = 0
        var asciiLetters = 0
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00 ... 0x9FFF).contains(v)
                || (0x3400 ... 0x4DBF).contains(v)
                || (0xF900 ... 0xFAFF).contains(v)
            {
                cjk += 1
            } else if (0x41 ... 0x5A).contains(v) || (0x61 ... 0x7A).contains(v) {
                asciiLetters += 1
            }
        }
        return (cjk: cjk, asciiLetters: asciiLetters)
    }

    private static func extractHumanGreetingName(from sender: EmailAddress) -> String? {
        guard var rawName = sender.name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawName.isEmpty,
              !rawName.contains("@") else {
            return nil
        }

        rawName = rawName.trimmingCharacters(in: CharacterSet(charactersIn: "\"'").union(.whitespacesAndNewlines))
        rawName = stripTrailingServiceSuffix(from: rawName)
        rawName = rawName.trimmingCharacters(in: CharacterSet(charactersIn: "\"'").union(.whitespacesAndNewlines))

        // Skip remaining parenthesized company/department qualifiers (e.g. "ACME Corp (Billing)").
        if rawName.contains("(") || rawName.contains("（") {
            return nil
        }
        guard !rawName.isEmpty else { return nil }

        let loweredWords = rawName
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        if loweredWords.contains(where: { nonHumanDisplayNameTokens.contains($0) }) {
            return nil
        }

        let hasCjk = scriptCounts(in: rawName).cjk > 0
        if hasCjk {
            return rawName.count <= 6 ? rawName : nil
        }

        guard let firstWord = rawName.split(whereSeparator: \.isWhitespace).first else {
            return nil
        }
        let first = String(firstWord)
        return first.count >= 2 && first.count <= 24 ? first : nil
    }

    private static func stripTrailingServiceSuffix(from rawName: String) -> String {
        guard let closeChar = rawName.last, closeChar == ")" || closeChar == "）" else {
            return rawName
        }
        guard let openIdx = rawName.lastIndex(where: { $0 == "(" || $0 == "（" }) else {
            return rawName
        }
        let openChar = rawName[openIdx]
        let isMatchingPair = (openChar == "(" && closeChar == ")") || (openChar == "（" && closeChar == "）")
        guard isMatchingPair else {
            return rawName
        }

        let contentStart = rawName.index(after: openIdx)
        let contentEnd = rawName.index(before: rawName.endIndex)
        guard contentStart < contentEnd else {
            return rawName
        }

        let innerRaw = String(rawName[contentStart..<contentEnd])
        guard !innerRaw.contains(")"), !innerRaw.contains("）") else {
            return rawName
        }

        let normalizedInner = innerRaw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .lowercased()

        let isWhitelistedService = parenthesizedServiceSuffixes.contains(normalizedInner)
            || (normalizedInner.hasPrefix("via ") && normalizedInner.count > 4)
        guard isWhitelistedService else {
            return rawName
        }

        return String(rawName[..<openIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func applyGreeting(
        _ greetingName: String?,
        to body: String,
        language: SmartReplyLanguage
    ) -> String {
        guard let greetingName, !greetingName.isEmpty else {
            return body
        }
        switch language {
        case .en:
            return "Hi \(greetingName),\n\(body)"
        case .zh:
            if scriptCounts(in: greetingName).cjk > 0 {
                return "\(greetingName)你好，\n\(body)"
            }
            return "Hi \(greetingName)，\n\(body)"
        }
    }

    private static func isSuppressedFolder(_ folderPath: String) -> Bool {
        let normalized = folderPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        if suppressedFolderTokens.contains(normalized) {
            return true
        }
        let segments = normalized
            .components(separatedBy: CharacterSet(charactersIn: "/."))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return segments.contains { suppressedFolderTokens.contains($0) }
    }
}
