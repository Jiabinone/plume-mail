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

    public func localizedDescription(localeCode: String) -> String {
        L10n.string("security.signal.\(rawValue)", localeCode: localeCode)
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

    public static let empty = MessageSecurityReport()

    enum CodingKeys: String, CodingKey {
        case auth, signals
        case replyTo = "reply_to"
        case riskLevel = "risk_level"
        case mismatchedLinks = "mismatched_links"
        case blockedTrackerCount = "blocked_tracker_count"
        case trackerHosts = "tracker_hosts"
    }

    public init(
        auth: EmailAuthResults = .empty,
        replyTo: String? = nil,
        riskLevel: SecurityRiskLevel = .none,
        signals: [SecuritySignal] = [],
        mismatchedLinks: [MismatchedLink] = [],
        blockedTrackerCount: Int = 0,
        trackerHosts: [String] = []
    ) {
        self.auth = auth
        self.replyTo = replyTo
        self.riskLevel = riskLevel
        self.signals = signals
        self.mismatchedLinks = mismatchedLinks
        self.blockedTrackerCount = blockedTrackerCount
        self.trackerHosts = trackerHosts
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
