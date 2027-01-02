import Foundation
import PlumeModels

// MARK: - AI Mail Rules Copilot & Conflict Auto-Fixer Models

public enum MailRuleAutoFixKind: String, Codable, Sendable, Equatable, Hashable {
    case disableStopProcessing = "disable_stop_processing"
    case reorderPriority = "reorder_priority"
    case disableDuplicateRule = "disable_duplicate_rule"
    case openRuleEditor = "open_rule_editor"
}

public struct MailRuleAutoFixProposal: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let findingId: String?
    public let ruleId: String
    public let ruleName: String
    public let kind: MailRuleAutoFixKind
    public let suggestedPriority: Int?
    public let title: String
    public let impactExplanation: String
    public let riskNote: String

    public init(
        id: String,
        findingId: String? = nil,
        ruleId: String,
        ruleName: String,
        kind: MailRuleAutoFixKind,
        suggestedPriority: Int? = nil,
        title: String,
        impactExplanation: String,
        riskNote: String
    ) {
        self.id = id
        self.findingId = findingId
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.kind = kind
        self.suggestedPriority = suggestedPriority
        self.title = title
        self.impactExplanation = impactExplanation
        self.riskNote = riskNote
    }

    public var isDirectMutation: Bool {
        kind != .openRuleEditor
    }
}

public struct MailRulePlainSummaryItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { ruleId }
    public let ruleId: String
    public let ruleName: String
    public let priority: Int
    public let enabled: Bool
    public let plainLanguageSummary: String

    public init(
        ruleId: String,
        ruleName: String,
        priority: Int,
        enabled: Bool,
        plainLanguageSummary: String
    ) {
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.priority = priority
        self.enabled = enabled
        self.plainLanguageSummary = plainLanguageSummary
    }
}

public struct MailRuleAdversarialTestCase: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let languageTag: String
    public let rationale: String
    public let fromAddress: String
    public let fromName: String
    public let subject: String
    public let snippet: String
    public let hasAttachment: Bool
    public let isVip: Bool
    public let hasUnsubscribe: Bool
    public let categoryRaw: String

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case languageTag
        case rationale
        case fromAddress
        case fromName
        case subject
        case snippet
        case hasAttachment
        case isVip
        case hasUnsubscribe
        case categoryRaw
    }

    public init(
        id: String,
        title: String,
        languageTag: String,
        rationale: String,
        fromAddress: String,
        fromName: String,
        subject: String,
        snippet: String,
        hasAttachment: Bool = false,
        isVip: Bool = false,
        hasUnsubscribe: Bool = false,
        categoryRaw: String = MailCategory.primary.rawValue
    ) {
        self.id = id
        self.title = title
        self.languageTag = languageTag
        self.rationale = rationale
        self.fromAddress = fromAddress
        self.fromName = fromName
        self.subject = subject
        self.snippet = snippet
        self.hasAttachment = hasAttachment
        self.isVip = isVip
        self.hasUnsubscribe = hasUnsubscribe
        self.categoryRaw = categoryRaw
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.title = try c.decode(String.self, forKey: .title)
        self.languageTag = try c.decodeIfPresent(String.self, forKey: .languageTag) ?? "EN"
        self.rationale = try c.decodeIfPresent(String.self, forKey: .rationale) ?? ""
        self.fromAddress = try c.decode(String.self, forKey: .fromAddress)
        self.fromName = try c.decodeIfPresent(String.self, forKey: .fromName) ?? ""
        self.subject = try c.decode(String.self, forKey: .subject)
        self.snippet = try c.decodeIfPresent(String.self, forKey: .snippet) ?? ""
        self.hasAttachment = try c.decodeIfPresent(Bool.self, forKey: .hasAttachment) ?? false
        self.isVip = try c.decodeIfPresent(Bool.self, forKey: .isVip) ?? false
        self.hasUnsubscribe = try c.decodeIfPresent(Bool.self, forKey: .hasUnsubscribe) ?? false
        self.categoryRaw = try c.decodeIfPresent(String.self, forKey: .categoryRaw) ?? MailCategory.primary.rawValue
    }

    public func toSimulationSample(accountId: String? = nil) -> MailRuleSimulationSample {
        MailRuleSimulationSample(
            fromAddress: fromAddress,
            fromName: fromName,
            subject: subject,
            snippet: snippet,
            hasAttachment: hasAttachment,
            accountId: accountId,
            isVip: isVip,
            toAddress: "inbox@studio.example",
            category: MailCategory(rawValue: categoryRaw.lowercased()) ?? .primary,
            hasUnsubscribe: hasUnsubscribe
        )
    }
}

