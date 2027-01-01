import Foundation
import PlumeModels

/// Pure, deterministic RFC 3464 + bilingual (EN / ZH-Hans) DSN & NDR diagnostic engine.
public enum BounceRecoveryEngine: Sendable {
    private static let bounceSenderPrefixes = [
        "mailer-daemon@",
        "postmaster@",
        "mail-delivery@",
        "maildelivery@",
        "bounce@",
        "bounces@",
        "ndr@",
    ]

    private static let bounceSenderTokens = [
        "mailer-daemon",
        "mail-delivery",
        "maildelivery",
    ]

    private static let bounceSubjectMarkers = [
        "delivery status notification",
        "undelivered mail returned",
        "mail delivery failed",
        "failure notice",
        "delivery failure",
        "returned mail",
        "undeliverable",
        "message not delivered",
        "系统退信",
        "退信通知",
        "邮件无法投递",
        "邮件被退回",
        "投递失败",
    ]

    private static let systemIgnoredLocalParts: Set<String> = [
        "mailer-daemon",
        "postmaster",
        "mail-delivery",
        "maildelivery",
        "bounce",
        "bounces",
        "ndr",
        "noreply",
        "no-reply",
        "do-not-reply",
        "donotreply",
    ]

    private static let emailPattern = #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#
    private static let enhancedStatusRegex = try! NSRegularExpression(
        pattern: #"(?:Status:\s*|(?<![.\d]))([245]\.\d{1,3}\.\d{1,3})(?![.\d])"#,
        options: [.caseInsensitive]
    )
    private static let smtpCodePriorityRegex = try! NSRegularExpression(
        pattern: #"(?:Diagnostic-Code:[^\n]*?\b|Remote Server returned\s+['"]?|Status:\s*[45]\.\d+\.\d+\s*\(?)(4\d{2}|5\d{2})\b"#,
        options: [.caseInsensitive]
    )
    private static let smtpCodeFallbackRegex = try! NSRegularExpression(
        pattern: #"(?<![.\d\-:])([45]\d{2})(?![.\d\-:])"#
    )
    private static let finalRecipientRegex = try! NSRegularExpression(
        pattern: #"(?:Final-Recipient|Original-Recipient)\s*:\s*(?:rfc822|utf-8)?\s*;?\s*<?("# + emailPattern + #")>?"#,
        options: [.caseInsensitive]
    )
    private static let explicitRecipientRegex = try! NSRegularExpression(
        pattern: #"(?:Delivery to the following recipient(?:s)? failed(?: permanently)?|The following recipient\(s\) cannot be reached|Your message to|could not be delivered to|failed to deliver to|undeliverable to|Recipient address rejected|收件人|目标地址|退信地址|发往|投递至|无法投递到|被退回至)\s*[：:]*\s*(?:[\r\n]+\s*)?<?("# + emailPattern + #")>?"#,
        options: [.caseInsensitive]
    )
    private static let genericEmailRegex = try! NSRegularExpression(pattern: emailPattern)
    private static let remoteMtaRegex = try! NSRegularExpression(
        pattern: #"Remote-MTA\s*:\s*(?:dns\s*;\s*)?([A-Za-z0-9.\-]+\.[A-Za-z]{2,})"#,
        options: [.caseInsensitive]
    )
    private static let reportingMtaRegex = try! NSRegularExpression(
        pattern: #"Reporting-MTA\s*:\s*(?:dns\s*;\s*)?([A-Za-z0-9.\-]+\.[A-Za-z]{2,})"#,
        options: [.caseInsensitive]
    )
    private static let diagnosticCodeRegex = try! NSRegularExpression(
        pattern: #"Diagnostic-Code\s*:\s*(?:smtp\s*;\s*|x-unix\s*;\s*)?([^\r\n]+(?:\r?\n[ \t]+[^\r\n]+)*)"#,
        options: [.caseInsensitive]
    )
    private static let originalSubjectRegex = try! NSRegularExpression(
        pattern: #"(?:Original Subject|原邮件主题)\s*[：:]\s*([^\r\n]+)"#,
        options: [.caseInsensitive]
    )
    private static let quotedSubjectHeaderRegex = try! NSRegularExpression(
        pattern: #"(?m)^Subject\s*:\s*([^\r\n]+)$"#,
        options: [.caseInsensitive]
    )

