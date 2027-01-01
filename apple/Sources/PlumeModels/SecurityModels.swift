import Foundation

public enum AuthCheckStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case pass
    case fail
    case softfail
    case neutral
    case none

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("security.auth.status.\(rawValue)", localeCode: localeCode)
    }
}

public struct EmailAuthResults: Codable, Sendable, Hashable {
    public var spf: AuthCheckStatus
    public var dkim: AuthCheckStatus
    public var dmarc: AuthCheckStatus

    public static let empty = EmailAuthResults(spf: .none, dkim: .none, dmarc: .none)

    public var hasAnyResult: Bool {
        spf != .none || dkim != .none || dmarc != .none
    }

    public init(
        spf: AuthCheckStatus = .none,
        dkim: AuthCheckStatus = .none,
        dmarc: AuthCheckStatus = .none
    ) {
        self.spf = spf
        self.dkim = dkim
        self.dmarc = dmarc
    }

    enum CodingKeys: String, CodingKey {
        case spf, dkim, dmarc
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.spf = try c.decodeIfPresent(AuthCheckStatus.self, forKey: .spf) ?? .none
        self.dkim = try c.decodeIfPresent(AuthCheckStatus.self, forKey: .dkim) ?? .none
        self.dmarc = try c.decodeIfPresent(AuthCheckStatus.self, forKey: .dmarc) ?? .none
    }
}

public enum SecurityRiskLevel: String, Codable, Sendable, CaseIterable, Hashable {
    case none
    case caution
    case high
}

public enum SecuritySignalKind: String, Codable, Sendable, CaseIterable, Hashable {
    case dmarcFail = "dmarc_fail"
    case spfFail = "spf_fail"
    case dkimFail = "dkim_fail"
    case displayNameSpoof = "display_name_spoof"
    case replyToMismatch = "reply_to_mismatch"
    case punycodeOrHomograph = "punycode_or_homograph"
    case mismatchedLinks = "mismatched_links"
    case domainPolicySuspicious = "domain_policy_suspicious"
    case domainPolicyBlocked = "domain_policy_blocked"

    public func localizedDescription(localeCode: String) -> String {
        L10n.string("security.signal.\(rawValue)", localeCode: localeCode)
    }
}

public enum DomainTrustLevel: String, Codable, Sendable, CaseIterable, Hashable, Identifiable {
    case trusted
    case suspicious
    case blocked

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .trusted:
            return L10n.string("security.policy.level.trusted", localeCode: localeCode)
        case .suspicious:
            return L10n.string("security.policy.level.suspicious", localeCode: localeCode)
        case .blocked:
            return L10n.string("security.policy.level.blocked", localeCode: localeCode)
        }
    }

    public var symbolName: String {
        switch self {
        case .trusted:
            return "checkmark.shield.fill"
        case .suspicious:
            return "exclamationmark.shield.fill"
        case .blocked:
            return "xmark.shield.fill"
        }
    }
}

public struct DomainTrustPolicy: Codable, Sendable, Hashable, Identifiable {
    public var id: String { domain }
    public var domain: String
    public var level: DomainTrustLevel
    public var note: String
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case domain, level, note
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        domain: String,
        level: DomainTrustLevel,
        note: String = "",
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.domain = domain
        self.level = level
        self.note = note
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.domain = try c.decode(String.self, forKey: .domain)
        self.level = try c.decode(DomainTrustLevel.self, forKey: .level)
        self.note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        self.createdAtTs = try c.decodeIfPresent(Int64.self, forKey: .createdAtTs) ?? 0
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }
}

public struct TrackerHostStat: Codable, Sendable, Hashable, Identifiable {
    public var id: String { host }
    public var host: String
    public var blockedCount: Int
    public var messageCount: Int

    enum CodingKeys: String, CodingKey {
        case host
        case blockedCount = "blocked_count"
        case messageCount = "message_count"
    }

    public init(host: String, blockedCount: Int, messageCount: Int) {
        self.host = host
        self.blockedCount = blockedCount
        self.messageCount = messageCount
    }
}

public struct PrivacyShieldStats: Codable, Sendable, Hashable {
    public var totalTrackersBlocked: Int
    public var messagesScanned: Int
    public var messagesWithTrackers: Int
    public var topTrackerHosts: [TrackerHostStat]
    public var trustedPolicyCount: Int
    public var suspiciousPolicyCount: Int
    public var blockedPolicyCount: Int