public struct MailRuleAiAuditAnalysis: Codable, Sendable, Equatable {
    public let targetLanguageCode: String
    public let executiveOverview: String
    public let ruleSummaries: [MailRulePlainSummaryItem]
    public let autoFixProposals: [MailRuleAutoFixProposal]
    public let adversarialTests: [MailRuleAdversarialTestCase]
    public let generatedAtTs: Int64
    public let isHeuristicFallback: Bool
    public var fromCache: Bool

    enum CodingKeys: String, CodingKey {
        case targetLanguageCode
        case executiveOverview
        case ruleSummaries
        case autoFixProposals
        case adversarialTests
        case generatedAtTs
        case isHeuristicFallback
        case fromCache
    }

    public init(
        targetLanguageCode: String,
        executiveOverview: String,
        ruleSummaries: [MailRulePlainSummaryItem],
        autoFixProposals: [MailRuleAutoFixProposal],
        adversarialTests: [MailRuleAdversarialTestCase],
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.targetLanguageCode = targetLanguageCode
        self.executiveOverview = executiveOverview
        self.ruleSummaries = ruleSummaries
        self.autoFixProposals = autoFixProposals
        self.adversarialTests = adversarialTests
        self.generatedAtTs = generatedAtTs
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.targetLanguageCode = try c.decode(String.self, forKey: .targetLanguageCode)
        self.executiveOverview = try c.decode(String.self, forKey: .executiveOverview)
        self.ruleSummaries = try c.decodeIfPresent([MailRulePlainSummaryItem].self, forKey: .ruleSummaries) ?? []
        self.autoFixProposals = try c.decodeIfPresent([MailRuleAutoFixProposal].self, forKey: .autoFixProposals) ?? []
        self.adversarialTests = try c.decodeIfPresent([MailRuleAdversarialTestCase].self, forKey: .adversarialTests) ?? []
        self.generatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .generatedAtTs) ?? Int64(Date().timeIntervalSince1970)
        self.isHeuristicFallback = try c.decodeIfPresent(Bool.self, forKey: .isHeuristicFallback) ?? false
        self.fromCache = try c.decodeIfPresent(Bool.self, forKey: .fromCache) ?? false
    }

    public var targetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: targetLanguageCode)
    }
}

public struct MailRuleArchitectStarter: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let titleKey: String
    public let promptKey: String
    public let iconName: String

    public init(id: String, titleKey: String, promptKey: String, iconName: String) {
        self.id = id
        self.titleKey = titleKey
        self.promptKey = promptKey
        self.iconName = iconName
    }

    public static let curated: [MailRuleArchitectStarter] = [
        MailRuleArchitectStarter(
            id: "foreign_invoice",
            titleKey: "rules.copilot.architect.starter.invoice.title",
            promptKey: "rules.copilot.architect.starter.invoice.prompt",
            iconName: "doc.text.magnifyingglass"
        ),
        MailRuleArchitectStarter(
            id: "vip_escalation",
            titleKey: "rules.copilot.architect.starter.vip.title",
            promptKey: "rules.copilot.architect.starter.vip.prompt",
            iconName: "star.bubble"
        ),
        MailRuleArchitectStarter(
            id: "shipping_tracker",
            titleKey: "rules.copilot.architect.starter.shipping.title",
            promptKey: "rules.copilot.architect.starter.shipping.prompt",
            iconName: "shippingbox"
        ),
        MailRuleArchitectStarter(
            id: "newsletter_digest",
            titleKey: "rules.copilot.architect.starter.newsletter.title",
            promptKey: "rules.copilot.architect.starter.newsletter.prompt",
            iconName: "newspaper"
        ),
    ]
}
