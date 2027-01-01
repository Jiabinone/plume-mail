import Foundation
import PlumeModels

/// Overall deliverability grade for an in-progress compose draft.
public enum ComposeDeliverabilityGrade: String, Equatable, Sendable {
    case empty
    case clean
    case caution
    case risky
}

/// Severity level for an individual deliverability / spam-risk signal.
public enum ComposeDeliverabilitySeverity: String, Equatable, Sendable {
    case info
    case warning
    case critical
}

/// Deterministic local spam-risk and deliverability signal categories.
public enum ComposeDeliverabilitySignalKind: String, Equatable, Sendable {
    case subjectAllCaps
    case subjectExcessiveSymbols
    case subjectSpamKeywords
    case bodySpamKeywords
    case shortenerUrl
    case rawIpUrl
    case disguisedMarkdownLink
    case riskyTldUrl
    case excessiveLinks
    case linkOnlyBody
    case excessiveSymbolCluster
}

/// Actionable deliverability finding surfaced in the Compose Deliverability Radar popover.
public struct ComposeDeliverabilitySignal: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: ComposeDeliverabilitySignalKind
    public let severity: ComposeDeliverabilitySeverity
    public let deduction: Int
    public let matchCount: Int
    public let evidence: [String]

    public init(
        kind: ComposeDeliverabilitySignalKind,
        severity: ComposeDeliverabilitySeverity,
        deduction: Int,
        matchCount: Int = 1,
        evidence: [String] = []
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.severity = severity
        self.deduction = max(0, deduction)
        self.matchCount = max(1, matchCount)
        self.evidence = Array(evidence.prefix(6))
    }
}

/// Full local heuristic deliverability report for a compose draft.
public struct ComposeDeliverabilityReport: Equatable, Sendable {
    public let score: Int
    public let grade: ComposeDeliverabilityGrade
    public let signals: [ComposeDeliverabilitySignal]
    public let canFixSubject: Bool
    public let normalizedSubjectSuggestion: String?
    public let analyzedLinkCount: Int

    public init(
        score: Int,
        grade: ComposeDeliverabilityGrade,
        signals: [ComposeDeliverabilitySignal],
        canFixSubject: Bool,
        normalizedSubjectSuggestion: String?,
        analyzedLinkCount: Int
    ) {
        self.score = min(100, max(0, score))
        self.grade = grade
        self.signals = signals
        self.canFixSubject = canFixSubject
        self.normalizedSubjectSuggestion = normalizedSubjectSuggestion
        self.analyzedLinkCount = max(0, analyzedLinkCount)
    }
}

/// Pure-Swift, zero-dependency, real-time deliverability & spam-risk radar.
public enum ComposeDeliverabilityEngine: Sendable {
    private static let shortenerHosts: Set<String> = [
        "bit.ly", "tinyurl.com", "t.co", "goo.gl",
        "ow.ly", "is.gd", "dwz.cn", "suo.im",
        "cutt.ly", "rb.gy",
    ]

    private static let riskyTldSuffixes: [String] = [
        ".xyz", ".top", ".click", ".zip", ".tk",
        ".gq", ".ml", ".cf", ".ga",
    ]

    private static let preservedAcronyms: Set<String> = [
        "API", "PR", "CEO", "CTO", "CFO", "COO", "VP", "HR", "IT", "AI", "ML",
        "UI", "UX", "SDK", "CLI", "PDF", "URL", "HTTP", "HTTPS", "TLS", "SSL",
        "DNS", "SMTP", "IMAP", "DKIM", "SPF", "DMARC", "SQL", "JSON", "CSV",
        "HTML", "XML", "AWS", "GCP", "KPI", "OKR", "ROI", "SLA", "NDA", "MVP",
        "SAAS", "B2B", "B2C", "Q1", "Q2", "Q3", "Q4", "FAQ", "FYI", "ASAP",
        "ETA", "ID", "IP", "OS", "VM", "CI", "CD", "DB", "QA", "PM", "EU",
        "US", "UK", "CN", "USD", "CNY", "EUR", "RMB", "IOS", "MACOS",
    ]

