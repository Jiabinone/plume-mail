import Foundation

/// High-signal PII and credential categories detected locally by `MessageRedactionEngine`.
public enum RedactionCategory: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case secret
    case otpCode
    case paymentCard
    case phone
    case email
    case governmentId
    case ipAddress

    public var id: String { rawValue }

    /// Deterministic precedence when two candidate spans overlap.
    public var priority: Int {
        switch self {
        case .secret: 7
        case .paymentCard: 6
        case .governmentId: 5
        case .email: 4
        case .phone: 3
        case .otpCode: 2
        case .ipAddress: 1
        }
    }

    /// Canonical tag suffix used by `.labeledTag` (`[REDACTED:<TAG>]`).
    public var tagToken: String {
        switch self {
        case .secret: "SECRET"
        case .otpCode: "OTP"
        case .paymentCard: "CARD"
        case .phone: "PHONE"
        case .email: "EMAIL"
        case .governmentId: "ID"
        case .ipAddress: "IP"
        }
    }

    /// SF Symbol name representing this category in the Redaction Studio UI.
    public var systemImage: String {
        switch self {
        case .secret: "key.fill"
        case .otpCode: "number.square.fill"
        case .paymentCard: "creditcard.fill"
        case .phone: "phone.fill"
        case .email: "envelope.fill"
        case .governmentId: "person.text.rectangle.fill"
        case .ipAddress: "network"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        let key: String = switch self {
        case .secret: "redaction.category.secret"
        case .otpCode: "redaction.category.otp_code"
        case .paymentCard: "redaction.category.payment_card"
        case .phone: "redaction.category.phone"
        case .email: "redaction.category.email"
        case .governmentId: "redaction.category.government_id"
        case .ipAddress: "redaction.category.ip_address"
        }
        return MessageRedactionL10n.string(key, localeCode: localeCode)
    }
}

/// Masking style applied to active findings.
public enum RedactionStyle: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case labeledTag
    case bullets
    case partialLast4

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        let key: String = switch self {
        case .labeledTag: "redaction.style.labeled_tag"
        case .bullets: "redaction.style.bullets"
        case .partialLast4: "redaction.style.partial_last4"
        }
        return MessageRedactionL10n.string(key, localeCode: localeCode)
    }
}

/// Part of the message where a finding was detected.
public enum RedactionTarget: String, Codable, Sendable, Hashable {
    case subject
    case body
}

/// A single sensitive match located within the message subject or body.
public struct RedactionFinding: Identifiable, Hashable, Sendable {
    public let id: String
    public let target: RedactionTarget
    public let category: RedactionCategory
    public let matchedText: String
    public let utf16Start: Int
    public let utf16Length: Int

    public var nsRange: NSRange {
        NSRange(location: utf16Start, length: utf16Length)
    }

    public init(
        target: RedactionTarget,
        category: RedactionCategory,
        matchedText: String,
        utf16Start: Int,
        utf16Length: Int
    ) {
        self.target = target
        self.category = category
        self.matchedText = matchedText
        self.utf16Start = utf16Start
        self.utf16Length = utf16Length
        self.id = "\(target.rawValue):\(category.rawValue):\(utf16Start):\(utf16Length)"
    }

    /// Computes the replacement text for this finding under the requested `RedactionStyle`.
    public func maskedReplacement(style: RedactionStyle) -> String {
        switch style {
        case .labeledTag:
            return "[REDACTED:\(category.tagToken)]"
        case .bullets:
            return "••••••••"
        case .partialLast4:
            switch category {
            case .paymentCard, .phone, .governmentId:
                let alnumChars = matchedText.filter { $0.isNumber || $0.isLetter }
                if alnumChars.count >= 5 {
                    return "••••\(String(alnumChars.suffix(4)))"
                }
                return "••••••••"
            case .secret, .otpCode, .email, .ipAddress:
                return "[REDACTED:\(category.tagToken)]"
            }
        }
    }
}

/// Scan output for a message's subject and plain-text body.
public struct MessageRedactionReport: Sendable, Equatable {
    public let subject: String
    public let body: String
    public let subjectFindings: [RedactionFinding]
    public let bodyFindings: [RedactionFinding]

