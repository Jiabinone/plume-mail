import Foundation
import PlumeModels

// MARK: - Target Sieve Server Dialects

public enum SieveTargetServer: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case genericRfc5228 = "generic_rfc5228"
    case fastmail = "fastmail"
    case dovecot = "dovecot"
    case protonMail = "proton_mail"
    case cyrus = "cyrus"

    public var id: String { rawValue }

    public var l10nKey: String {
        switch self {
        case .genericRfc5228: "sieve.ai.server.generic"
        case .fastmail: "sieve.ai.server.fastmail"
        case .dovecot: "sieve.ai.server.dovecot"
        case .protonMail: "sieve.ai.server.proton"
        case .cyrus: "sieve.ai.server.cyrus"
        }
    }

    public var displayName: String {
        switch self {
        case .genericRfc5228: "Generic RFC 5228"
        case .fastmail: "Fastmail"
        case .dovecot: "Dovecot / Pigeonhole"
        case .protonMail: "Proton Mail"
        case .cyrus: "Cyrus IMAP"
        }
    }

    public var capabilityNoteKey: String {
        switch self {
        case .genericRfc5228: "sieve.ai.server.note.generic"
        case .fastmail: "sieve.ai.server.note.fastmail"
        case .dovecot: "sieve.ai.server.note.dovecot"
        case .protonMail: "sieve.ai.server.note.proton"
        case .cyrus: "sieve.ai.server.note.cyrus"
        }
    }
}

// MARK: - Audit Models

public enum SieveAiRiskSeverity: String, Codable, Sendable, Equatable, Hashable {
    case critical
    case warning
    case tip
}

public enum SieveAiHealthGrade: String, Codable, Sendable, Equatable, Hashable {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"
    case f = "F"
}

public enum SieveAiFindingCategory: String, Codable, Sendable, Equatable, Hashable {
    case missingRequire = "missing_require"
    case stopShadowing = "stop_shadowing"
    case redirectLoop = "redirect_loop"
    case serverCapability = "server_capability"
    case caseSensitivity = "case_sensitivity"
    case general = "general"

    public var l10nKey: String {
        switch self {
        case .missingRequire: "sieve.ai.category.missing_require"
        case .stopShadowing: "sieve.ai.category.stop_shadowing"
        case .redirectLoop: "sieve.ai.category.redirect_loop"
        case .serverCapability: "sieve.ai.category.server_capability"
        case .caseSensitivity: "sieve.ai.category.case_sensitivity"
        case .general: "sieve.ai.category.general"
        }
    }
}

public enum SieveAiScriptSource: String, Codable, Sendable, Equatable, Hashable {
    case export
    case `import`
}

public struct SieveAiAuditFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let severity: SieveAiRiskSeverity
    public let category: SieveAiFindingCategory
    public let title: String
    public let detail: String
    public let remediationHint: String

    public init(
        id: String,
        severity: SieveAiRiskSeverity,
        category: SieveAiFindingCategory,
        title: String,
        detail: String,
        remediationHint: String
    ) {
        self.id = id
        self.severity = severity
        self.category = category
        self.title = title
        self.detail = detail
        self.remediationHint = remediationHint
    }
}

public struct SieveAiRuleExplanation: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let blockTitle: String
    public let conditionSummary: String
    public let actionSummary: String
    public let secondarySummary: String?

    public init(
        id: String,
        blockTitle: String,
        conditionSummary: String,
        actionSummary: String,
        secondarySummary: String? = nil
    ) {
        self.id = id
        self.blockTitle = blockTitle
        self.conditionSummary = conditionSummary
        self.actionSummary = actionSummary
        self.secondarySummary = secondarySummary
    }
}

