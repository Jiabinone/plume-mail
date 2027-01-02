import Foundation
import PlumeModels

/// Severity tier for an AI or heuristic expense ledger audit flag.
public enum ReceiptAiAnomalySeverity: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case warning = "warning"
    case attention = "attention"
    case info = "info"

    public var id: String { rawValue }

    public var rank: Int {
        switch self {
        case .warning: 2
        case .attention: 1
        case .info: 0
        }
    }

    public var systemImage: String {
        switch self {
        case .warning: "exclamationmark.octagon.fill"
        case .attention: "exclamationmark.triangle.fill"
        case .info: "info.circle.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReceiptLedgerAiL10n.string("receipt_ai.severity.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ReceiptAiAnomalySeverity {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch norm {
        case "warning", "high", "critical", "error": return .warning
        case "attention", "medium", "warn": return .attention
        default: return .info
        }
    }
}

/// Classification of expense compliance or data-quality anomalies detected in the receipt ledger.
public enum ReceiptAiAnomalyKind: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case possibleDuplicate = "possible_duplicate"
    case missingAmount = "missing_amount"
    case currencyMismatch = "currency_mismatch"
    case taxDocCheck = "tax_doc_check"
    case policyNote = "policy_note"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .possibleDuplicate: "square.on.square.dashed"
        case .missingAmount: "questionmark.circle"
        case .currencyMismatch: "dollarsign.arrow.circlepath"
        case .taxDocCheck: "doc.badge.gearshape"
        case .policyNote: "checklist"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReceiptLedgerAiL10n.string("receipt_ai.anomaly_kind.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String?) -> ReceiptAiAnomalyKind {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        switch norm {
        case "possible_duplicate", "duplicate", "duplicate_charge":
            return .possibleDuplicate
        case "missing_amount", "no_amount", "unverified_amount":
            return .missingAmount
        case "currency_mismatch", "fx_mismatch", "wrong_currency":
            return .currencyMismatch
        case "tax_doc_check", "missing_tax", "vat_check", "invoice_check":
            return .taxDocCheck
        case "policy_note", "policy", "compliance":
            return .policyNote
        default:
            if norm.contains("duplic") { return .possibleDuplicate }
            if norm.contains("amount") { return .missingAmount }
            if norm.contains("currenc") || norm.contains("fx") { return .currencyMismatch }
            if norm.contains("tax") || norm.contains("vat") || norm.contains("doc") { return .taxDocCheck }
            return .policyNote
        }
    }
}

/// Single anomaly or compliance finding surfaced by the AI Multi-Currency Receipt Auditor.
public struct ReceiptAiAnomaly: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let entryId: String?
    public let kind: ReceiptAiAnomalyKind
    public let severity: ReceiptAiAnomalySeverity
    public let title: String
    public let detail: String
    public let recommendedAction: String

    enum CodingKeys: String, CodingKey {
        case id
        case entryId = "entry_id"
        case kind
        case severity
        case title
        case detail
        case recommendedAction = "recommended_action"
    }

    public init(
        id: String,
        entryId: String? = nil,
        kind: ReceiptAiAnomalyKind,
        severity: ReceiptAiAnomalySeverity,
        title: String,
        detail: String,
        recommendedAction: String
    ) {
        self.id = id
        self.entryId = entryId
        self.kind = kind
        self.severity = severity
        self.title = title
        self.detail = detail
        self.recommendedAction = recommendedAction
    }
}

/// One-click category reclassification proposal for an expense ledger entry.
public struct ReceiptAiCategorySuggestion: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { entryId }
    public let entryId: String
    public let vendor: String
    public let currentCategory: ExpenseCategory
    public let suggestedCategory: ExpenseCategory
    public let reason: String

    enum CodingKeys: String, CodingKey {
        case entryId = "entry_id"
        case vendor
        case currentCategory = "current_category"
        case suggestedCategory = "suggested_category"
        case reason
    }

    public init(
        entryId: String,
        vendor: String,
        currentCategory: ExpenseCategory,
        suggestedCategory: ExpenseCategory,
        reason: String
    ) {
        self.entryId = entryId
        self.vendor = vendor
        self.currentCategory = currentCategory
        self.suggestedCategory = suggestedCategory
        self.reason = reason
    }
}

/// Normalized/translated accounting line-item description for a ledger entry.
public struct ReceiptAiTranslatedItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { entryId }
    public let entryId: String
    public let vendor: String
    public let originalSubject: String
    public let localizedDescription: String
    public let formattedAmount: String
    public let category: ExpenseCategory

    enum CodingKeys: String, CodingKey {
        case entryId = "entry_id"
        case vendor
        case originalSubject = "original_subject"
        case localizedDescription = "localized_description"
        case formattedAmount = "formatted_amount"
        case category
    }

    public init(
        entryId: String,
        vendor: String,
        originalSubject: String,
        localizedDescription: String,
        formattedAmount: String,
        category: ExpenseCategory
    ) {
        self.entryId = entryId
        self.vendor = vendor
        self.originalSubject = originalSubject
        self.localizedDescription = localizedDescription
        self.formattedAmount = formattedAmount
        self.category = category
    }
}