    public init(
        subject: String,
        body: String,
        subjectFindings: [RedactionFinding],
        bodyFindings: [RedactionFinding]
    ) {
        self.subject = subject
        self.body = body
        self.subjectFindings = subjectFindings
        self.bodyFindings = bodyFindings
    }

    public var allFindings: [RedactionFinding] {
        subjectFindings + bodyFindings
    }

    public var totalCount: Int {
        subjectFindings.count + bodyFindings.count
    }

    public var countByCategory: [RedactionCategory: Int] {
        var counts: [RedactionCategory: Int] = [:]
        for finding in allFindings {
            counts[finding.category, default: 0] += 1
        }
        return counts
    }

    public func isFindingActive(
        _ finding: RedactionFinding,
        disabledCategories: Set<RedactionCategory>,
        excludedFindingIds: Set<String>
    ) -> Bool {
        !disabledCategories.contains(finding.category) && !excludedFindingIds.contains(finding.id)
    }

    public func activeFindings(
        disabledCategories: Set<RedactionCategory> = [],
        excludedFindingIds: Set<String> = []
    ) -> [RedactionFinding] {
        allFindings.filter {
            isFindingActive($0, disabledCategories: disabledCategories, excludedFindingIds: excludedFindingIds)
        }
    }
}

/// A contiguous segment of text produced for rich preview highlighting in SwiftUI.
public struct RedactedTextSegment: Identifiable, Sendable, Equatable {
    public let id: String
    public let text: String
    public let finding: RedactionFinding?
    public let isRedacted: Bool

    public init(id: String, text: String, finding: RedactionFinding?, isRedacted: Bool) {
        self.id = id
        self.text = text
        self.finding = finding
        self.isRedacted = isRedacted
    }
}

/// Deterministic, 100% offline PII and secret redaction engine.
public enum MessageRedactionEngine {

    // MARK: - Compiled Regexes

    private static let secretPatterns: [NSRegularExpression] = compileAll([
        // OpenAI / Anthropic / Stripe secret & publishable keys
        #"\bsk-(?:proj-|live-|test-|ant-api\d*-)?[A-Za-z0-9_-]{16,}\b"#,
        #"\b(?:sk|pk|rk)_(?:live|test)_[A-Za-z0-9]{16,}\b"#,
        // GitHub tokens
        #"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b"#,
        #"\bgithub_pat_[A-Za-z0-9_]{20,}\b"#,
        // AWS access keys
        #"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#,
        // Slack tokens
        #"\bxox[baprs]-[0-9A-Za-z-]{10,}\b"#,
        // Google API keys
        #"\bAIza[0-9A-Za-z_-]{20,}\b"#,
        // JWTs (header.payload.signature)
        #"\beyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b"#,
        // Authorization Bearer tokens
        #"(?i)\bBearer[ \t]+[A-Za-z0-9._~+/=-]{12,}"#,
    ])

    private static let paymentCardRegex = compile(
        #"(?<![\dA-Za-z+])(?:\d[ -]?){12,18}\d(?![\dA-Za-z])"#
    )

    private static let ssnRegex = compile(
        #"(?<![\dA-Za-z-])\d{3}-\d{2}-\d{4}(?![\dA-Za-z-])"#
    )

    private static let cnIdRegex = compile(
        #"(?<![\dA-Za-z])[1-8]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[0-9Xx](?![\dA-Za-z])"#
    )

    private static let emailRegex = compile(
        #"(?<![A-Za-z0-9_%+-])(?<![A-Za-z0-9]\.)[A-Za-z0-9._%+-]+@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,24}(?![A-Za-z0-9_%+-]|(?:\.[A-Za-z0-9]))"#
    )

    private static let cnMobileRegex = compile(
        #"(?<![\dA-Za-z/])(?:\+?86[ -]?)?1[3-9]\d(?:[ -]?\d{4}){2}(?![\dA-Za-z/])"#
    )

    private static let usPhoneRegex = compile(
        #"(?<![\dA-Za-z/])(?:\+?1[ -]?)?(?:\([2-9]\d{2}\)[ -]?|[2-9]\d{2}[ -])[2-9]\d{2}[ -]\d{4}(?![\dA-Za-z/])"#
    )

    private static let intlPhoneRegex = compile(
        #"(?<![\dA-Za-z/])\+[1-9]\d{0,2}(?:[ -]?\(?\d{1,4}\)?){2,5}(?![\dA-Za-z/])"#
    )

