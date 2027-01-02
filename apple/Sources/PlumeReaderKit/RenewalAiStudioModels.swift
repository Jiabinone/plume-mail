import Foundation
import PlumeModels

/// Supported vendor and audit output languages for the Renewal AI Studio.
public enum RenewalAiLanguage: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case en = "en"
    case zhHans = "zh-Hans"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .en: "English"
        case .zhHans: "简体中文"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var aiLanguageCode: String {
        switch self {
        case .zhHans: "zh-CN"
        default: rawValue
        }
    }

    public var translationTargetLanguage: TranslationTargetLanguage {
        switch self {
        case .en: .en
        case .zhHans: .zhHans
        case .ja: .ja
        case .ko: .ko
        case .de: .de
        case .fr: .fr
        case .es: .es
        }
    }

    public static func from(code: String) -> RenewalAiLanguage {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm == "zh" || norm.hasPrefix("zh-hans") || norm.hasPrefix("zh-cn") || norm.hasPrefix("zh-sg") || norm.hasPrefix("zh-hant") {
            return .zhHans
        }
        if norm == "ja" || norm.hasPrefix("ja-") { return .ja }
        if norm == "ko" || norm.hasPrefix("ko-") { return .ko }
        if norm == "de" || norm.hasPrefix("de-") { return .de }
        if norm == "fr" || norm.hasPrefix("fr-") { return .fr }
        if norm == "es" || norm.hasPrefix("es-") { return .es }
        return .en
    }
}

/// Actionable negotiation playbook intent inside the Cross-Language Cancellation & Negotiation Studio.
public enum RenewalAiPlaybookIntent: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case cancelBeforeRenewal = "cancel_before_renewal"
    case requestDiscount = "request_discount"
    case downgradeSeats = "downgrade_seats"
    case disputeCharge = "dispute_charge"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .cancelBeforeRenewal: "xmark.circle"
        case .requestDiscount: "percent"
        case .downgradeSeats: "person.2.slash"
        case .disputeCharge: "exclamationmark.bubble"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RenewalAiStudioL10n.string("renewal_ai.intent.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        RenewalAiStudioL10n.string("renewal_ai.intent.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .cancelBeforeRenewal:
            return "Cancel before auto-renewal cutoff: instruct vendor to disable auto-renewal immediately, prevent upcoming billing, and confirm cancellation in writing with the effective end date."
        case .requestDiscount:
            return "Negotiate retention/annual discount: express interest in continuing if pricing aligns with budget, ask for a 20%-30% retention discount or annual prepay concession before the renewal date."
        case .downgradeSeats:
            return "Downgrade plan or reduce paid seats: request pruning unused seats or stepping down to a lower tier before the renewal cycle locks in, keeping active workspace data intact."
        case .disputeCharge:
            return "Dispute unexpected renewal charge or request refund: point out lack of clear renewal notice or duplicate billing, request immediate reversal/refund and auto-renewal termination."
        }
    }

    public static func from(raw: String?) -> RenewalAiPlaybookIntent {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "cancel_before_renewal", "cancel_trial", "cancel", "consolidate_duplicate", "consolidate":
            return .cancelBeforeRenewal
        case "request_discount", "negotiate_discount", "discount", "negotiate":
            return .requestDiscount
        case "downgrade_seats", "downgrade", "reduce_seats":
            return .downgradeSeats
        case "dispute_charge", "dispute", "refund":
            return .disputeCharge
        default:
            if norm.contains("discount") || norm.contains("negotiat") { return .requestDiscount }
            if norm.contains("seat") || norm.contains("downgrad") { return .downgradeSeats }
            if norm.contains("disput") || norm.contains("refund") { return .disputeCharge }
            return .cancelBeforeRenewal
        }
    }
}