    public static let empty = PrivacyShieldStats()

    public var totalPolicyCount: Int {
        trustedPolicyCount + suspiciousPolicyCount + blockedPolicyCount
    }

    enum CodingKeys: String, CodingKey {
        case totalTrackersBlocked = "total_trackers_blocked"
        case messagesScanned = "messages_scanned"
        case messagesWithTrackers = "messages_with_trackers"
        case topTrackerHosts = "top_tracker_hosts"
        case trustedPolicyCount = "trusted_policy_count"
        case suspiciousPolicyCount = "suspicious_policy_count"
        case blockedPolicyCount = "blocked_policy_count"
    }

    public init(
        totalTrackersBlocked: Int = 0,
        messagesScanned: Int = 0,
        messagesWithTrackers: Int = 0,
        topTrackerHosts: [TrackerHostStat] = [],
        trustedPolicyCount: Int = 0,
        suspiciousPolicyCount: Int = 0,
        blockedPolicyCount: Int = 0
    ) {
        self.totalTrackersBlocked = totalTrackersBlocked
        self.messagesScanned = messagesScanned
        self.messagesWithTrackers = messagesWithTrackers
        self.topTrackerHosts = topTrackerHosts
        self.trustedPolicyCount = trustedPolicyCount
        self.suspiciousPolicyCount = suspiciousPolicyCount
        self.blockedPolicyCount = blockedPolicyCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.totalTrackersBlocked = try c.decodeIfPresent(Int.self, forKey: .totalTrackersBlocked) ?? 0
        self.messagesScanned = try c.decodeIfPresent(Int.self, forKey: .messagesScanned) ?? 0
        self.messagesWithTrackers = try c.decodeIfPresent(Int.self, forKey: .messagesWithTrackers) ?? 0
        self.topTrackerHosts = try c.decodeIfPresent([TrackerHostStat].self, forKey: .topTrackerHosts) ?? []
        self.trustedPolicyCount = try c.decodeIfPresent(Int.self, forKey: .trustedPolicyCount) ?? 0
        self.suspiciousPolicyCount = try c.decodeIfPresent(Int.self, forKey: .suspiciousPolicyCount) ?? 0
        self.blockedPolicyCount = try c.decodeIfPresent(Int.self, forKey: .blockedPolicyCount) ?? 0
    }
}

public enum DomainTrustPolicyHelper {
    /// Common multi-part public suffixes matching Rust `MULTIPART_PUBLIC_SUFFIXES`.
    private static let multipartPublicSuffixes: Set<String> = [
        "com.cn", "org.cn", "net.cn", "gov.cn", "edu.cn",
        "co.uk", "org.uk", "ac.uk", "co.jp", "com.au",
        "com.hk", "com.tw",
    ]

    /// Validates and normalizes a user-entered domain or email address for a domain policy.
    /// Returns `nil` when malformed (empty, wildcard, scheme/path/port, IP literal, single-label,
    /// or bare multi-part public suffix such as `co.uk` / `com.cn`).
    public static func normalizeDomainInput(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let forbidden = ["://", "/", "?", "#", "*", ":"]
        if forbidden.contains(where: { trimmed.contains($0) }) {
            return nil
        }

        let hostCandidate: String
        if trimmed.contains("@") {
            guard let extracted = extractSenderDomain(from: trimmed) else {
                return nil
            }
            hostCandidate = extracted
        } else {
            if trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
                return nil
            }
            hostCandidate = trimmed
        }

        let stripped = hostCandidate
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        guard !stripped.isEmpty else { return nil }

        let clean: String
        if stripped.allSatisfy(\.isASCII) {
            clean = stripped.lowercased()
        } else {
            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = stripped
            guard let asciiHost = comps.encodedHost?
                .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
                .lowercased(),
                  !asciiHost.isEmpty,
                  asciiHost.allSatisfy(\.isASCII) else {
                return nil
            }
            clean = asciiHost
        }
        guard !clean.isEmpty, clean.count <= 253 else { return nil }
        if isIPv4Literal(clean) {
            return nil
        }