    private static let otpAfterKeywordRegex = compile(
        #"(?i)(?:verification[ \t]+code|security[ \t]+code|auth(?:entication)?[ \t]+code|login[ \t]+code|one[- ]time[ \t]+(?:password|code)|passcode|otp|2fa(?:[ \t]+code)?|mfa(?:[ \t]+code)?|pin[ \t]+code|code|验证码|动态码|校验码|安全码|认证码|登录码)[ \t]*(?:is|was|[:：#是为])?[ \t]*(\d{4,8})(?![\dA-Za-z])"#
    )

    private static let otpBeforeKeywordRegex = compile(
        #"(?i)(?<![\dA-Za-z])(\d{4,8})[ \t]+(?:is[ \t]+your[ \t]+|为您的?|是您的?)(?:verification[ \t]+code|security[ \t]+code|otp|one[- ]time[ \t]+(?:password|code)|passcode|验证码|动态码|校验码)"#
    )

    private static let nonOtpCodePrefixRegex = compile(
        #"(?i)\b(?:status|error|exit|http|https|response|zip|postal|area|country|currency|color|source|qr|bar|promo|coupon|discount|invite|referral)\s+code\b"#
    )

    private static let ipv4Regex = compile(
        #"(?<![\dvV.])(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?![\d.])"#
    )

    // MARK: - Public API

    /// Scans the given subject and plain-text body locally and returns non-overlapping findings.
    public static func scan(subject: String, body: String) -> MessageRedactionReport {
        MessageRedactionReport(
            subject: subject,
            body: body,
            subjectFindings: scanText(subject, target: .subject),
            bodyFindings: scanText(body, target: .body)
        )
    }

    /// Scans a `MessageDetail` using its subject and plain-text body.
    public static func scan(detail: MessageDetail) -> MessageRedactionReport {
        scan(subject: detail.summary.subject, body: detail.textBody)
    }

    /// Scans a single text string for a given target and resolves any overlapping matches.
    public static func scanText(_ text: String, target: RedactionTarget = .body) -> [RedactionFinding] {
        guard !text.isEmpty else { return [] }
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        var candidates: [RedactionFinding] = []
        for regex in secretPatterns {
            collectMatches(regex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .secret, into: &candidates)
        }
        collectMatches(paymentCardRegex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .paymentCard, into: &candidates) {
            passesLuhnCheck($0.filter(\.isNumber))
        }
        collectMatches(ssnRegex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .governmentId, into: &candidates) {
            isValidSsnFormat($0)
        }
        collectMatches(cnIdRegex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .governmentId, into: &candidates) {
            isValidCnResidentIdFormat($0)
        }
        collectMatches(emailRegex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .email, into: &candidates) {
            isPlausibleEmail($0)
        }
        let phoneRules: [(NSRegularExpression?, ClosedRange<Int>)] = [
            (cnMobileRegex, 11...13),
            (usPhoneRegex, 10...11),
            (intlPhoneRegex, 8...15),
        ]
        for (regex, digitBounds) in phoneRules {
            collectMatches(regex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .phone, into: &candidates) {
                digitBounds.contains($0.filter(\.isNumber).count)
            }
        }
        collectOtpFindings(in: text, nsText: nsText, fullRange: fullRange, target: target, into: &candidates)
        collectMatches(ipv4Regex, in: text, nsText: nsText, fullRange: fullRange, target: target, category: .ipAddress, into: &candidates)

        return resolveOverlaps(candidates)
    }

    /// Applies redaction replacements to `text` for active findings under `style`.
    public static func applyRedaction(
        to text: String,
        findings: [RedactionFinding],
        disabledCategories: Set<RedactionCategory> = [],
        excludedFindingIds: Set<String> = [],
        style: RedactionStyle = .labeledTag
    ) -> String {
        guard !text.isEmpty else { return text }

        let active = findings
            .filter { !disabledCategories.contains($0.category) && !excludedFindingIds.contains($0.id) }
            .sorted { $0.utf16Start > $1.utf16Start }

        guard !active.isEmpty else { return text }

        let mutable = NSMutableString(string: text)
        for finding in active {
            let range = finding.nsRange
            guard range.location != NSNotFound,
                  range.location >= 0,
                  range.location + range.length <= mutable.length else {
                continue
            }
            mutable.replaceCharacters(in: range, with: finding.maskedReplacement(style: style))
        }
        return mutable as String
    }

