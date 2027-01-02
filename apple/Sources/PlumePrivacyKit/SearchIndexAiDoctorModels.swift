import Foundation
import PlumeModels

/// Overall recall or finding severity assessed by the AI FTS5 Search Recall Doctor.
public enum SearchIndexAiSeverity: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case optimal
    case advisory
    case critical

    public var symbolName: String {
        switch self {
        case .optimal: return "checkmark.seal.fill"
        case .advisory: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        SearchIndexAiDoctorL10n.string("fts_ai.severity.\(rawValue)", localeCode: localeCode)
    }
}

/// Practical CJK/multilingual substring recall grade derived from the active SQLite FTS5 tokenizer.
public enum SearchIndexAiCjkGrade: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case high
    case medium
    case limited

    public func localizedLabel(localeCode: String) -> String {
        SearchIndexAiDoctorL10n.string("fts_ai.cjk_grade.\(rawValue)", localeCode: localeCode)
    }
}

/// Diagnostic finding categories specific to SQLite FTS5 multilingual indexing and coverage.
public enum SearchIndexAiFindingKind: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case cjkTokenizerBoundaryRisk = "cjk_tokenizer_boundary_risk"
    case missingFtsCoverageGap = "missing_fts_coverage_gap"
    case uncachedBodyBlindSpot = "uncached_body_blind_spot"
    case orphanIndexDrift = "orphan_index_drift"
    case integrityFailure = "integrity_failure"
    case shadowTableBloat = "shadow_table_bloat"
}

/// Actionable bilingual finding surfaced by the Search Recall Doctor.
public struct SearchIndexAiFinding: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let severity: SearchIndexAiSeverity
    public let kind: SearchIndexAiFindingKind
    public let titleZh: String
    public let titleEn: String
    public let detailZh: String
    public let detailEn: String
    public let recommendedAction: SearchIndexAction?

    public init(
        id: String,
        severity: SearchIndexAiSeverity,
        kind: SearchIndexAiFindingKind,
        titleZh: String,
        titleEn: String,
        detailZh: String,
        detailEn: String,
        recommendedAction: SearchIndexAction? = nil
    ) {
        self.id = id
        self.severity = severity
        self.kind = kind
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.detailZh = detailZh
        self.detailEn = detailEn
        self.recommendedAction = recommendedAction
    }

    public func title(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? titleZh : titleEn
    }

    public func detail(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? detailZh : detailEn
    }
}

/// Bilingual AI + deterministic diagnosis report for the local FTS5 search index.
public struct SearchIndexAiDiagnosisReport: Codable, Sendable, Equatable {
    public let recallScore: Int
    public let overallSeverity: SearchIndexAiSeverity
    public let tokenizerProfileZh: String
    public let tokenizerProfileEn: String
    public let cjkRecallGrade: SearchIndexAiCjkGrade
    public let findings: [SearchIndexAiFinding]
    public let executiveSummaryZh: String
    public let executiveSummaryEn: String
    public let recommendedMaintenanceSequence: [SearchIndexAction]
    public let isDemoFallback: Bool
    public var fromCache: Bool
    public let generatedAtIso: String

    public init(
        recallScore: Int,
        overallSeverity: SearchIndexAiSeverity,
        tokenizerProfileZh: String,
        tokenizerProfileEn: String,
        cjkRecallGrade: SearchIndexAiCjkGrade,
        findings: [SearchIndexAiFinding],
        executiveSummaryZh: String,
        executiveSummaryEn: String,
        recommendedMaintenanceSequence: [SearchIndexAction],
        isDemoFallback: Bool,
        fromCache: Bool = false,
        generatedAtIso: String
    ) {
        self.recallScore = min(100, max(0, recallScore))
        self.overallSeverity = overallSeverity
        self.tokenizerProfileZh = tokenizerProfileZh
        self.tokenizerProfileEn = tokenizerProfileEn
        self.cjkRecallGrade = cjkRecallGrade
        self.findings = findings
        self.executiveSummaryZh = executiveSummaryZh
        self.executiveSummaryEn = executiveSummaryEn
        self.recommendedMaintenanceSequence = recommendedMaintenanceSequence
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
        self.generatedAtIso = generatedAtIso
    }

    public func tokenizerProfile(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? tokenizerProfileZh : tokenizerProfileEn
    }

    public func executiveSummary(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? executiveSummaryZh : executiveSummaryEn
    }
}

/// Deterministic Fact Guard checking that emails, domains, numbers/invoice IDs,
/// and quoted tokens from the user's intent survive intact in `compiledQuery`.
public struct SearchIndexAiFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public let preservedEmails: [String]
    public let missingEmails: [String]
    public let preservedDomains: [String]
    public let missingDomains: [String]
    public let preservedIdentifiers: [String]
    public let missingIdentifiers: [String]
    public let preservedQuotedTokens: [String]
    public let missingQuotedTokens: [String]
    public let warnings: [String]
    public let isVerified: Bool

    public var checkedCount: Int {
        preservedEmails.count + missingEmails.count
            + preservedDomains.count + missingDomains.count
            + preservedIdentifiers.count + missingIdentifiers.count
            + preservedQuotedTokens.count + missingQuotedTokens.count
    }

    public var preservedCount: Int {
        preservedEmails.count + preservedDomains.count + preservedIdentifiers.count + preservedQuotedTokens.count
    }

    public init(
        preservedEmails: [String] = [],
        missingEmails: [String] = [],
        preservedDomains: [String] = [],
        missingDomains: [String] = [],
        preservedIdentifiers: [String] = [],
        missingIdentifiers: [String] = [],
        preservedQuotedTokens: [String] = [],
        missingQuotedTokens: [String] = [],
        warnings: [String] = [],
        isVerified: Bool? = nil
    ) {
        self.preservedEmails = preservedEmails
        self.missingEmails = missingEmails
        self.preservedDomains = preservedDomains
        self.missingDomains = missingDomains
        self.preservedIdentifiers = preservedIdentifiers
        self.missingIdentifiers = missingIdentifiers
        self.preservedQuotedTokens = preservedQuotedTokens
        self.missingQuotedTokens = missingQuotedTokens
        self.warnings = warnings
        self.isVerified = isVerified ?? (
            missingEmails.isEmpty
                && missingDomains.isEmpty
                && missingIdentifiers.isEmpty
                && missingQuotedTokens.isEmpty
        )
    }
}