    private static let markdownLinkRegex = try! NSRegularExpression(pattern: #"\[([^\]\n]+)\]\((https?://[^\s)\n]+)\)"#, options: [.caseInsensitive])
    private static let bareUrlRegex = try! NSRegularExpression(pattern: #"https?://[^\s<>()\[\]\"']+"#, options: [.caseInsensitive])
    private static let subjectSymbolRegex = try! NSRegularExpression(pattern: #"[!！]{3,}|[?？]{3,}|[$＄]{3,}|[¥￥]{3,}"#, options: [])
    private static let domainLikeAnchorRegex = try! NSRegularExpression(pattern: #"^(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}(?:/[^\s]*)?$"#, options: [])
    private static let ipv4HostRegex = try! NSRegularExpression(pattern: #"^\d{1,3}(?:\.\d{1,3}){3}$"#, options: [])
    private static let ipv6HostRegex = try! NSRegularExpression(pattern: #"^\[?[0-9a-fA-F:]+:[0-9a-fA-F:]+\]?$"#, options: [])

    private struct TriggerPattern {
        let label: String
        let regex: NSRegularExpression
        let subjectOnly: Bool
    }

    private static let englishSafeFreeExclusions: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: #"\bfeel\s+free\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bfree\s+(?:time|slot|slots|to)\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\b(?:bug|error|hands|toll|gluten|sugar|duty|ad|stress|context|lock)-free\b"#, options: [.caseInsensitive]),
        try! NSRegularExpression(pattern: #"\bnot\s+urgent\b|\bnon-urgent\b"#, options: [.caseInsensitive]),
    ]

    private static let triggerPatterns: [TriggerPattern] = [
        ("ACT NOW", #"\bact\s+now\b"#, true, false),
        ("CLICK HERE", #"\bclick\s+here\b"#, true, false),
        ("WIRE TRANSFER", #"\bwire\s+transfer\b"#, true, false),
        ("100% FREE", #"100%\s*free\b"#, true, false),
        ("100% GUARANTEED", #"100%\s*guaranteed\b"#, true, false),
        ("GUARANTEED", #"\bguaranteed\b"#, true, false),
        ("LIMITED TIME", #"\blimited\s+time\b"#, true, false),
        ("RISK FREE", #"\brisk[-\s]+free\b"#, true, false),
        ("EARN MONEY", #"\bearn\s+(?:money|cash)\b"#, true, false),
        ("CASH BONUS", #"\bcash\s+bonus\b"#, true, false),
        ("CLAIM NOW", #"\bclaim\s+(?:now|your\s+prize)\b"#, true, false),
        ("FREE", #"\bfree\b"#, true, false),
        ("URGENT", #"\burgent\b"#, true, false),
        ("100%", #"100%(?!\s*(?:test|coverage|pass|aligned|agree))"#, true, true),
        ("免费", #"免费(?:领|送|试|抽奖|获得|体验)?|免费"#, false, false),
        ("限时", #"限时(?:抢购|特惠|免费|领取)?|限时"#, false, false),
        ("立即领取", #"立即领取"#, false, false),
        ("中奖", #"中奖"#, false, false),
        ("稳赚", #"稳赚(?:不赔)?"#, false, false),
        ("点击领奖", #"点击领奖"#, false, false),
        ("汇款确认", #"汇款确认"#, false, false),
        ("刷单", #"刷单"#, false, false),
        ("零风险", #"零风险"#, false, false),
    ].map { label, pattern, insensitive, subjectOnly in
        TriggerPattern(
            label: label,
            regex: try! NSRegularExpression(pattern: pattern, options: insensitive ? [.caseInsensitive] : []),
            subjectOnly: subjectOnly
        )
    }

    // MARK: - Public API

    /// Analyzes `subject` and `body` locally without any network calls.
    /// Trailing RFC 3676 signature blocks and quoted reply lines (`> ...`) are excluded.
    public static func analyze(
        subject: String,
        body: String,
        signature: String? = nil
    ) -> ComposeDeliverabilityReport {
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let editableBody = ComposeSignatureHelper.splitBodyAndSignature(
            body,
            signature: signature
        ).editableBody
        let nonCodeProse = extractNonQuotedProse(from: editableBody)
        let trimmedBody = nonCodeProse.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedSubject.isEmpty && trimmedBody.isEmpty {
            return ComposeDeliverabilityReport(
                score: 100,
                grade: .empty,
                signals: [],
                canFixSubject: false,
                normalizedSubjectSuggestion: nil,
                analyzedLinkCount: 0
            )
        }

        var signals: [ComposeDeliverabilitySignal] = []

        if let s = evaluateSubjectAllCaps(trimmedSubject) { signals.append(s) }
        if let s = evaluateSubjectSymbols(trimmedSubject) { signals.append(s) }
        if let s = evaluateSubjectKeywords(trimmedSubject) { signals.append(s) }
        if let s = evaluateBodyKeywords(nonCodeProse) { signals.append(s) }

        let linkAnalysis = analyzeLinks(in: nonCodeProse)
        signals.append(contentsOf: linkAnalysis.signals)

        let nonLinkProse = stripLinksForContextCount(from: nonCodeProse)
        let proseCounts = ReaderOutlineExtractor.countWordsAndCjkChars(in: nonLinkProse)

        if linkAnalysis.totalLinkCount > 6 && proseCounts.wordCount < 50 && proseCounts.cjkCharCount < 100 {
            signals.append(ComposeDeliverabilitySignal(
                kind: .excessiveLinks, severity: .warning, deduction: 16,
                matchCount: linkAnalysis.totalLinkCount, evidence: Array(linkAnalysis.displayHosts.prefix(6))
            ))
        }
        if linkAnalysis.totalLinkCount > 0 && proseCounts.wordCount < 4 && proseCounts.cjkCharCount < 8 {
            signals.append(ComposeDeliverabilitySignal(
                kind: .linkOnlyBody, severity: .warning, deduction: 18,
                matchCount: linkAnalysis.totalLinkCount, evidence: Array(linkAnalysis.displayHosts.prefix(6))
            ))
        }
        let symbolClusters = detectExcessiveSymbolClusters(in: nonCodeProse)
        if !symbolClusters.isEmpty {
            signals.append(ComposeDeliverabilitySignal(
                kind: .excessiveSymbolCluster, severity: .info, deduction: 14,
                matchCount: symbolClusters.count, evidence: Array(symbolClusters.prefix(6))
            ))
        }

        let totalDeduction = signals.reduce(0) { $0 + $1.deduction }
        let score = max(0, min(100, 100 - totalDeduction))
        let grade: ComposeDeliverabilityGrade
        if score >= 85 {
            grade = .clean
        } else if score >= 60 {
            grade = .caution
        } else {
            grade = .risky
        }

        let normalizedCandidate = normalizeSubject(subject)
        let canFixSubject = !trimmedSubject.isEmpty && normalizedCandidate != subject
        let suggestion = canFixSubject ? normalizedCandidate : nil

        return ComposeDeliverabilityReport(
            score: score,
            grade: grade,
            signals: signals,
            canFixSubject: canFixSubject,
            normalizedSubjectSuggestion: suggestion,
            analyzedLinkCount: linkAnalysis.totalLinkCount
        )
    }

    /// Safely normalizes an email subject by trimming extra whitespace, collapsing repeated
    /// exclamation/question marks, and converting shouting ALL-CAPS English subjects into
    /// natural sentence case while preserving common acronyms (`API`, `CEO`, `PR`, `PDF`, `Q1`–`Q4`).
    public static func normalizeSubject(_ subject: String) -> String {
        var result = subject
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !result.isEmpty else { return "" }

        // Collapse multiple horizontal spaces.
        result = collapseSpaces(in: result)

        // Collapse consecutive exclamation / question marks.
        result = collapseRepeatedPunctuation(in: result)

        // Convert shouting all-caps English subjects to natural sentence case.
        if shouldConvertAllCapsSubject(result) {
            result = toNaturalSentenceCasePreservingAcronyms(result)
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Deterministic demo sample used when `--demo` showcases the Deliverability Radar.
    public static func demoSample(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "URGENT: Q4 API PARTNER 合作名额限时确认！！！",
                body: """
                您好，

                请查看 Q4 合作方案与日程安排：https://bit.ly/plume-q4

                如有问题欢迎随时沟通。
                """
            )
        }
        return (
            subject: "URGENT: Q4 API PARTNER UPDATE & DECK!!!",
            body: """
            Hi there,

            Please review our Q4 partnership deck before tomorrow's call: https://bit.ly/plume-q4

            Let me know if you have any questions.
            """
        )
    }

    // MARK: - Subject Evaluators

    private static func evaluateSubjectAllCaps(_ subject: String) -> ComposeDeliverabilitySignal? {
        var latinCount = 0
        var upperCount = 0
        for scalar in subject.unicodeScalars {
            if scalar.value >= 65 && scalar.value <= 90 {
                latinCount += 1
                upperCount += 1
            } else if scalar.value >= 97 && scalar.value <= 122 {
                latinCount += 1
            }
        }
        guard latinCount >= 12 else { return nil }
        let ratio = Double(upperCount) / Double(latinCount)
        guard ratio >= 0.65 else { return nil }
        let pct = Int((ratio * 100.0).rounded())
        return ComposeDeliverabilitySignal(
            kind: .subjectAllCaps,
            severity: .warning,
            deduction: 20,
            matchCount: 1,
            evidence: ["\(pct)% CAPS"]
        )
    }

    private static func evaluateSubjectSymbols(_ subject: String) -> ComposeDeliverabilitySignal? {
        guard !subject.isEmpty else { return nil }
        let range = NSRange(subject.startIndex..<subject.endIndex, in: subject)
        let matches = subjectSymbolRegex.matches(in: subject, options: [], range: range)
        guard !matches.isEmpty else { return nil }
        let evidence = matches.compactMap { match -> String? in
            guard let swiftRange = Range(match.range, in: subject) else { return nil }
            return String(subject[swiftRange])
        }
        return ComposeDeliverabilitySignal(
            kind: .subjectExcessiveSymbols,
            severity: .warning,
            deduction: 16,
            matchCount: matches.count,
            evidence: Array(Set(evidence)).sorted()
        )
    }

    private static func evaluateSubjectKeywords(_ subject: String) -> ComposeDeliverabilitySignal? {
        let matched = extractUniqueTriggerLabels(from: subject, isSubject: true)
        guard !matched.isEmpty else { return nil }
        let deduction = min(26, 16 + max(0, matched.count - 1) * 5)
        return ComposeDeliverabilitySignal(
            kind: .subjectSpamKeywords,
            severity: matched.count >= 2 ? .critical : .warning,
            deduction: deduction,
            matchCount: matched.count,
            evidence: Array(matched.prefix(6))
        )
    }

    // MARK: - Body Keyword Evaluator

    private static func evaluateBodyKeywords(_ text: String) -> ComposeDeliverabilitySignal? {
        let matched = extractUniqueTriggerLabels(from: text, isSubject: false)
        guard !matched.isEmpty else { return nil }
        // Deduplicated by unique phrase so repeating a single word cannot inflate the score.
        let deduction = min(30, 16 + max(0, matched.count - 1) * 5)
        return ComposeDeliverabilitySignal(
            kind: .bodySpamKeywords,
            severity: matched.count >= 3 ? .critical : .warning,
            deduction: deduction,
            matchCount: matched.count,
            evidence: Array(matched.prefix(6))
        )
    }

    private static func extractUniqueTriggerLabels(from text: String, isSubject: Bool) -> [String] {
        guard !text.isEmpty else { return [] }
        let sanitized = maskSafeEnglishPhrases(in: text)
        let fullRange = NSRange(sanitized.startIndex..<sanitized.endIndex, in: sanitized)

        var seen: Set<String> = []
        var labels: [String] = []
        for pattern in triggerPatterns {
            if pattern.subjectOnly && !isSubject {
                continue
            }
            if pattern.regex.firstMatch(in: sanitized, options: [], range: fullRange) != nil {
                let key = pattern.label.lowercased()
                if seen.insert(key).inserted {
                    labels.append(pattern.label)
                }
            }
        }
        return labels
    }

    private static func maskSafeEnglishPhrases(in text: String) -> String {
        var result = text
        for regex in englishSafeFreeExclusions {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            let matches = regex.matches(in: result, options: [], range: range)
            for match in matches.reversed() {
                guard let swiftRange = Range(match.range, in: result) else { continue }
                let spaces = String(repeating: " ", count: result[swiftRange].count)
                result.replaceSubrange(swiftRange, with: spaces)
            }
        }
        return result
    }

    // MARK: - Link & URL Analysis

    private struct LinkAnalysisResult {
        let totalLinkCount: Int
        let displayHosts: [String]
        let signals: [ComposeDeliverabilitySignal]
    }

    private static func analyzeLinks(in text: String) -> LinkAnalysisResult {
        guard !text.isEmpty else {
            return LinkAnalysisResult(totalLinkCount: 0, displayHosts: [], signals: [])
        }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)

        var coveredRanges: [NSRange] = []
        var extractedUrls: [String] = []
        var disguisedEvidence: [String] = []

        for match in markdownLinkRegex.matches(in: text, options: [], range: fullRange) {
            coveredRanges.append(match.range)
            guard let anchorRange = Range(match.range(at: 1), in: text),
                  let urlRange = Range(match.range(at: 2), in: text) else {
                continue
            }
            let anchor = String(text[anchorRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawUrl = trimTrailingUrlPunctuation(String(text[urlRange]))
            extractedUrls.append(rawUrl)

            if let anchorHost = extractUrlOrDomainHost(from: anchor),
               let targetHost = normalizedHost(fromUrlString: rawUrl),
               anchorHost != targetHost {
                disguisedEvidence.append("\(anchorHost) → \(targetHost)")
            }
        }

        for match in bareUrlRegex.matches(in: text, options: [], range: fullRange) {
            let overlapsMarkdown = coveredRanges.contains { existing in
                NSIntersectionRange(existing, match.range).length > 0
            }
            guard !overlapsMarkdown,
                  let swiftRange = Range(match.range, in: text) else {
                continue
            }
            let rawUrl = trimTrailingUrlPunctuation(String(text[swiftRange]))
            if !rawUrl.isEmpty {
                extractedUrls.append(rawUrl)
            }
        }

        var shorteners: [String] = []
        var rawIps: [String] = []
        var riskyTlds: [String] = []
        var hosts: [String] = []

        for rawUrl in extractedUrls {
            guard let host = normalizedHost(fromUrlString: rawUrl) else { continue }
            hosts.append(host)

            if isShortenerHost(host) {
                shorteners.append(host)
            }
            if isRawIpHost(host) {
                rawIps.append(host)
            }
            if isRiskyTldHost(host) {
                riskyTlds.append(host)
            }
        }

        var signals: [ComposeDeliverabilitySignal] = []

        func appendLinkSignal(_ kind: ComposeDeliverabilitySignalKind, severity: ComposeDeliverabilitySeverity, items: [String], baseDeduction: Int, perExtra: Int = 0, cap: Int = 30) {
            guard !items.isEmpty else { return }
            let unique = deduplicatedOrdered(items)
            let deduction = perExtra > 0 ? min(cap, baseDeduction + max(0, unique.count - 1) * perExtra) : baseDeduction
            signals.append(ComposeDeliverabilitySignal(
                kind: kind, severity: severity, deduction: deduction,
                matchCount: items.count, evidence: Array(unique.prefix(6))
            ))
        }

        appendLinkSignal(.disguisedMarkdownLink, severity: .critical, items: disguisedEvidence, baseDeduction: 28)
        appendLinkSignal(.rawIpUrl, severity: .critical, items: rawIps, baseDeduction: 26)
        appendLinkSignal(.shortenerUrl, severity: .warning, items: shorteners, baseDeduction: 18, perExtra: 4, cap: 24)
        appendLinkSignal(.riskyTldUrl, severity: .warning, items: riskyTlds, baseDeduction: 18, perExtra: 4, cap: 24)

        return LinkAnalysisResult(
            totalLinkCount: extractedUrls.count,
            displayHosts: deduplicatedOrdered(hosts),
            signals: signals
        )
    }

    private static func trimTrailingUrlPunctuation(_ raw: String) -> String {
        var s = raw
        let trailingSet: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "\"", "'"]
        while let last = s.last, trailingSet.contains(last) {
            s.removeLast()
        }
        return s
    }

    private static func normalizedHost(fromUrlString raw: String) -> String? {
        guard let url = URL(string: raw), let host = url.host?.lowercased(), !host.isEmpty else {
            return nil
        }
        if host.hasPrefix("www.") && host.count > 4 {
            return String(host.dropFirst(4))
        }
        return host
    }

    private static func extractUrlOrDomainHost(from anchor: String) -> String? {
        let trimmed = anchor.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return normalizedHost(fromUrlString: trimmed)
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        if domainLikeAnchorRegex.firstMatch(in: trimmed, options: [], range: range) != nil {
            return normalizedHost(fromUrlString: "https://\(trimmed)")
        }
        return nil
    }

    private static func isShortenerHost(_ host: String) -> Bool {
        shortenerHosts.contains(host) || shortenerHosts.contains { host.hasSuffix("." + $0) }
    }

    private static func isRawIpHost(_ host: String) -> Bool {
        let range = NSRange(host.startIndex..<host.endIndex, in: host)
        if ipv4HostRegex.firstMatch(in: host, options: [], range: range) != nil {
            let octets = host.split(separator: ".").compactMap { Int($0) }
            return octets.count == 4 && octets.allSatisfy { (0...255).contains($0) }
        }
        return ipv6HostRegex.firstMatch(in: host, options: [], range: range) != nil
    }

    private static func isRiskyTldHost(_ host: String) -> Bool {
        riskyTldSuffixes.contains { host.hasSuffix($0) }
    }

    private static func stripLinksForContextCount(from text: String) -> String {
        var result = text
        let mdRange = NSRange(result.startIndex..<result.endIndex, in: result)
        let mdMatches = markdownLinkRegex.matches(in: result, options: [], range: mdRange)
        for match in mdMatches.reversed() {
            guard let fullSwift = Range(match.range, in: result),
                  let anchorSwift = Range(match.range(at: 1), in: result) else {
                continue
            }
            let anchor = String(result[anchorSwift])
            let replacement = extractUrlOrDomainHost(from: anchor) == nil ? anchor : " "
            result.replaceSubrange(fullSwift, with: replacement)
        }

        let bareRange = NSRange(result.startIndex..<result.endIndex, in: result)
        let bareMatches = bareUrlRegex.matches(in: result, options: [], range: bareRange)
        for match in bareMatches.reversed() {
            guard let swiftRange = Range(match.range, in: result) else { continue }
            result.replaceSubrange(swiftRange, with: " ")
        }
        return result
    }

    // MARK: - Symbol & Emoji Clusters

    private static func detectExcessiveSymbolClusters(in text: String) -> [String] {
        var clusters: [String] = []
        var current = ""

        func flush() {
            if current.count >= 4 {
                clusters.append(current)
            }
            current.removeAll(keepingCapacity: true)
        }

        for ch in text {
            if isEmphasisOrEmojiSymbol(ch) {
                current.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return deduplicatedOrdered(clusters)
    }

    private static func isEmphasisOrEmojiSymbol(_ ch: Character) -> Bool {
        switch ch {
        case "!", "！", "?", "？", "$", "＄", "¥", "￥", "★", "☆", "※", "‼", "⁉":
            return true
        default:
            break
        }
        let scalars = ch.unicodeScalars
        guard let first = scalars.first else { return false }
        if first.properties.isEmojiPresentation {
            return true
        }
        return scalars.contains { $0.value == 0xFE0F }
    }

    // MARK: - Subject Normalization Helpers

    private static func collapseSpaces(in text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        var lastWasSpace = false
        for ch in text {
            if ch.isWhitespace {
                if !lastWasSpace {
                    out.append(" ")
                    lastWasSpace = true
                }
            } else {
                out.append(ch)
                lastWasSpace = false
            }
        }
        return out
    }

    private static func collapseRepeatedPunctuation(in text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        var lastBangOrQuestion: Character? = nil

        for ch in text {
            if ch == "!" || ch == "！" || ch == "?" || ch == "？" {
                if lastBangOrQuestion == ch {
                    continue
                }
                lastBangOrQuestion = ch
                out.append(ch)
            } else {
                lastBangOrQuestion = nil
                out.append(ch)
            }
        }
        return out
    }

    private static func shouldConvertAllCapsSubject(_ text: String) -> Bool {
        var latinCount = 0
        var lowerCount = 0
        var upperCount = 0
        for scalar in text.unicodeScalars {
            if scalar.value >= 65 && scalar.value <= 90 {
                latinCount += 1
                upperCount += 1
            } else if scalar.value >= 97 && scalar.value <= 122 {
                latinCount += 1
                lowerCount += 1
            }
        }
        guard lowerCount == 0, upperCount >= 4, latinCount >= 4 else {
            return false
        }
        // Only treat as shouting if at least one uppercase Latin word is NOT a preserved acronym.
        let words = text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.contains { word in
            let hasLatin = word.unicodeScalars.contains { $0.value >= 65 && $0.value <= 90 }
            return hasLatin && !isPreservedAcronym(word)
        }
    }

    private static func toNaturalSentenceCasePreservingAcronyms(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)

        var token = ""
        var needsSentenceCapital = true

        func flushToken() {
            guard !token.isEmpty else { return }
            if isPreservedAcronym(token) {
                result.append(token.uppercased())
                needsSentenceCapital = false
            } else if needsSentenceCapital {
                let lowered = token.lowercased()
                if let first = lowered.first {
                    result.append(String(first).uppercased())
                    result.append(contentsOf: lowered.dropFirst())
                }
                needsSentenceCapital = false
            } else {
                result.append(token.lowercased())
            }
            token.removeAll(keepingCapacity: true)
        }

        for ch in text {
            if ch.isLetter || ch.isNumber {
                token.append(ch)
            } else {
                flushToken()
                result.append(ch)
                if ch == "." || ch == "!" || ch == "！" || ch == "?" || ch == "？" {
                    needsSentenceCapital = true
                }
            }
        }
        flushToken()
        return result
    }

    private static func isPreservedAcronym(_ word: String) -> Bool {
        let upper = word.uppercased()
        if preservedAcronyms.contains(upper) {
            return true
        }
        // Preserve Q1..Q4 even if regex/token variations appear.
        if upper.count == 2, upper.first == "Q", let digit = upper.last, ("1"..."4").contains(digit) {
            return true
        }
        return false
    }

    // MARK: - Line / Block Normalization

    private static func extractNonQuotedProse(from rawBody: String) -> String {
        let normalized = rawBody
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false)
        var kept: [Substring] = []
        kept.reserveCapacity(lines.count)
        var activeFence: String? = nil

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let fence = activeFence {
                if trimmed.hasPrefix(fence) { activeFence = nil }
                continue
            }
            if let openingFence = fencePrefix(trimmed) {
                activeFence = openingFence
                continue
            }
            if trimmed.hasPrefix(">") { continue }
            kept.append(line)
        }
        return kept.map(String.init).joined(separator: "\n")
    }

    private static func fencePrefix(_ trimmedLine: String) -> String? {
        if trimmedLine.hasPrefix("```") { return "```" }
        if trimmedLine.hasPrefix("~~~") { return "~~~" }
        return nil
    }

    private static func deduplicatedOrdered(_ items: [String]) -> [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for item in items {
            if seen.insert(item).inserted {
                ordered.append(item)
            }
        }
        return ordered
    }
}