        let labels = clean.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return nil }
        for label in labels {
            guard !label.isEmpty, label.count <= 63 else { return nil }
            guard !label.hasPrefix("-"), !label.hasSuffix("-") else { return nil }
            for scalar in label.unicodeScalars {
                let v = scalar.value
                let isLower = (0x61...0x7A).contains(v)
                let isDigit = (0x30...0x39).contains(v)
                let isHyphen = v == 0x2D
                guard isLower || isDigit || isHyphen else { return nil }
            }
        }

        let tld = String(labels[labels.count - 1])
        let tldAllAlpha = tld.count >= 2 && tld.unicodeScalars.allSatisfy { (0x61...0x7A).contains($0.value) }
        let tldPunycode = tld.hasPrefix("xn--") && tld.count >= 6
        guard tldAllAlpha || tldPunycode else { return nil }
        guard !multipartPublicSuffixes.contains(clean) else { return nil }

        return clean
    }

    /// Extracts a normalized domain from an email address (e.g. `billing@stripe.com` -> `stripe.com`).
    public static func extractSenderDomain(from address: String) -> String? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let atIdx = trimmed.lastIndex(of: "@") else { return nil }
        let afterAt = trimmed[trimmed.index(after: atIdx)...]
            .trimmingCharacters(in: CharacterSet(charactersIn: " <>\"'."))
            .lowercased()
        guard !afterAt.isEmpty, !afterAt.contains("@"),
              afterAt.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return nil
        }
        return afterAt
    }

    /// Computes a safe, finite proportional bar fraction in `0.0...1.0` without NaN or division by zero.
    public static func barWidthFraction(count: Int, maxCount: Int) -> Double {
        guard count > 0, maxCount > 0 else { return 0.0 }
        let ratio = Double(count) / Double(maxCount)
        guard ratio.isFinite else { return 0.0 }
        return min(1.0, max(0.0, ratio))
    }

    /// Localizes built-in demo policy notes for the active UI locale while preserving custom notes verbatim.
    public static func localizedNote(_ note: String, localeCode: String) -> String {
        switch note {
        case "Verified billing & payment partner":
            return L10n.string("privacy.dashboard.demo_note.stripe", localeCode: localeCode)
        case "Unverified invoice notifications":
            return L10n.string("privacy.dashboard.demo_note.billing_notice", localeCode: localeCode)
        case "Known aggressive tracking & spoofing domain":
            return L10n.string("privacy.dashboard.demo_note.tracking_promo", localeCode: localeCode)
        default:
            return note
        }
    }

    private static func isIPv4Literal(_ candidate: String) -> Bool {
        let parts = candidate.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard let num = Int(part), (0...255).contains(num) else { return false }
            return !part.isEmpty
        }
    }
}

public struct SecuritySignal: Codable, Sendable, Hashable, Identifiable {
    public var id: String { "\(kind.rawValue):\(severity.rawValue):\(detail)" }
    public var kind: SecuritySignalKind
    public var severity: SecurityRiskLevel
    public var detail: String

    public init(kind: SecuritySignalKind, severity: SecurityRiskLevel, detail: String) {
        self.kind = kind
        self.severity = severity
        self.detail = detail
    }
}

public struct MismatchedLink: Codable, Sendable, Hashable, Identifiable {
    public var id: String { "\(displayHost)->\(targetHost):\(href)" }
    public var displayText: String
    public var href: String
    public var displayHost: String
    public var targetHost: String

    enum CodingKeys: String, CodingKey {
        case href
        case displayText = "display_text"
        case displayHost = "display_host"
        case targetHost = "target_host"
    }

    public init(displayText: String, href: String, displayHost: String, targetHost: String) {
        self.displayText = displayText
        self.href = href
        self.displayHost = displayHost
        self.targetHost = targetHost
    }
}

public struct MessageSecurityReport: Codable, Sendable, Hashable {
    public var auth: EmailAuthResults
    public var replyTo: String?
    public var riskLevel: SecurityRiskLevel
    public var signals: [SecuritySignal]
    public var mismatchedLinks: [MismatchedLink]
    public var blockedTrackerCount: Int
    public var trackerHosts: [String]
    public var appliedPolicy: DomainTrustLevel?
    public var policyDomain: String?

    public static let empty = MessageSecurityReport()

    /// 已信任的域名也可能发来风险邮件。建议回复和收件人展示需要保持同一判断。
    package var requiresReplyReview: Bool {
        riskLevel != .none || appliedPolicy == .suspicious || appliedPolicy == .blocked
    }