    // MARK: - Anti-False-Positive Detection

    /// Strictly determines whether an email is a genuine remote bounce / DSN / NDR.
    /// Ordinary emails mentioning "bounce" or "550" in body text without a bounce sender,
    /// standard bounce subject, or RFC 3464 DSN structure return `false`.
    public static func isBounceMessage(
        senderAddress: String,
        senderName: String? = nil,
        subject: String,
        bodyText: String
    ) -> Bool {
        let lowerSender = senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerSenderName = (senderName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerBody = bodyText.lowercased()

        let hasBounceSender = bounceSenderPrefixes.contains(where: { lowerSender.hasPrefix($0) })
            || bounceSenderTokens.contains(where: { lowerSender.contains($0) || lowerSenderName.contains($0) })
        if hasBounceSender {
            return true
        }

        if bounceSubjectMarkers.contains(where: { lowerSubject.contains($0) }) {
            return true
        }

        // RFC 3464 structural check requires `Final-Recipient:` paired with DSN status/action/diagnostic headers
        let hasFinalRecipient = lowerBody.contains("final-recipient:")
        let hasDsnMarkers = lowerBody.contains("diagnostic-code:")
            || lowerBody.contains("action: failed")
            || lowerBody.contains("action: delayed")
            || (lowerBody.contains("status:") && (lowerBody.contains("reporting-mta:") || lowerBody.contains("remote-mta:")))
        return hasFinalRecipient && hasDsnMarkers
    }

    public static func isBounceMessage(_ message: MessageSummary, bodyText: String? = nil) -> Bool {
        let combined = [bodyText, message.snippet]
            .compactMap { $0 }
            .joined(separator: "\n")
        return isBounceMessage(
            senderAddress: message.from.address,
            senderName: message.from.name,
            subject: message.subject,
            bodyText: combined
        )
    }

    public static func isBounceMessage(_ detail: MessageDetail) -> Bool {
        let body = resolvedBodyText(for: detail)
        return isBounceMessage(detail.summary, bodyText: body)
    }

    // MARK: - Structured Bounce Parsing

    public static func parseBounce(
        message: MessageSummary,
        bodyText: String? = nil,
        ownAddresses: Set<String> = [],
        hygieneState: BounceHygieneSnapshot = .empty
    ) -> BounceDiagnosticItem? {
        let trimmedBody = bodyText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let combinedText = trimmedBody.isEmpty ? message.snippet : "\(trimmedBody)\n\(message.snippet)"
        guard isBounceMessage(
            senderAddress: message.from.address,
            senderName: message.from.name,
            subject: message.subject,
            bodyText: combinedText
        ) else {
            return nil
        }

        let normalizedOwn = Set(ownAddresses.map(BounceRecoveryStore.normalizeRecipient))
        let bounceSender = message.from.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let failedRecipient = extractFailedRecipient(
            from: combinedText,
            bounceSender: bounceSender,
            ownAddresses: normalizedOwn
        )
        let enhancedCode = extractEnhancedStatusCode(from: combinedText)
        let smtpCode = extractSmtpStatusCode(from: combinedText)
        let remoteMta = extractRemoteMta(from: combinedText)
        let originalSubject = extractOriginalSubject(from: combinedText, bounceSubject: message.subject)
        let diagnosticReason = extractDiagnosticReason(from: combinedText, fallbackSnippet: message.snippet)
        let failureKind = classifyFailureKind(
            smtpStatusCode: smtpCode,
            enhancedStatusCode: enhancedCode,
            diagnosticText: "\(diagnosticReason)\n\(combinedText)\n\(message.subject)"
        )

        let resolutionState: BounceResolutionState
        if hygieneState.resolvedMessageIds.contains(message.id) {
            resolutionState = .resolved
        } else if !failedRecipient.isEmpty,
                  hygieneState.suppressedRecipients.contains(BounceRecoveryStore.normalizeRecipient(failedRecipient)) {
            resolutionState = .suppressed
        } else {
            resolutionState = .open
        }

        return BounceDiagnosticItem(
            id: message.id,
            messageId: message.id,
            accountId: message.accountId,
            bounceSender: bounceSender,
            failedRecipient: failedRecipient,
            originalSubject: originalSubject,
            smtpStatusCode: smtpCode,
            enhancedStatusCode: enhancedCode,
            remoteMta: remoteMta,
            failureKind: failureKind,
            diagnosticReason: diagnosticReason,
            recommendedActionKey: recommendedActionKey(for: failureKind),
            receivedAtTs: message.dateTs,
            resolutionState: resolutionState,
            isDemoSample: false
        )
    }

    public static func parseBounce(
        detail: MessageDetail,
        ownAddresses: Set<String> = [],
        hygieneState: BounceHygieneSnapshot = .empty
    ) -> BounceDiagnosticItem? {
        parseBounce(
            message: detail.summary,
            bodyText: resolvedBodyText(for: detail),
            ownAddresses: ownAddresses,
            hygieneState: hygieneState
        )
    }

    // MARK: - Classification

    public static func classifyFailureKind(
        smtpStatusCode: String?,
        enhancedStatusCode: String?,
        diagnosticText: String
    ) -> BounceFailureKind {
        let lower = diagnosticText.lowercased()
        let enhanced = enhancedStatusCode ?? ""
        let smtp = smtpStatusCode ?? ""

        // 1. Mailbox Full (check before generic 5xx/4xx)
        if enhanced == "5.2.2" || enhanced == "4.2.2"
            || smtp == "552"
            || containsAny(lower, markers: [
                "mailbox full", "over quota", "quota exceeded", "exceeded storage",
                "storage allocation", "insufficient system storage", "mailbox is full",
                "邮箱已满", "空间不足", "容量超限", "邮件配额", "超出配额",
            ]) {
            return .mailboxFull
        }

        // 2. Policy / Security Block (check 5.7.x / DMARC / SPF / DKIM before generic 550)
        if enhanced.hasPrefix("5.7.") || enhanced.hasPrefix("4.7.")
            || smtp == "554" || smtp == "571"
            || containsAny(lower, markers: [
                "dmarc", "dkim", "spf", "policy", "blocked", "blocklist", "blacklist",
                "spam", "relay access denied", "unauthenticated", "rejected by policy",
                "策略拒收", "安全策略", "被拒收", "反垃圾", "垃圾邮件",
            ]) {
            return .policyBlock
        }

        // 3. Hard Bounce (permanent address/domain failure)
        if ["5.1.1", "5.1.2", "5.1.3", "5.1.6", "5.1.10", "5.4.4"].contains(enhanced)
            || ["550", "551", "553"].contains(smtp)
            || containsAny(lower, markers: [
                "user unknown", "no such user", "unknown user", "address not found",
                "does not exist", "recipient not found", "invalid recipient", "no mailbox",
                "bad destination", "account disabled", "mailbox unavailable",
                "不存在", "查无此人", "用户不存在", "地址无效", "无效收件人",
            ]) {
            return .hardBounce
        }

        // 4. Soft Bounce (temporary / retryable)
        if enhanced.hasPrefix("4.")
            || smtp.hasPrefix("4")
            || containsAny(lower, markers: [
                "greylist", "greylisted", "try again later", "temporarily",
                "temporary failure", "timeout", "timed out", "connection refused",
                "service unavailable", "too busy", "rate limit", "defer",
                "临时退信", "暂无法投递", "稍后重试", "灰名单", "连接超时",
            ]) {
            return .softBounce
        }

        // Remaining 5xx codes default to hard bounce if explicit 5xx status present
        if enhanced.hasPrefix("5.") || smtp.hasPrefix("5") {
            return .hardBounce
        }

        return .unknown
    }

    public static func recommendedActionKey(for kind: BounceFailureKind) -> String {
        "bounce.action_hint.\(kind.rawValue)"
    }

    // MARK: - Scanning, Summarizing & Filtering

    public static func scanMessages(
        _ messages: [MessageSummary],
        detailsById: [String: MessageDetail] = [:],
        ownAddresses: Set<String> = [],
        hygieneState: BounceHygieneSnapshot = .empty
    ) -> [BounceDiagnosticItem] {
        var byId: [String: BounceDiagnosticItem] = [:]
        for msg in messages {
            let item: BounceDiagnosticItem?
            if let detail = detailsById[msg.id] {
                item = parseBounce(detail: detail, ownAddresses: ownAddresses, hygieneState: hygieneState)
            } else {
                item = parseBounce(message: msg, ownAddresses: ownAddresses, hygieneState: hygieneState)
            }
            if let item {
                byId[item.id] = item
            }
        }
        return byId.values.sorted { lhs, rhs in
            if lhs.receivedAtTs != rhs.receivedAtTs {
                return lhs.receivedAtTs > rhs.receivedAtTs
            }
            return lhs.id < rhs.id
        }
    }

    public static func summarize(_ items: [BounceDiagnosticItem]) -> BounceSummary {
        var hard = 0
        var soft = 0
        var full = 0
        var policy = 0
        var suppressed = 0
        var resolved = 0
        var open = 0

        for item in items {
            switch item.failureKind {
            case .hardBounce: hard += 1
            case .softBounce: soft += 1
            case .mailboxFull: full += 1
            case .policyBlock: policy += 1
            case .unknown: break
            }
            switch item.resolutionState {
            case .open: open += 1
            case .suppressed: suppressed += 1
            case .resolved: resolved += 1
            }
        }

        return BounceSummary(
            totalCount: items.count,
            hardCount: hard,
            softCount: soft,
            mailboxFullCount: full,
            policyBlockCount: policy,
            suppressedCount: suppressed,
            resolvedCount: resolved,
            openCount: open
        )
    }

    public static func filter(
        _ items: [BounceDiagnosticItem],
        filter: BounceRecoveryFilter = .all,
        onlyOpen: Bool = false,
        query: String = ""
    ) -> [BounceDiagnosticItem] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return items.filter { item in
            if onlyOpen && item.resolutionState != .open {
                return false
            }

            let matchesFilter: Bool = switch filter {
            case .all: true
            case .hardBounce: item.failureKind == .hardBounce
            case .mailboxFull: item.failureKind == .mailboxFull
            case .policyBlock: item.failureKind == .policyBlock
            case .softBounce: item.failureKind == .softBounce
            case .suppressed: item.resolutionState == .suppressed
            }
            guard matchesFilter else { return false }

            guard !trimmedQuery.isEmpty else { return true }
            let haystack = [
                item.failedRecipient,
                item.bounceSender,
                item.originalSubject,
                item.smtpStatusCode ?? "",
                item.enhancedStatusCode ?? "",
                item.remoteMta ?? "",
                item.diagnosticReason,
            ]
            .joined(separator: "\n")
            .lowercased()
            return haystack.contains(trimmedQuery)
        }
    }