    /// Builds ordered text segments for rendering either redacted preview or highlighted original preview.
    public static func buildPreviewSegments(
        text: String,
        findings: [RedactionFinding],
        disabledCategories: Set<RedactionCategory> = [],
        excludedFindingIds: Set<String> = [],
        style: RedactionStyle = .labeledTag,
        showOriginalHighlighted: Bool = false
    ) -> [RedactedTextSegment] {
        guard !text.isEmpty else { return [] }
        let sorted = findings.sorted { $0.utf16Start < $1.utf16Start }
        guard !sorted.isEmpty else {
            return [RedactedTextSegment(id: "plain:0", text: text, finding: nil, isRedacted: false)]
        }

        let nsText = text as NSString
        var segments: [RedactedTextSegment] = []
        var cursor = 0

        for finding in sorted {
            let start = finding.utf16Start
            let length = finding.utf16Length
            guard start >= cursor, start + length <= nsText.length else { continue }

            if start > cursor {
                let plainRange = NSRange(location: cursor, length: start - cursor)
                segments.append(
                    RedactedTextSegment(
                        id: "plain:\(cursor)",
                        text: nsText.substring(with: plainRange),
                        finding: nil,
                        isRedacted: false
                    )
                )
            }

            let isActive = !disabledCategories.contains(finding.category) && !excludedFindingIds.contains(finding.id)
            let displayText: String
            if showOriginalHighlighted || !isActive {
                displayText = finding.matchedText
            } else {
                displayText = finding.maskedReplacement(style: style)
            }

            segments.append(
                RedactedTextSegment(
                    id: "finding:\(finding.id)",
                    text: displayText,
                    finding: finding,
                    isRedacted: isActive
                )
            )
            cursor = start + length
        }

        if cursor < nsText.length {
            let tailRange = NSRange(location: cursor, length: nsText.length - cursor)
            segments.append(
                RedactedTextSegment(
                    id: "plain:\(cursor)",
                    text: nsText.substring(with: tailRange),
                    finding: nil,
                    isRedacted: false
                )
            )
        }

        return segments
    }

