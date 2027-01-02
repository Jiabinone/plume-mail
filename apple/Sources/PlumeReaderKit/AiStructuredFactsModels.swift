import Foundation

public enum AiFactSeverity: String, Codable, Sendable, CaseIterable, Hashable {
    case high
    case medium
    case low

    public static func parse(_ raw: String?) -> AiFactSeverity {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "high", "critical", "urgent", "p0", "p1", "高":
            return .high
        case "low", "minor", "info", "p3", "低":
            return .low
        default:
            return .medium
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiStructuredFactsL10n.string("facts.severity.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiCommitmentStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case pending
    case confirmed
    case atRisk = "at_risk"

    public static func parse(_ raw: String?) -> AiCommitmentStatus {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "confirmed", "agreed", "done", "completed", "已确认":
            return .confirmed
        case "at_risk", "atrisk", "risk", "blocked", "overdue", "有风险":
            return .atRisk
        default:
            return .pending
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiStructuredFactsL10n.string("facts.commitment_status.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiCostCategory: String, Codable, Sendable, CaseIterable, Hashable {
    case invoice
    case quote
    case budget
    case fee
    case refund

    public static func parse(_ raw: String?) -> AiCostCategory {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "quote", "quotation", "estimate", "proposal", "报价":
            return .quote
        case "budget", "cap", "limit", "预算":
            return .budget
        case "fee", "charge", "penalty", "surcharge", "费用":
            return .fee
        case "refund", "credit", "reimbursement", "退款":
            return .refund
        default:
            return .invoice
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiStructuredFactsL10n.string("facts.cost_category.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiContractClauseType: String, Codable, Sendable, CaseIterable, Hashable {
    case renewal
    case liability
    case payment
    case termination
    case confidentiality
    case sla
    case other

    public static func parse(_ raw: String?) -> AiContractClauseType {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "renewal", "auto_renewal", "autorenewal", "自动续约", "续约":
            return .renewal
        case "liability", "indemnity", "indemnification", "责任", "赔偿":
            return .liability
        case "payment", "billing", "net", "付款":
            return .payment
        case "termination", "cancellation", "exit", "解约", "终止":
            return .termination
        case "confidentiality", "nda", "privacy", "保密":
            return .confidentiality
        case "sla", "uptime", "service_level", "服务等级":
            return .sla
        default:
            return .other
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiStructuredFactsL10n.string("facts.clause_type.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiTrackingKind: String, Codable, Sendable, CaseIterable, Hashable {
    case parcel
    case order
    case contract
    case ticket
    case invoice
    case reference

    public static func parse(_ raw: String?) -> AiTrackingKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "parcel", "shipment", "tracking", "courier", "快递", "物流":
            return .parcel
        case "order", "po", "purchase_order", "订单":
            return .order
        case "contract", "agreement", "msa", "sow", "合同":
            return .contract
        case "ticket", "case", "issue", "support", "工单":
            return .ticket
        case "invoice", "bill", "receipt", "发票":
            return .invoice
        default:
            return .reference
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiStructuredFactsL10n.string("facts.tracking_kind.\(rawValue)", localeCode: localeCode)
    }
}

public enum AiFactCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case commitments
    case deadlines
    case costs
    case clauses
    case tracking

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .commitments: return "handshake"
        case .deadlines: return "calendar.badge.clock"
        case .costs: return "dollarsign.circle"
        case .clauses: return "doc.text.magnifyingglass"
        case .tracking: return "shippingbox"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AiStructuredFactsL10n.string("facts.category.\(rawValue)", localeCode: localeCode)
    }
}

public struct AiCommitmentItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var owner: String
    public var counterparty: String
    public var summary: String
    public var status: AiCommitmentStatus
    public var dueHint: String?
    public var sourceQuote: String?

    public init(
        id: String,
        owner: String,
        counterparty: String,
        summary: String,
        status: AiCommitmentStatus = .pending,
        dueHint: String? = nil,
        sourceQuote: String? = nil
    ) {
        self.id = id
        self.owner = owner
        self.counterparty = counterparty
        self.summary = summary
        self.status = status
        self.dueHint = dueHint
        self.sourceQuote = sourceQuote
    }
}

public struct AiDeadlineItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var title: String
    public var dateText: String
    public var isoDateHint: String?
    public var urgency: AiFactSeverity
    public var owner: String?
    public var sourceQuote: String?

    public init(
        id: String,
        title: String,
        dateText: String,
        isoDateHint: String? = nil,
        urgency: AiFactSeverity = .medium,
        owner: String? = nil,
        sourceQuote: String? = nil
    ) {
        self.id = id
        self.title = title
        self.dateText = dateText
        self.isoDateHint = isoDateHint
        self.urgency = urgency
        self.owner = owner
        self.sourceQuote = sourceQuote
    }
}

public struct AiCostFactItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var label: String
    public var amountDisplay: String
    public var currency: String?
    public var category: AiCostCategory
    public var dueHint: String?
    public var sourceQuote: String?

    public init(
        id: String,
        label: String,
        amountDisplay: String,
        currency: String? = nil,
        category: AiCostCategory = .invoice,
        dueHint: String? = nil,
        sourceQuote: String? = nil
    ) {
        self.id = id
        self.label = label
        self.amountDisplay = amountDisplay
        self.currency = currency
        self.category = category
        self.dueHint = dueHint
        self.sourceQuote = sourceQuote
    }
}

public struct AiContractClauseItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var title: String
    public var clauseType: AiContractClauseType
    public var severity: AiFactSeverity
    public var plainExplanation: String
    public var sourceQuote: String?

    public init(
        id: String,
        title: String,
        clauseType: AiContractClauseType = .other,
        severity: AiFactSeverity = .medium,
        plainExplanation: String,
        sourceQuote: String? = nil
    ) {
        self.id = id
        self.title = title
        self.clauseType = clauseType
        self.severity = severity
        self.plainExplanation = plainExplanation
        self.sourceQuote = sourceQuote
    }
}

public struct AiTrackingIdentifierItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var kind: AiTrackingKind
    public var code: String
    public var carrierOrSystem: String?
    public var statusHint: String?
    public var sourceQuote: String?