/// Recommendation action kind emitted by the Spend Coach audit.
public enum RenewalAiRecommendationKind: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case cancelTrial = "cancel_trial"
    case negotiateDiscount = "negotiate_discount"
    case downgradeSeats = "downgrade_seats"
    case consolidateDuplicate = "consolidate_duplicate"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .cancelTrial: "hourglass.bottomhalf.filled"
        case .negotiateDiscount: "tag"
        case .downgradeSeats: "person.crop.circle.badge.minus"
        case .consolidateDuplicate: "square.stack.3d.up.slash"
        }
    }

    public var mappedPlaybookIntent: RenewalAiPlaybookIntent {
        switch self {
        case .cancelTrial: .cancelBeforeRenewal
        case .negotiateDiscount: .requestDiscount
        case .downgradeSeats: .downgradeSeats
        case .consolidateDuplicate: .cancelBeforeRenewal
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RenewalAiStudioL10n.string("renewal_ai.kind.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> RenewalAiRecommendationKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "cancel_trial", "canceltrial", "cancel_before_renewal":
            return .cancelTrial
        case "negotiate_discount", "negotiatediscount", "request_discount", "discount":
            return .negotiateDiscount
        case "downgrade_seats", "downgradeseats", "downgrade":
            return .downgradeSeats
        case "consolidate_duplicate", "consolidateduplicate", "duplicate":
            return .consolidateDuplicate
        default:
            if norm.contains("duplic") || norm.contains("consolid") { return .consolidateDuplicate }
            if norm.contains("seat") || norm.contains("downgrad") { return .downgradeSeats }
            if norm.contains("discount") || norm.contains("negotiat") { return .negotiateDiscount }
            return .cancelTrial
        }
    }
}

/// Cultural communication tone for drafting vendor emails.
public enum RenewalAiTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case firm = "firm"
    case diplomatic = "diplomatic"
    case concise = "concise"
    case formal = "formal"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .firm: "shield.lefthalf.filled"
        case .diplomatic: "hand.raised"
        case .concise: "bolt"
        case .formal: "building.columns"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RenewalAiStudioL10n.string("renewal_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .firm:
            return "Firm & Direct: clear, unambiguous deadline and expectation, polite but resolute."
        case .diplomatic:
            return "Diplomatic & Collaborative: warm relationship tone while firmly protecting budget and flexibility."
        case .concise:
            return "Crisp & Concise: minimal fluff, 3-5 tight sentences stating exact action and account details."
        case .formal:
            return "Formal Business Register: respectful honorifics and structured commercial phrasing appropriate for enterprise billing."
        }
    }
}

/// Urgency tier for AI Spend Coach prioritized actions.
public enum RenewalAiUrgencyTier: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case critical = "critical"
    case high = "high"
    case normal = "normal"

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .critical: 2
        case .high: 1
        case .normal: 0
        }
    }

    public var systemImage: String {
        switch self {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        case .normal: "sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        RenewalAiStudioL10n.string("renewal_ai.urgency.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> RenewalAiUrgencyTier {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "critical", "urgent", "immediate": return .critical
        case "high", "warning", "soon": return .high
        default: return .normal
        }
    }
}

/// Ranked spend-optimization or cancellation recommendation returned by the AI Spend Coach.
public struct RenewalAiActionRecommendation: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let itemId: String?
    public let vendorName: String
    public let kind: RenewalAiRecommendationKind
    public let urgency: RenewalAiUrgencyTier
    public let estimatedSavingsLabel: String
    public let rationale: String
    public let suggestedPlaybook: RenewalAiPlaybookIntent

    enum CodingKeys: String, CodingKey {
        case id
        case itemId = "item_id"
        case vendorName = "vendor_name"
        case kind
        case urgency
        case estimatedSavingsLabel = "estimated_savings_label"
        case rationale
        case suggestedPlaybook = "suggested_playbook"
    }

    public init(
        id: String,
        itemId: String? = nil,
        vendorName: String,
        kind: RenewalAiRecommendationKind,
        urgency: RenewalAiUrgencyTier,
        estimatedSavingsLabel: String,
        rationale: String,
        suggestedPlaybook: RenewalAiPlaybookIntent
    ) {
        self.id = id
        self.itemId = itemId
        self.vendorName = vendorName
        self.kind = kind
        self.urgency = urgency
        self.estimatedSavingsLabel = estimatedSavingsLabel
        self.rationale = rationale
        self.suggestedPlaybook = suggestedPlaybook
    }
}