    enum CodingKeys: String, CodingKey {
        case auth, signals
        case replyTo = "reply_to"
        case riskLevel = "risk_level"
        case mismatchedLinks = "mismatched_links"
        case blockedTrackerCount = "blocked_tracker_count"
        case trackerHosts = "tracker_hosts"
        case appliedPolicy = "applied_policy"
        case policyDomain = "policy_domain"
    }

    public init(
        auth: EmailAuthResults = .empty,
        replyTo: String? = nil,
        riskLevel: SecurityRiskLevel = .none,
        signals: [SecuritySignal] = [],
        mismatchedLinks: [MismatchedLink] = [],
        blockedTrackerCount: Int = 0,
        trackerHosts: [String] = [],
        appliedPolicy: DomainTrustLevel? = nil,
        policyDomain: String? = nil
    ) {
        self.auth = auth
        self.replyTo = replyTo
        self.riskLevel = riskLevel
        self.signals = signals
        self.mismatchedLinks = mismatchedLinks
        self.blockedTrackerCount = blockedTrackerCount
        self.trackerHosts = trackerHosts
        self.appliedPolicy = appliedPolicy
        self.policyDomain = policyDomain
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.auth = try c.decodeIfPresent(EmailAuthResults.self, forKey: .auth) ?? .empty
        self.replyTo = try c.decodeIfPresent(String.self, forKey: .replyTo)
        self.riskLevel = try c.decodeIfPresent(SecurityRiskLevel.self, forKey: .riskLevel) ?? .none
        self.signals = try c.decodeIfPresent([SecuritySignal].self, forKey: .signals) ?? []
        self.mismatchedLinks = try c.decodeIfPresent([MismatchedLink].self, forKey: .mismatchedLinks) ?? []
        self.blockedTrackerCount = try c.decodeIfPresent(Int.self, forKey: .blockedTrackerCount) ?? 0
        self.trackerHosts = try c.decodeIfPresent([String].self, forKey: .trackerHosts) ?? []
        self.appliedPolicy = try c.decodeIfPresent(DomainTrustLevel.self, forKey: .appliedPolicy)
        self.policyDomain = try c.decodeIfPresent(String.self, forKey: .policyDomain)
    }
}

public struct SuspiciousLinkWarning: Sendable, Hashable, Identifiable {
    public enum Reason: Sendable, Hashable {
        case mismatchedLink(displayText: String, displayHost: String)
        case punycodeHost
    }

    public var id: String { "\(url.absoluteString):\(targetHost)" }
    public var url: URL
    public var targetHost: String
    public var reason: Reason

    public init(url: URL, targetHost: String, reason: Reason) {
        self.url = url
        self.targetHost = targetHost
        self.reason = reason
    }
}

public enum EmailWebViewNavigationDecision: Sendable, Equatable {
    case allowInWebView
    case openExternal(URL)
    case interceptSuspicious(SuspiciousLinkWarning)
    case cancel
}

public enum EmailWebViewNavigationPolicy {
    /// Fail-closed navigation policy for `EmailWebView`.
    /// - On `.linkActivated`: suspicious links are always intercepted (never opened, never loaded);
    ///   safe `http`, `https`, and `mailto` links open externally and cancel in-webview navigation;
    ///   all other schemes (`data:`, `cid:`, `javascript:`, `file:`, `ftp:`, etc.) are canceled.
    /// - Outside `.linkActivated`: only `about:` URLs (initial `loadHTMLString` / `about:blank#...`)
    ///   are allowed; all other schemes are canceled.
    public static func decide(
        url: URL?,
        isLinkActivated: Bool,
        mismatchedLinks: [MismatchedLink]
    ) -> EmailWebViewNavigationDecision {
        guard let url else {
            return .cancel
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if isLinkActivated {
            if let warning = SuspiciousLinkInterceptor.evaluate(url: url, mismatchedLinks: mismatchedLinks) {
                return .interceptSuspicious(warning)
            }
            if ["http", "https", "mailto"].contains(scheme) {
                return .openExternal(url)
            }
            return .cancel
        }
        if scheme == "about" {
            return .allowInWebView
        }
        return .cancel
    }
}

public enum SuspiciousLinkInterceptor {
    /// Evaluates a clicked link URL against known mismatched links, URL userinfo spoofing,
    /// and Punycode (`xn--`) / Cyrillic+Greek homograph hostnames.
    /// Returns a `SuspiciousLinkWarning` if the user should explicitly confirm before opening, or `nil` if safe.
    public static func evaluate(url: URL, mismatchedLinks: [MismatchedLink]) -> SuspiciousLinkWarning? {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }

