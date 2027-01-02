import Foundation
import PlumeModels

public enum AccountHealthAiSource: String, Codable, Sendable, Equatable {
    case ai = "ai"
    case localFallback = "local_fallback"

    public func localizedTitle(localeCode: String, isDemo: Bool = false) -> String {
        if self == .ai {
            return AccountHealthAiL10n.string("acct_health_ai.source.ai", localeCode: localeCode)
        }
        if isDemo {
            return AccountHealthAiL10n.string("acct_health_ai.source.demo", localeCode: localeCode)
        }
        return AccountHealthAiL10n.string("acct_health_ai.source.local", localeCode: localeCode)
    }
}

public enum AccountHealthRiskSeverity: String, Codable, Sendable, CaseIterable, Identifiable, Comparable {
    case healthy = "healthy"
    case advisory = "advisory"
    case warning = "warning"
    case critical = "critical"

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .healthy: 0
        case .advisory: 1
        case .warning: 2
        case .critical: 3
        }
    }

    public static func < (lhs: AccountHealthRiskSeverity, rhs: AccountHealthRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public var sfSymbol: String {
        switch self {
        case .healthy: "checkmark.shield.fill"
        case .advisory: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "xmark.octagon.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AccountHealthAiL10n.string("acct_health_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

public struct AccountHealthFinding: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var accountId: String
    public var accountDisplayName: String
    public var emailAddress: String
    public var providerLabel: String
    public var protocolBadge: String
    public var severity: AccountHealthRiskSeverity
    public var title: String
    public var summary: String
    public var recommendedSteps: [String]

    public init(
        id: String,
        accountId: String,
        accountDisplayName: String,
        emailAddress: String,
        providerLabel: String,
        protocolBadge: String,
        severity: AccountHealthRiskSeverity,
        title: String,
        summary: String,
        recommendedSteps: [String]
    ) {
        self.id = id
        self.accountId = accountId
        self.accountDisplayName = accountDisplayName
        self.emailAddress = emailAddress
        self.providerLabel = providerLabel
        self.protocolBadge = protocolBadge
        self.severity = severity
        self.title = title
        self.summary = summary
        self.recommendedSteps = recommendedSteps
    }
}

public struct AccountHealthAuditReport: Codable, Sendable, Equatable {
    public var overallScore: Int
    public var healthyCount: Int
    public var attentionCount: Int
    public var findings: [AccountHealthFinding]
    public var executiveSummary: String
    public var source: AccountHealthAiSource

    public init(
        overallScore: Int,
        healthyCount: Int,
        attentionCount: Int,
        findings: [AccountHealthFinding],
        executiveSummary: String,
        source: AccountHealthAiSource
    ) {
        self.overallScore = max(0, min(100, overallScore))
        self.healthyCount = max(0, healthyCount)
        self.attentionCount = max(0, attentionCount)
        self.findings = findings
        self.executiveSummary = executiveSummary
        self.source = source
    }
}

public enum AccountErrorPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case imapAuthFailed = "imap_auth_failed"
    case oauthTokenExpired = "oauth_token_expired"
    case graphAdminConsent = "graph_admin_consent"
    case qqAuthCodeInvalid = "qq_auth_code_invalid"
    case starttlsPortMismatch = "starttls_port_mismatch"
    case proxyTimeout = "proxy_timeout"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        AccountHealthAiL10n.string("acct_health_ai.preset.\(rawValue)", localeCode: localeCode)
    }

    public func sampleErrorSnippet(for account: AccountInfo?) -> String {
        let email = account?.email.address ?? "user@example.com"
        switch self {
        case .imapAuthFailed:
            return "NO [AUTHENTICATIONFAILED] Invalid credentials (Failure) for \(email) on imap.gmail.com:993 (TLS)"
        case .oauthTokenExpired:
            return "401 Unauthorized: XOAUTH2 SASL authentication failed — invalid_grant: Token has been expired or revoked for \(email)"
        case .graphAdminConsent:
            return "AADSTS65001: The user or administrator has not consented to use the application with ID 'plume-mail-client' (Mail.ReadWrite / Mail.Send) for \(email)"
        case .qqAuthCodeInvalid:
            return "535 Error: authentication failed — QQ/163 IMAP 授权码失效或未开启 IMAP/SMTP 服务 (Login fail, please use authorization code instead of web password) for \(email)"
        case .starttlsPortMismatch:
            return "TLS handshake failed on smtp.company.internal:587 — unexpected plain IMAP/SMTP greeting during implicit TLS (wrong version number / STARTTLS required)"
        case .proxyTimeout:
            return "Connection timed out after 15000ms dialing imap.gmail.com:993 via SOCKS5 proxy 127.0.0.1:7890 (EOF / upstream reset)"
        }
    }
}

public struct AccountErrorDiagnosis: Codable, Sendable, Equatable {
    public var errorCategory: String
    public var plainExplanation: String
    public var providerPortalSteps: [String]
    public var recommendedPortsAndTls: String
    public var confidenceNote: String
    public var source: AccountHealthAiSource

    public init(
        errorCategory: String,
        plainExplanation: String,
        providerPortalSteps: [String],
        recommendedPortsAndTls: String,
        confidenceNote: String,
        source: AccountHealthAiSource
    ) {
        self.errorCategory = errorCategory
        self.plainExplanation = plainExplanation
        self.providerPortalSteps = providerPortalSteps
        self.recommendedPortsAndTls = recommendedPortsAndTls
        self.confidenceNote = confidenceNote
        self.source = source
    }
}

public enum AccountItTicketLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case fr = "fr"
    case de = "de"
    case es = "es"

    public var id: String { rawValue }

    public var shortPillLabel: String {
        switch self {
        case .en: "EN"
        case .zhHans: "ZH"
        case .ja: "JA"
        case .ko: "KO"
        case .fr: "FR"
        case .de: "DE"
        case .es: "ES"
        }
    }

    public var nativeDisplayName: String {
        translationTargetLanguage.nativeName
    }

    public var translationTargetLanguage: TranslationTargetLanguage {
        switch self {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .fr: .fr
        case .de: .de
        case .es: .es
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        "\(shortPillLabel) · \(nativeDisplayName)"
    }
}

public struct AccountSecretLeakGuardResult: Codable, Sendable, Equatable {
    public var detectedPatterns: [String]
    public var isClean: Bool

    public init(detectedPatterns: [String]) {
        self.detectedPatterns = detectedPatterns
        self.isClean = detectedPatterns.isEmpty
    }
}

public struct AccountItEscalationDraft: Codable, Sendable, Equatable {
    public var language: AccountItTicketLanguage
    public var subject: String
    public var body: String
    public var redactedSummaryTable: String
    public var secretGuard: AccountSecretLeakGuardResult
    public var source: AccountHealthAiSource

    public init(
        language: AccountItTicketLanguage,
        subject: String,
        body: String,
        redactedSummaryTable: String,
        secretGuard: AccountSecretLeakGuardResult,
        source: AccountHealthAiSource
    ) {
        self.language = language
        self.subject = subject
        self.body = body
        self.redactedSummaryTable = redactedSummaryTable
        self.secretGuard = secretGuard
        self.source = source
    }
}