    /// Renders a clean, shareable Markdown document with redacted subject, header metadata, and body.
    public static func renderRedactedMarkdown(
        detail: MessageDetail,
        report: MessageRedactionReport,
        disabledCategories: Set<RedactionCategory> = [],
        excludedFindingIds: Set<String> = [],
        style: RedactionStyle = .labeledTag,
        labels: [String] = [],
        localeCode: String = "en"
    ) -> String {
        let redactedSubject = applyRedaction(
            to: report.subject,
            findings: report.subjectFindings,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: style
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        let title = redactedSubject.isEmpty ? "Message" : redactedSubject
        let redactedBody = applyRedaction(
            to: report.body,
            findings: report.bodyFindings,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: style
        )

        let fromText = redactHeaderValue(
            detail.summary.from.displayHeaderValue,
            disabledCategories: disabledCategories,
            style: style
        )
        let toText = detail.summary.to.map {
            redactHeaderValue($0.displayHeaderValue, disabledCategories: disabledCategories, style: style)
        }.joined(separator: ", ")
        let ccText = detail.cc.map {
            redactHeaderValue($0.displayHeaderValue, disabledCategories: disabledCategories, style: style)
        }.joined(separator: ", ")
        let dateText = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: localeCode))
        )

        var lines: [String] = [
            "# \(title)",
            "",
            "- **\(MessageRedactionL10n.string("redaction.markdown.from", localeCode: localeCode)):** \(fromText)",
        ]
        if !toText.isEmpty {
            lines.append("- **\(MessageRedactionL10n.string("redaction.markdown.to", localeCode: localeCode)):** \(toText)")
        }
        if !ccText.isEmpty {
            lines.append("- **\(MessageRedactionL10n.string("redaction.markdown.cc", localeCode: localeCode)):** \(ccText)")
        }
        lines.append("- **\(MessageRedactionL10n.string("redaction.markdown.date", localeCode: localeCode)):** \(dateText)")
        if !labels.isEmpty {
            lines.append("- **\(MessageRedactionL10n.string("redaction.markdown.labels", localeCode: localeCode)):** \(labels.joined(separator: ", "))")
        }
        lines.append("")
        lines.append("---")
        lines.append("")
        lines.append(redactedBody.trimmingCharacters(in: .newlines))
        lines.append("")
        lines.append("_\(MessageRedactionL10n.string("redaction.markdown.redacted_note", localeCode: localeCode))_")
        return lines.joined(separator: "\n")
    }

    /// Produces a pre-sanitized subject and forwarded body ready to populate the Compose window.
    public static func renderSafeForward(
        detail: MessageDetail,
        report: MessageRedactionReport,
        disabledCategories: Set<RedactionCategory> = [],
        excludedFindingIds: Set<String> = [],
        style: RedactionStyle = .labeledTag,
        localeCode: String = "en"
    ) -> (subject: String, body: String) {
        let redactedSubject = applyRedaction(
            to: report.subject,
            findings: report.subjectFindings,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: style
        )
        let lower = redactedSubject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let forwardSubject = (lower.hasPrefix("fwd:") || lower.hasPrefix("fw:"))
            ? redactedSubject
            : "Fwd: \(redactedSubject)"

        let redactedFrom = redactHeaderValue(
            detail.summary.from.displayHeaderValue,
            disabledCategories: disabledCategories,
            style: style
        )
        let dateText = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: localeCode))
        )
        let forwardHeader = MessageRedactionL10n.format(
            "redaction.forward.header",
            localeCode: localeCode,
            redactedFrom,
            dateText,
            redactedSubject
        )
        let redactedBody = applyRedaction(
            to: report.body,
            findings: report.bodyFindings,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: style
        )

        return (
            subject: forwardSubject,
            body: "\n\n\(forwardHeader)\n\n\(redactedBody)"
        )
    }

    // MARK: - Luhn & Validation Helpers

    /// Validates a card digit string using the ISO/IEC 7812 Luhn mod-10 checksum.
    public static func passesLuhnCheck(_ rawDigits: String) -> Bool {
        let digits = rawDigits.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else { return false }
        if Set(digits).count <= 1 {
            return false
        }

        var sum = 0
        var shouldDouble = false
        for digit in digits.reversed() {
            if shouldDouble {
                let doubled = digit * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += digit
            }
            shouldDouble.toggle()
        }
        return sum % 10 == 0
    }

    // MARK: - Private Scanners

    private static func redactHeaderValue(
        _ raw: String,
        disabledCategories: Set<RedactionCategory>,
        style: RedactionStyle
    ) -> String {
        let headerFindings = scanText(raw, target: .body)
        return applyRedaction(
            to: raw,
            findings: headerFindings,
            disabledCategories: disabledCategories,
            excludedFindingIds: [],
            style: style
        )
    }

    private static func collectMatches(
        _ regex: NSRegularExpression?,
        in text: String,
        nsText: NSString,
        fullRange: NSRange,
        target: RedactionTarget,
        category: RedactionCategory,
        into out: inout [RedactionFinding],
        validate: (String) -> Bool = { _ in true }
    ) {
        regex?.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
            guard let range = match?.range, range.location != NSNotFound, range.length > 0 else { return }
            let matched = nsText.substring(with: range)
            guard validate(matched) else { return }
            out.append(
                RedactionFinding(
                    target: target,
                    category: category,
                    matchedText: matched,
                    utf16Start: range.location,
                    utf16Length: range.length
                )
            )
        }
    }

    private static func collectOtpFindings(
        in text: String,
        nsText: NSString,
        fullRange: NSRange,
        target: RedactionTarget,
        into out: inout [RedactionFinding]
    ) {
        otpAfterKeywordRegex?.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
            guard let match, match.numberOfRanges >= 2 else { return }
            let wholeRange = match.range(at: 0)
            let codeRange = match.range(at: 1)
            guard wholeRange.location != NSNotFound,
                  codeRange.location != NSNotFound,
                  codeRange.length > 0 else { return }

            let wholeText = nsText.substring(with: wholeRange)
            if let prefixRegex = nonOtpCodePrefixRegex,
               prefixRegex.firstMatch(in: wholeText, options: [], range: NSRange(location: 0, length: (wholeText as NSString).length)) != nil {
                return
            }
            // Check 16 UTF-16 units before wholeRange for "status code", "zip code", etc.
            let lookbackStart = max(0, wholeRange.location - 16)
            let lookbackRange = NSRange(location: lookbackStart, length: (wholeRange.location + wholeRange.length) - lookbackStart)
            let contextSlice = nsText.substring(with: lookbackRange)
            if let prefixRegex = nonOtpCodePrefixRegex,
               prefixRegex.firstMatch(in: contextSlice, options: [], range: NSRange(location: 0, length: (contextSlice as NSString).length)) != nil {
                return
            }

            out.append(
                RedactionFinding(
                    target: target,
                    category: .otpCode,
                    matchedText: nsText.substring(with: codeRange),
                    utf16Start: codeRange.location,
                    utf16Length: codeRange.length
                )
            )
        }

        otpBeforeKeywordRegex?.enumerateMatches(in: text, options: [], range: fullRange) { match, _, _ in
            guard let match, match.numberOfRanges >= 2 else { return }
            let codeRange = match.range(at: 1)
            guard codeRange.location != NSNotFound, codeRange.length > 0 else { return }
            out.append(
                RedactionFinding(
                    target: target,
                    category: .otpCode,
                    matchedText: nsText.substring(with: codeRange),
                    utf16Start: codeRange.location,
                    utf16Length: codeRange.length
                )
            )
        }
    }

    private static func resolveOverlaps(_ candidates: [RedactionFinding]) -> [RedactionFinding] {
        guard !candidates.isEmpty else { return [] }
        let ranked = candidates.sorted { lhs, rhs in
            if lhs.category.priority != rhs.category.priority {
                return lhs.category.priority > rhs.category.priority
            }
            if lhs.utf16Length != rhs.utf16Length {
                return lhs.utf16Length > rhs.utf16Length
            }
            return lhs.utf16Start < rhs.utf16Start
        }

        var accepted: [RedactionFinding] = []
        for candidate in ranked {
            let candidateRange = candidate.nsRange
            let overlaps = accepted.contains { existing in
                NSIntersectionRange(existing.nsRange, candidateRange).length > 0
            }
            if !overlaps {
                accepted.append(candidate)
            }
        }
        return accepted.sorted { $0.utf16Start < $1.utf16Start }
    }

    // MARK: - Format Guards

    private static func isValidSsnFormat(_ ssn: String) -> Bool {
        let parts = ssn.split(separator: "-")
        guard parts.count == 3,
              let area = Int(parts[0]),
              let group = Int(parts[1]),
              let serial = Int(parts[2]) else {
            return false
        }
        guard area != 0, area != 666, !(900...999).contains(area) else { return false }
        guard group != 0, serial != 0 else { return false }
        return true
    }

    private static func isValidCnResidentIdFormat(_ id: String) -> Bool {
        guard id.count == 18 else { return false }
        let monthStart = id.index(id.startIndex, offsetBy: 10)
        let monthEnd = id.index(monthStart, offsetBy: 2)
        let dayEnd = id.index(monthEnd, offsetBy: 2)
        guard let month = Int(id[monthStart..<monthEnd]),
              let day = Int(id[monthEnd..<dayEnd]) else {
            return false
        }
        switch month {
        case 2: return (1...29).contains(day)
        case 4, 6, 9, 11: return (1...30).contains(day)
        case 1, 3, 5, 7, 8, 10, 12: return (1...31).contains(day)
        default: return false
        }
    }

    private static func isPlausibleEmail(_ email: String) -> Bool {
        let parts = email.split(separator: "@", maxSplits: 1)
        guard parts.count == 2 else { return false }
        let local = parts[0]
        let domain = parts[1]
        guard !local.isEmpty,
              !local.hasPrefix("."),
              !local.hasSuffix("."),
              !domain.hasPrefix("."),
              !domain.hasSuffix("."),
              !domain.hasPrefix("-"),
              !domain.hasSuffix("-"),
              !domain.contains("..") else {
            return false
        }
        return true
    }

    private static func compile(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [])
    }

    private static func compileAll(_ patterns: [String]) -> [NSRegularExpression] {
        patterns.compactMap(compile)
    }
}

private extension EmailAddress {
    var displayHeaderValue: String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "\(name) <\(address)>"
        }
        return address
    }
}