        let decodedHostRaw = url.host(percentEncoded: false)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let asciiHostRaw = url.host?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let primaryHostRaw = (decodedHostRaw?.isEmpty == false ? decodedHostRaw : asciiHostRaw),
              !primaryHostRaw.isEmpty else {
            return nil
        }

        let targetHost = primaryHostRaw.lowercased()
        let asciiHost = (asciiHostRaw ?? primaryHostRaw).lowercased()
        let clickedNormalized = normalizeUrlString(url.absoluteString)
        let clickedHostPath = normalizedHostAndPath(for: url)

        // 1. Exact, normalized, or fallback host match against backend-detected mismatched links
        for link in mismatchedLinks {
            let unescapedHref = link.href
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "&amp;", with: "&")
            if normalizeUrlString(unescapedHref) == clickedNormalized {
                return SuspiciousLinkWarning(
                    url: url,
                    targetHost: targetHost,
                    reason: .mismatchedLink(displayText: link.displayText, displayHost: link.displayHost)
                )
            }
            if let linkUrl = URL(string: unescapedHref) {
                if normalizedHostAndPath(for: linkUrl) == clickedHostPath {
                    return SuspiciousLinkWarning(
                        url: url,
                        targetHost: targetHost,
                        reason: .mismatchedLink(displayText: link.displayText, displayHost: link.displayHost)
                    )
                }
            } else {
                let expectedTarget = link.targetHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !expectedTarget.isEmpty && (targetHost == expectedTarget || asciiHost == expectedTarget) {
                    return SuspiciousLinkWarning(
                        url: url,
                        targetHost: targetHost,
                        reason: .mismatchedLink(displayText: link.displayText, displayHost: link.displayHost)
                    )
                }
            }
        }

        // 2. URL userinfo spoofing (e.g. https://www.paypal.com@evil.com/login)
        let user = url.user ?? ""
        let password = url.password ?? ""
        if !user.isEmpty || !password.isEmpty {
            let claimedHost = user.isEmpty ? targetHost : user
            return SuspiciousLinkWarning(
                url: url,
                targetHost: targetHost,
                reason: .mismatchedLink(displayText: url.absoluteString, displayHost: claimedHost)
            )
        }

        // 3. Punycode (`xn--`) or Cyrillic/Greek + Latin homograph detection on decoded & ASCII host
        if isPunycodeOrHomographHost(targetHost) || isPunycodeOrHomographHost(asciiHost) {
            return SuspiciousLinkWarning(
                url: url,
                targetHost: targetHost,
                reason: .punycodeHost
            )
        }

        return nil
    }

    public static func isPunycodeOrHomographHost(_ host: String) -> Bool {
        let clean = host.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\r\n")).lowercased()
        guard !clean.isEmpty else { return false }

        var hasLatin = false
        var hasCyrillicOrGreek = false

        for label in clean.split(separator: ".") {
            if label.hasPrefix("xn--") {
                return true
            }
            for scalar in label.unicodeScalars {
                let v = scalar.value
                if (0x0041...0x005A).contains(v)
                    || (0x0061...0x007A).contains(v)
                    || (0x00C0...0x024F).contains(v)
                {
                    hasLatin = true
                } else if (0x0400...0x052F).contains(v)
                    || (0x0370...0x03FF).contains(v)
                    || (0x1F00...0x1FFF).contains(v)
                {
                    hasCyrillicOrGreek = true
                }
                if hasLatin && hasCyrillicOrGreek {
                    return true
                }
            }
        }
        return false
    }

    private static func normalizeUrlString(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed) else {
            return trimmed.lowercased()
        }
        components.scheme = components.scheme?.lowercased()
        components.host = components.host?.lowercased()
        if components.path.count > 1 && components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }
        return components.string ?? trimmed.lowercased()
    }

    private static func normalizedHostAndPath(for url: URL) -> String {
        let host = (url.host ?? "").lowercased()
        var path = url.path
        while path.count > 1 && path.hasSuffix("/") {
            path.removeLast()
        }
        if path == "/" {
            path = ""
        }
        return "\(host)\(path)"
    }
}