    public init(
        id: String,
        kind: AiTrackingKind = .reference,
        code: String,
        carrierOrSystem: String? = nil,
        statusHint: String? = nil,
        sourceQuote: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.code = code
        self.carrierOrSystem = carrierOrSystem
        self.statusHint = statusHint
        self.sourceQuote = sourceQuote
    }
}

public struct AiStructuredFactsReport: Codable, Sendable, Equatable {
    public var messageId: String
    public var outputLanguage: String
    public var sourceLanguage: String
    public var executiveBrief: String
    public var generatedAtTs: Int64
    public var isDemoFallback: Bool
    public var commitments: [AiCommitmentItem]
    public var deadlines: [AiDeadlineItem]
    public var costs: [AiCostFactItem]
    public var contractClauses: [AiContractClauseItem]
    public var trackingIdentifiers: [AiTrackingIdentifierItem]

    public init(
        messageId: String,
        outputLanguage: String,
        sourceLanguage: String,
        executiveBrief: String,
        generatedAtTs: Int64,
        isDemoFallback: Bool = false,
        commitments: [AiCommitmentItem] = [],
        deadlines: [AiDeadlineItem] = [],
        costs: [AiCostFactItem] = [],
        contractClauses: [AiContractClauseItem] = [],
        trackingIdentifiers: [AiTrackingIdentifierItem] = []
    ) {
        self.messageId = messageId
        self.outputLanguage = outputLanguage
        self.sourceLanguage = sourceLanguage
        self.executiveBrief = executiveBrief
        self.generatedAtTs = generatedAtTs
        self.isDemoFallback = isDemoFallback
        self.commitments = commitments
        self.deadlines = deadlines
        self.costs = costs
        self.contractClauses = contractClauses
        self.trackingIdentifiers = trackingIdentifiers
    }

    public var totalFactCount: Int {
        commitments.count + deadlines.count + costs.count + contractClauses.count + trackingIdentifiers.count
    }

    public var highRiskCount: Int {
        let highDeadlines = deadlines.filter { $0.urgency == .high }.count
        let highClauses = contractClauses.filter { $0.severity == .high }.count
        let riskyCommitments = commitments.filter { $0.status == .atRisk }.count
        return highDeadlines + highClauses + riskyCommitments
    }

    public var isEmpty: Bool {
        totalFactCount == 0 && executiveBrief.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func count(for category: AiFactCategory) -> Int {
        switch category {
        case .all: return totalFactCount
        case .commitments: return commitments.count
        case .deadlines: return deadlines.count
        case .costs: return costs.count
        case .clauses: return contractClauses.count
        case .tracking: return trackingIdentifiers.count
        }
    }
}