public struct SieveAiAuditReport: Codable, Sendable, Equatable {
    public let grade: SieveAiHealthGrade
    public let server: SieveTargetServer
    public let summary: String
    public let secondarySummary: String?
    public let findings: [SieveAiAuditFinding]
    public let explanations: [SieveAiRuleExplanation]
    public let rewrittenScript: String?
    public let outputLanguage: String
    public let isHeuristicFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        grade: SieveAiHealthGrade,
        server: SieveTargetServer,
        summary: String,
        secondarySummary: String? = nil,
        findings: [SieveAiAuditFinding],
        explanations: [SieveAiRuleExplanation],
        rewrittenScript: String? = nil,
        outputLanguage: String,
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.grade = grade
        self.server = server
        self.summary = summary
        self.secondarySummary = secondarySummary
        self.findings = findings
        self.explanations = explanations
        self.rewrittenScript = rewrittenScript
        self.outputLanguage = outputLanguage
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

// MARK: - Architect & Migration Handoff Models

public enum SieveAiPresetKind: String, CaseIterable, Identifiable, Codable, Sendable, Equatable, Hashable {
    case overseasInvoices = "overseas_invoices"
    case vipBilingualEscalation = "vip_bilingual_escalation"
    case newsletterAutoFiling = "newsletter_auto_filing"
    case securityAlerts = "security_alerts"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .overseasInvoices: "doc.text.fill"
        case .vipBilingualEscalation: "star.bubble.fill"
        case .newsletterAutoFiling: "tray.full.fill"
        case .securityAlerts: "shield.lefthalf.filled"
        }
    }

    public var titleKey: String {
        switch self {
        case .overseasInvoices: "sieve.ai.preset.invoices.title"
        case .vipBilingualEscalation: "sieve.ai.preset.vip.title"
        case .newsletterAutoFiling: "sieve.ai.preset.newsletter.title"
        case .securityAlerts: "sieve.ai.preset.security.title"
        }
    }

    public var promptKey: String {
        switch self {
        case .overseasInvoices: "sieve.ai.preset.invoices.prompt"
        case .vipBilingualEscalation: "sieve.ai.preset.vip.prompt"
        case .newsletterAutoFiling: "sieve.ai.preset.newsletter.prompt"
        case .securityAlerts: "sieve.ai.preset.security.prompt"
        }
    }
}

public struct SieveAiGeneratedProposal: Codable, Sendable, Equatable {
    public let prompt: String
    public let server: SieveTargetServer
    public let script: String
    public let bilingualSummary: String
    public let secondarySummary: String?
    public let annotations: [String]
    public let capabilities: [String]
    public let isHeuristicFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        prompt: String,
        server: SieveTargetServer,
        script: String,
        bilingualSummary: String,
        secondarySummary: String? = nil,
        annotations: [String],
        capabilities: [String],
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.prompt = prompt
        self.server = server
        self.script = script
        self.bilingualSummary = bilingualSummary
        self.secondarySummary = secondarySummary
        self.annotations = annotations
        self.capabilities = capabilities
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}

public enum SieveAiFactGuardKind: String, Codable, Sendable, Equatable, Hashable {
    case email
    case domain
    case folder
    case header
    case keyword

    public var l10nKey: String {
        switch self {
        case .email: "sieve.ai.fact.kind.email"
        case .domain: "sieve.ai.fact.kind.domain"
        case .folder: "sieve.ai.fact.kind.folder"
        case .header: "sieve.ai.fact.kind.header"
        case .keyword: "sieve.ai.fact.kind.keyword"
        }
    }
}

public struct SieveAiFactGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { "\(kind.rawValue):\(token.lowercased())" }
    public let token: String
    public let kind: SieveAiFactGuardKind
    public let isPreserved: Bool

    public init(token: String, kind: SieveAiFactGuardKind, isPreserved: Bool) {
        self.token = token
        self.kind = kind
        self.isPreserved = isPreserved
    }
}

public struct SieveAiFactGuardReport: Codable, Sendable, Equatable {
    public let items: [SieveAiFactGuardItem]
    public let allPreserved: Bool
    public let preservedCount: Int
    public let totalCount: Int

    public init(items: [SieveAiFactGuardItem]) {
        self.items = items
        self.totalCount = items.count
        self.preservedCount = items.filter(\.isPreserved).count
        self.allPreserved = items.allSatisfy(\.isPreserved)
    }
}

public struct SieveAiHandoffDraft: Codable, Sendable, Equatable {
    public let targetLanguage: TranslationTargetLanguage
    public let subject: String
    public let body: String
    public let backTranslationSubject: String?
    public let backTranslationBody: String?
    public let isHeuristicFallback: Bool
    public var fromCache: Bool
    public let generatedAtTs: Int64

    public init(
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String? = nil,
        backTranslationBody: String? = nil,
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
        self.generatedAtTs = generatedAtTs
    }
}