    // MARK: - Compose Resend Builder

    public static func buildResendDraft(
        for item: BounceDiagnosticItem,
        localeCode: String
    ) -> BounceResendDraft {
        let trimmedSubject = item.originalSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = trimmedSubject.isEmpty
            ? BounceRecoveryL10n.string("bounce.subject.fallback", localeCode: localeCode)
            : trimmedSubject
        let codeLabel = item.formattedStatusBadge ?? item.failureKind.localizedTitle(localeCode: localeCode)

        if item.failureKind.shouldClearRecipientOnResend {
            let deadAddr = item.failedRecipient.isEmpty ? "-" : item.failedRecipient
            let note = BounceRecoveryL10n.format("bounce.compose.fix_note_hard", localeCode: localeCode, deadAddr, codeLabel)
            return BounceResendDraft(to: "", subject: subject, body: "\(note)\n\n")
        }

        let note = BounceRecoveryL10n.format("bounce.compose.fix_note_retry", localeCode: localeCode, codeLabel)
        return BounceResendDraft(to: item.failedRecipient, subject: subject, body: "\(note)\n\n")
    }

    // MARK: - Safe Export (RFC 4180 CSV & Markdown)

    public static func exportCSV(
        items: [BounceDiagnosticItem],
        localeCode: String,
        escapeFormulaInjection: Bool = true,
        includeUTF8BOM: Bool = true
    ) -> String {
        let cols = ["recipient", "kind", "smtp", "enhanced", "mta", "state", "subject", "reason", "link"]
            .map { BounceRecoveryL10n.string("bounce.export.col.\($0)", localeCode: localeCode) }
        var lines = [cols.map { escapeCSVField($0, escapeFormulaInjection: escapeFormulaInjection) }.joined(separator: ",")]
        for item in items {
            let row = [
                item.failedRecipient,
                item.failureKind.localizedTitle(localeCode: localeCode),
                item.smtpStatusCode ?? "",
                item.enhancedStatusCode ?? "",
                item.remoteMta ?? "",
                item.resolutionState.localizedTitle(localeCode: localeCode),
                item.originalSubject,
                item.diagnosticReason,
                item.deepLinkURL,
            ]
            lines.append(row.map { escapeCSVField($0, escapeFormulaInjection: escapeFormulaInjection) }.joined(separator: ","))
        }
        let content = lines.joined(separator: "\r\n") + "\r\n"
        return includeUTF8BOM ? "\u{FEFF}\(content)" : content
    }