/// Inline translated subtitle for a foreign-language renewal card subject.
public struct RenewalAiItemTranslation: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { itemId }
    public let itemId: String
    public let translatedSubject: String
    public let sourceLanguage: String

    enum CodingKeys: String, CodingKey {
        case itemId = "item_id"
        case translatedSubject = "translated_subject"
        case sourceLanguage = "source_language"
    }

    public init(itemId: String, translatedSubject: String, sourceLanguage: String) {
        self.itemId = itemId
        self.translatedSubject = translatedSubject
        self.sourceLanguage = sourceLanguage
    }
}

/// Complete AI Spend & Risk Audit report displayed inside `RenewalAiAuditDrawerView`.
public struct RenewalAiAuditReport: Codable, Sendable, Equatable {
    public let outputLanguage: RenewalAiLanguage
    public let executiveSummary: String
    public let estimatedAnnualSavings: String
    public let topActions: [RenewalAiActionRecommendation]
    public let riskAlerts: [String]
    public let itemTranslations: [RenewalAiItemTranslation]
    public let generatedAtTs: Int64
    public var fromCache: Bool
    public var isDemoFallback: Bool

    enum CodingKeys: String, CodingKey {
        case outputLanguage = "output_language"
        case executiveSummary = "executive_summary"
        case estimatedAnnualSavings = "estimated_annual_savings"
        case topActions = "top_actions"
        case riskAlerts = "risk_alerts"
        case itemTranslations = "item_translations"
        case generatedAtTs = "generated_at_ts"
        case fromCache = "from_cache"
        case isDemoFallback = "is_demo_fallback"
    }

    public init(
        outputLanguage: RenewalAiLanguage,
        executiveSummary: String,
        estimatedAnnualSavings: String,
        topActions: [RenewalAiActionRecommendation],
        riskAlerts: [String],
        itemTranslations: [RenewalAiItemTranslation] = [],
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        fromCache: Bool = false,
        isDemoFallback: Bool = false
    ) {
        self.outputLanguage = outputLanguage
        self.executiveSummary = executiveSummary
        self.estimatedAnnualSavings = estimatedAnnualSavings
        self.topActions = topActions
        self.riskAlerts = riskAlerts
        self.itemTranslations = itemTranslations
        self.generatedAtTs = generatedAtTs
        self.fromCache = fromCache
        self.isDemoFallback = isDemoFallback
    }

    public func translation(forItemId itemId: String) -> RenewalAiItemTranslation? {
        itemTranslations.first { $0.itemId == itemId }
    }
}

/// Single deterministic factual-preservation check item for a generated negotiation draft.
public struct RenewalAiFactualCheckItem: Identifiable, Codable, Sendable, Equatable {
    public var id: String { "\(label):\(expectedValue)" }
    public let label: String
    public let expectedValue: String
    public let preserved: Bool

    public init(label: String, expectedValue: String, preserved: Bool) {
        self.label = label
        self.expectedValue = expectedValue
        self.preserved = preserved
    }
}

/// Generated cross-language negotiation or cancellation draft paired with native back-translation.
public struct RenewalAiNegotiationDraft: Codable, Sendable, Equatable {
    public let itemId: String
    public let intent: RenewalAiPlaybookIntent
    public let tone: RenewalAiTone
    public let targetLanguage: RenewalAiLanguage
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var leverageSummary: String
    public let glossaryAppliedCount: Int
    public let isDemoFallback: Bool
    public let generatedAtTs: Int64

    public init(
        itemId: String,
        intent: RenewalAiPlaybookIntent,
        tone: RenewalAiTone,
        targetLanguage: RenewalAiLanguage,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        leverageSummary: String = "",
        glossaryAppliedCount: Int = 0,
        isDemoFallback: Bool = false,
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.itemId = itemId
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.leverageSummary = leverageSummary
        self.glossaryAppliedCount = max(0, glossaryAppliedCount)
        self.isDemoFallback = isDemoFallback
        self.generatedAtTs = generatedAtTs
    }
}

/// Identifiable launch payload for presenting `RenewalAiNegotiationSheetView`.
public struct RenewalAiNegotiationRequest: Identifiable, Sendable, Equatable {
    public var id: String { "\(item.id):\(initialIntent.rawValue)" }
    public let item: RenewalRadarItem
    public let initialIntent: RenewalAiPlaybookIntent

    public init(item: RenewalRadarItem, initialIntent: RenewalAiPlaybookIntent) {
        self.item = item
        self.initialIntent = initialIntent
    }
}