/// Complete AI Multi-Currency Audit & Normalization report for the currently filtered ledger.
public struct ReceiptLedgerAiAuditReport: Codable, Sendable, Equatable {
    public let targetLanguageCode: String
    public let readinessScore: Int
    public let executiveSummary: String
    public let taxReadinessNote: String
    public let anomalies: [ReceiptAiAnomaly]
    public var categorySuggestions: [ReceiptAiCategorySuggestion]
    public let translatedItems: [ReceiptAiTranslatedItem]
    public let generatedAtTs: Int64
    public let isHeuristicFallback: Bool
    public var fromCache: Bool

    public var targetLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: targetLanguageCode)
    }

    enum CodingKeys: String, CodingKey {
        case targetLanguageCode = "target_language_code"
        case readinessScore = "readiness_score"
        case executiveSummary = "executive_summary"
        case taxReadinessNote = "tax_readiness_note"
        case anomalies
        case categorySuggestions = "category_suggestions"
        case translatedItems = "translated_items"
        case generatedAtTs = "generated_at_ts"
        case isHeuristicFallback = "is_heuristic_fallback"
        case fromCache = "from_cache"
    }

    public init(
        targetLanguageCode: String,
        readinessScore: Int,
        executiveSummary: String,
        taxReadinessNote: String,
        anomalies: [ReceiptAiAnomaly],
        categorySuggestions: [ReceiptAiCategorySuggestion],
        translatedItems: [ReceiptAiTranslatedItem],
        generatedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        isHeuristicFallback: Bool = false,
        fromCache: Bool = false
    ) {
        self.targetLanguageCode = targetLanguageCode
        self.readinessScore = max(0, min(100, readinessScore))
        self.executiveSummary = executiveSummary
        self.taxReadinessNote = taxReadinessNote
        self.anomalies = anomalies
        self.categorySuggestions = categorySuggestions
        self.translatedItems = translatedItems
        self.generatedAtTs = generatedAtTs
        self.isHeuristicFallback = isHeuristicFallback
        self.fromCache = fromCache
    }
}

/// Template purpose for the Bilingual Reimbursement & Finance Memo Studio.
public enum ReceiptReimbursementPurpose: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case financeReimbursement = "finance_reimbursement"
    case clientPassThrough = "client_pass_through"
    case accountantTaxPack = "accountant_tax_pack"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .financeReimbursement: "building.columns"
        case .clientPassThrough: "briefcase"
        case .accountantTaxPack: "doc.plaintext"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReceiptLedgerAiL10n.string("receipt_ai.purpose.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ReceiptLedgerAiL10n.string("receipt_ai.purpose.\(rawValue).desc", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .financeReimbursement:
            return "Submit an employee/founder expense reimbursement claim to Finance/HR: list multi-currency subtotals, itemize approved receipts clearly, note any unverified items if applicable, and request payout approval."
        case .clientPassThrough:
            return "Bill approved reimbursable pass-through expenses to a client: present itemized travel, software, or project expenses cleanly by currency, reference the project/cost code if provided, and maintain commercial clarity."
        case .accountantTaxPack:
            return "Deliver a structured bookkeeping & tax-prep receipt pack summary to an external accountant or CPA: group multi-currency totals, highlight VAT/tax-invoice readiness, and include a crisp itemized schedule."
        }
    }
}

/// Register/tone for drafting reimbursement cover emails.
public enum ReceiptReimbursementTone: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case formal = "formal"
    case concise = "concise"
    case friendly = "friendly"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .formal: "building.columns"
        case .concise: "bolt"
        case .friendly: "hand.wave"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReceiptLedgerAiL10n.string("receipt_ai.tone.\(rawValue)", localeCode: localeCode)
    }

    public var promptDirective: String {
        switch self {
        case .formal:
            return "Formal Corporate Register: structured, audit-ready phrasing suitable for finance controllers, CPAs, and enterprise procurement."
        case .concise:
            return "Crisp & Concise: minimal prose, bulleted multi-currency totals and direct call to action."
        case .friendly:
            return "Warm & Collaborative: polite, appreciative working-partner tone while keeping all figures and dates exact."
        }
    }
}

/// Single deterministic multi-currency numeric check item for the reimbursement studio.
public struct ReceiptNumericGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let label: String
    public let expectedValue: String
    public let isPreserved: Bool

    public init(id: String, label: String, expectedValue: String, isPreserved: Bool) {
        self.id = id
        self.label = label
        self.expectedValue = expectedValue
        self.isPreserved = isPreserved
    }
}

/// Generated bilingual reimbursement cover email paired with native back-translation and numeric checks.
public struct ReceiptReimbursementDraft: Codable, Sendable, Equatable {
    public let purpose: ReceiptReimbursementPurpose
    public let tone: ReceiptReimbursementTone
    public let targetLanguage: TranslationTargetLanguage
    public let recipientEmail: String
    public let projectCode: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var numericChecks: [ReceiptNumericGuardItem]
    public let isDemoFallback: Bool

    public init(
        purpose: ReceiptReimbursementPurpose,
        tone: ReceiptReimbursementTone,
        targetLanguage: TranslationTargetLanguage,
        recipientEmail: String,
        projectCode: String,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        numericChecks: [ReceiptNumericGuardItem],
        isDemoFallback: Bool = false
    ) {
        self.purpose = purpose
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.recipientEmail = recipientEmail
        self.projectCode = projectCode
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.numericChecks = numericChecks
        self.isDemoFallback = isDemoFallback
    }
}