    public static func exportMarkdown(items: [BounceDiagnosticItem], summary: BounceSummary, localeCode: String) -> String {
        let title = BounceRecoveryL10n.string("bounce.export.md_title", localeCode: localeCode)
        let summaryLine = BounceRecoveryL10n.format(
            "bounce.export.md_summary", localeCode: localeCode,
            Int64(summary.totalCount), Int64(summary.openCount), Int64(summary.hardCount),
            Int64(summary.mailboxFullCount), Int64(summary.policyBlockCount), Int64(summary.suppressedCount)
        )
        let cols = ["recipient", "kind", "smtp", "state", "subject", "link"]
            .map { BounceRecoveryL10n.string("bounce.export.col.\($0)", localeCode: localeCode) }
        var lines = [
            "# \(title)", "", summaryLine, "",
            "| " + cols.joined(separator: " | ") + " |",
            "| " + cols.map { _ in "---" }.joined(separator: " | ") + " |",
        ]
        for item in items {
            let row = [
                escapeMarkdownCell(item.failedRecipient.isEmpty ? "-" : item.failedRecipient),
                escapeMarkdownCell(item.failureKind.localizedTitle(localeCode: localeCode)),
                escapeMarkdownCell(item.formattedStatusBadge ?? "-"),
                escapeMarkdownCell(item.resolutionState.localizedTitle(localeCode: localeCode)),
                escapeMarkdownCell(item.originalSubject),
                "[\(item.messageId)](\(item.deepLinkURL))",
            ]
            lines.append("| " + row.joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Demo Showcase Data

    public static func demoShowcaseItems(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String = "en",
        hygieneState: BounceHygieneSnapshot = .empty
    ) -> [BounceDiagnosticItem] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let seeds: [(String, String, String, String, String, String, String, BounceFailureKind, String, Int64)] = [
            (
                "demo-bounce-hard-550", "mailer-daemon@googlemail.com", "alex.lin@acme-partner.example",
                isZh ? "Q1 合作方案与报价单" : "Q1 Partnership Proposal & Pricing",
                "550", "5.1.1", "aspmx.l.google.com", .hardBounce,
                isZh ? "550 5.1.1 找不到邮箱地址：目标账户 alex.lin@acme-partner.example 不存在或已停用。"
                     : "550-5.1.1 The email account that you tried to reach does not exist. Please double-check the recipient address.",
                3_200
            ),
            (
                "demo-bounce-full-552", "postmaster@mx.163.com", "finance-archive@vendor-corp.cn",
                isZh ? "二月对账单与发票附件" : "February Reconciliation & Invoice PDF",
                "552", "5.2.2", "mx.vendor-corp.cn", .mailboxFull,
                isZh ? "552 5.2.2 收件人邮箱空间已满（Over quota），远端服务器暂时拒收新邮件。"
                     : "552 5.2.2 <finance-archive@vendor-corp.cn>: Recipient address rejected: Mailbox full / quota exceeded.",
                18_400
            ),
            (
                "demo-bounce-policy-554", "MAILER-DAEMON@outbound.sendgrid.net", "security-team@fintech-client.io",
                isZh ? "SOC2 审计证明与联调凭据" : "SOC2 Attestation & Sandbox Credentials",
                "554", "5.7.26", "mx01.fintech-client.io", .policyBlock,
                isZh ? "554 5.7.26 未通过 DMARC 对齐策略检查，邮件被远端安全网关拒收。"
                     : "554 5.7.26 Unauthenticated email from sending domain is not accepted due to DMARC reject policy.",
                54_000
            ),
            (
                "demo-bounce-soft-451", "ndr@mail-gateway.example.net", "chen.wei@startup-studio.io",
                isZh ? "明早产品评审会议纪要" : "Tomorrow's Product Review Agenda",
                "451", "4.4.1", "relay2.startup-studio.io", .softBounce,
                isZh ? "451 4.4.1 远端服务器触发灰名单保护并连接超时（Greylisted, try again later）。"
                     : "451 4.4.1 Greylisted or temporary connection timeout while delivering to relay2.startup-studio.io.",
                96_000
            ),
        ]

        return seeds.map { (id, sender, recipient, subject, smtp, enhanced, mta, kind, reason, offsetSec) in
            let state: BounceResolutionState
            if hygieneState.resolvedMessageIds.contains(id) {
                state = .resolved
            } else if hygieneState.suppressedRecipients.contains(BounceRecoveryStore.normalizeRecipient(recipient)) {
                state = .suppressed
            } else {
                state = .open
            }
            return BounceDiagnosticItem(
                id: id, messageId: id, accountId: "demo-work", bounceSender: sender,
                failedRecipient: recipient, originalSubject: subject,
                smtpStatusCode: smtp, enhancedStatusCode: enhanced, remoteMta: mta,
                failureKind: kind, diagnosticReason: reason,
                recommendedActionKey: recommendedActionKey(for: kind),
                receivedAtTs: nowTs - offsetSec, resolutionState: state, isDemoSample: true
            )
        }
    }

    // MARK: - Private Extraction Helpers

    private static func resolvedBodyText(for detail: MessageDetail) -> String {
        let plain = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty {
            return plain
        }
        let html = (detail.sanitizedHtml ?? detail.htmlBody ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !html.isEmpty else { return detail.summary.snippet }
        return html
            .replacingOccurrences(of: #"(?i)<br\s*/?>|</(?:p|div|li|tr|h[1-6])>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\n+"#, with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractFailedRecipient(
        from text: String,
        bounceSender: String,
        ownAddresses: Set<String>
    ) -> String {
        let lowerBounceSender = BounceRecoveryStore.normalizeRecipient(bounceSender)
        let isValidCandidate: (String) -> Bool = { raw in
            let norm = BounceRecoveryStore.normalizeRecipient(raw)
            guard !norm.isEmpty,
                  norm != lowerBounceSender,
                  !ownAddresses.contains(norm) else {
                return false
            }
            let local = norm.split(separator: "@", maxSplits: 1).first.map(String.init) ?? ""
            if systemIgnoredLocalParts.contains(local) {
                return false
            }
            return true
        }

        if let match = firstValidEmailMatch(regex: finalRecipientRegex, in: text, validator: isValidCandidate) {
            return match
        }
        if let match = firstValidEmailMatch(regex: explicitRecipientRegex, in: text, validator: isValidCandidate) {
            return match
        }
        if let match = firstValidEmailMatch(regex: genericEmailRegex, in: text, groupIndex: 0, validator: isValidCandidate) {
            return match
        }
        return ""
    }

    private static func firstValidEmailMatch(
        regex: NSRegularExpression,
        in text: String,
        groupIndex: Int = 1,
        validator: (String) -> Bool
    ) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard groupIndex < match.numberOfRanges,
                  let swiftRange = Range(match.range(at: groupIndex), in: text) else {
                continue
            }
            let candidate = String(text[swiftRange]).trimmingCharacters(in: CharacterSet(charactersIn: "<>.,;:\"'()"))
            if validator(candidate) {
                return BounceRecoveryStore.normalizeRecipient(candidate)
            }
        }
        return nil
    }

    private static func extractEnhancedStatusCode(from text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        for match in enhancedStatusRegex.matches(in: text, range: range) {
            if match.numberOfRanges > 1,
               let swiftRange = Range(match.range(at: 1), in: text) {
                let code = String(text[swiftRange])
                if code.hasPrefix("4.") || code.hasPrefix("5.") {
                    return code
                }
            }
        }
        return nil
    }

    private static func extractSmtpStatusCode(from text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        if let match = smtpCodePriorityRegex.firstMatch(in: text, range: range),
           match.numberOfRanges > 1,
           let swiftRange = Range(match.range(at: 1), in: text) {
            return String(text[swiftRange])
        }
        for match in smtpCodeFallbackRegex.matches(in: text, range: range) {
            if match.numberOfRanges > 1,
               let swiftRange = Range(match.range(at: 1), in: text) {
                let code = String(text[swiftRange])
                if let intVal = Int(code), (400...499).contains(intVal) || (500...599).contains(intVal) {
                    return code
                }
            }
        }
        return nil
    }

    private static func extractRemoteMta(from text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        for regex in [remoteMtaRegex, reportingMtaRegex] {
            if let match = regex.firstMatch(in: text, range: range),
               match.numberOfRanges > 1,
               let swiftRange = Range(match.range(at: 1), in: text) {
                return String(text[swiftRange]).lowercased()
            }
        }
        return nil
    }

    private static func extractOriginalSubject(from text: String, bounceSubject: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        if let match = originalSubjectRegex.firstMatch(in: text, range: range),
           match.numberOfRanges > 1,
           let swiftRange = Range(match.range(at: 1), in: text) {
            let candidate = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                return candidate
            }
        }
        if let match = quotedSubjectHeaderRegex.firstMatch(in: text, range: range),
           match.numberOfRanges > 1,
           let swiftRange = Range(match.range(at: 1), in: text) {
            let candidate = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                return candidate
            }
        }

        var cleaned = bounceSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "Delivery Status Notification (Failure)",
            "Delivery Status Notification (Delay)",
            "Delivery Status Notification",
            "Undelivered Mail Returned to Sender",
            "Mail delivery failed: returning message to sender",
            "Mail delivery failed",
            "Failure Notice",
            "系统退信",
            "退信通知",
            "邮件无法投递",
            "邮件被退回",
            "Re:",
            "Re：",
        ]
        for prefix in prefixes {
            if cleaned.lowercased().hasPrefix(prefix.lowercased()) {
                cleaned = String(cleaned.dropFirst(prefix.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: ":：-–— ").union(.whitespacesAndNewlines))
            }
        }
        return cleaned.isEmpty ? bounceSubject.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
    }

    private static func extractDiagnosticReason(from text: String, fallbackSnippet: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        if let match = diagnosticCodeRegex.firstMatch(in: text, range: range),
           match.numberOfRanges > 1,
           let swiftRange = Range(match.range(at: 1), in: text) {
            let collapsed = String(text[swiftRange])
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !collapsed.isEmpty {
                return String(collapsed.prefix(240))
            }
        }

        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if let informative = lines.first(where: { line in
            let lower = line.lowercased()
            return smtpCodeFallbackRegex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
                || containsAny(lower, markers: ["user unknown", "mailbox full", "dmarc", "spf", "dkim", "greylist", "rejected", "不存在", "已满", "拒收", "退信"])
        }) {
            return String(informative.prefix(240))
        }

        let snippetTrimmed = fallbackSnippet.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(snippetTrimmed.prefix(240))
    }

    private static func containsAny(_ haystack: String, markers: [String]) -> Bool {
        markers.contains(where: { haystack.contains($0) })
    }

    private static let formulaLeadScalars: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r", "\n"]
    private static let formulaTrimmedScalars: Set<Unicode.Scalar> = ["=", "+", "-", "@"]

    private static func escapeCSVField(_ raw: String, escapeFormulaInjection: Bool) -> String {
        var value = raw
        if escapeFormulaInjection, let first = value.unicodeScalars.first,
           formulaLeadScalars.contains(first) ||
           (value.unicodeScalars.drop(while: { CharacterSet.whitespacesAndNewlines.contains($0) }).first.map {
               formulaTrimmedScalars.contains($0)
           } ?? false) {
            value = "'" + value
        }
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") || value.contains("\r\n")
        if needsQuotes {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }

    private static func escapeMarkdownCell(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