/// Compiled FTS5 cross-language query pack with bilingual synonym expansions and Fact Guard verification.
public struct SearchIndexAiQueryPack: Codable, Sendable, Equatable {
    public let originalIntent: String
    public let compiledQuery: String
    public let primaryKeywordsZh: [String]
    public let primaryKeywordsEn: [String]
    public let cjkFallbackTerms: [String]
    public let explanationZh: String
    public let explanationEn: String
    public let factGuard: SearchIndexAiFactGuardReport
    public let reasoningSummary: String
    public let isDemoFallback: Bool
    public var fromCache: Bool

    public init(
        originalIntent: String,
        compiledQuery: String,
        primaryKeywordsZh: [String],
        primaryKeywordsEn: [String],
        cjkFallbackTerms: [String],
        explanationZh: String,
        explanationEn: String,
        factGuard: SearchIndexAiFactGuardReport,
        reasoningSummary: String,
        isDemoFallback: Bool,
        fromCache: Bool = false
    ) {
        self.originalIntent = originalIntent
        self.compiledQuery = compiledQuery
        self.primaryKeywordsZh = primaryKeywordsZh
        self.primaryKeywordsEn = primaryKeywordsEn
        self.cjkFallbackTerms = cjkFallbackTerms
        self.explanationZh = explanationZh
        self.explanationEn = explanationEn
        self.factGuard = factGuard
        self.reasoningSummary = reasoningSummary
        self.isDemoFallback = isDemoFallback
        self.fromCache = fromCache
    }

    public func explanation(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? explanationZh : explanationEn
    }
}

/// Curated multilingual search-intent presets for instant verification inside the Query Lab.
public struct SearchIndexAiQueryPreset: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let symbolName: String
    public let titleZh: String
    public let titleEn: String
    public let intentZh: String
    public let intentEn: String

    public init(
        id: String,
        symbolName: String,
        titleZh: String,
        titleEn: String,
        intentZh: String,
        intentEn: String
    ) {
        self.id = id
        self.symbolName = symbolName
        self.titleZh = titleZh
        self.titleEn = titleEn
        self.intentZh = intentZh
        self.intentEn = intentEn
    }

    public func title(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? titleZh : titleEn
    }

    public func intent(localeCode: String) -> String {
        AppLanguage.from(code: localeCode) == .zhHans ? intentZh : intentEn
    }

    public static let presets: [SearchIndexAiQueryPreset] = [
        SearchIndexAiQueryPreset(
            id: "invoice_receipt",
            symbolName: "doc.text.magnifyingglass",
            titleZh: "跨语言发票与收据",
            titleEn: "Cross-Language Invoice / Receipt",
            intentZh: "查找来自 billing@stripe.com 或 包含 INV-2026-0419 的英文发票、收据或付款凭证附件",
            intentEn: "Find bilingual invoices, tax receipts, or payment confirmations from billing@stripe.com with INV-2026-0419 and attachment"
        ),
        SearchIndexAiQueryPreset(
            id: "contract_nda",
            symbolName: "signature",
            titleZh: "双语合同与 NDA 修订",
            titleEn: "Bilingual Contract & NDA Redlines",
            intentZh: "检索含有 \"Master Services Agreement\" 或 保密协议 NDA 修订条款的法务往来邮件",
            intentEn: "Search legal threads mentioning \"Master Services Agreement\", NDA redlines, or 保密协议 clauses"
        ),
        SearchIndexAiQueryPreset(
            id: "vendor_shipment",
            symbolName: "shippingbox.and.arrow.backward",
            titleZh: "日中供应商清关物流",
            titleEn: "JP/CN Vendor Shipment Lookup",
            intentZh: "查一下上季度东京供应商 yamato-logistics.co.jp 的清关发票、提单或报价单",
            intentEn: "Look up customs clearance invoices, waybills, or quotes from Tokyo vendor yamato-logistics.co.jp"
        ),
        SearchIndexAiQueryPreset(
            id: "vip_followup",
            symbolName: "star.bubble.fill",
            titleZh: "未读 VIP 待办跟进",
            titleEn: "Unread VIP Action Follow-Ups",
            intentZh: "筛选未读 VIP 发件人关于 审批、截止日期 或 \"Q2 budget\" 的待办跟进邮件",
            intentEn: "Find unread VIP messages requesting approval, deadline sign-off, or \"Q2 budget\" follow-up"
        ),
    ]
}

/// Segmented tabs inside the 840×600 AI Search Recall Doctor Studio sheet.
public enum SearchIndexAiStudioTab: String, CaseIterable, Identifiable, Sendable {
    case diagnosis
    case queryLab = "query_lab"
    case auditExport = "audit_export"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .diagnosis: return "stethoscope"
        case .queryLab: return "text.magnifyingglass"
        case .auditExport: return "doc.text.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SearchIndexAiDoctorL10n.string("fts_ai.tab.\(rawValue)", localeCode: localeCode)
    }
}
