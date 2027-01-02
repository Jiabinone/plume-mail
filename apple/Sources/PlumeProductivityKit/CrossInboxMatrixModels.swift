import Foundation
import PlumeModels

/// High-frequency cross-inbox bilingual research presets.
public enum CrossInboxMatrixPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case vendorQuotes = "vendor_quotes"
    case projectMilestones = "project_milestones"
    case contractTerms = "contract_terms"
    case executivePulse = "executive_pulse"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .vendorQuotes: "chart.bar.doc.horizontal"
        case .projectMilestones: "flag.2.crossed"
        case .contractTerms: "doc.text.magnifyingglass"
        case .executivePulse: "globe.badge.chevron.backward"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        CrossInboxMatrixL10n.string("cross_matrix.preset.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        CrossInboxMatrixL10n.string("cross_matrix.preset.\(rawValue).subtitle", localeCode: localeCode)
    }

    public func defaultQuery(localeCode: String) -> String {
        CrossInboxMatrixL10n.string("cross_matrix.preset.\(rawValue).query", localeCode: localeCode)
    }

    public var keywords: [String] {
        switch self {
        case .vendorQuotes:
            return [
                "quote", "pricing", "price", "cost", "sla", "uptime", "vendor", "aws", "cloud",
                "proposal", "renewal", "discount", "arr", "usd", "jpy", "eur",
                "报价", "价格", "成本", "费用", "SLA", "节点", "方案", "供应商", "合规",
                "見積", "料金", "東京", "可用性", "提案",
            ]
        case .projectMilestones:
            return [
                "milestone", "deadline", "launch", "blocker", "risk", "eta", "release", "roadmap",
                "weekly", "update", "status", "tokyo", "berlin", "apac",
                "里程碑", "进度", "排期", "阻塞", "风险", "上线", "周报", "交付", "负责人",
                "スケジュール", "進捗", "課題", "期限",
            ]
        case .contractTerms:
            return [
                "contract", "msa", "dpa", "clause", "liability", "indemnity", "approval", "legal",
                "renewal", "notice", "termination", "audit", "soc2", "gdpr", "iso",
                "合同", "条款", "审批", "赔偿", "续约", "违约", "法务", "合规", "隐私",
                "契約", "条項", "承認", "法務",
            ]
        case .executivePulse:
            return [
                "urgent", "priority", "executive", "board", "decision", "approve", "budget",
                "escalation", "vip", "summary", "brief", "action",
                "高优", "紧急", "决策", "审批", "预算", "汇报", "本周", "重点",
                "重要", "至急", "決裁", "承認",
            ]
        }
    }
}

/// Cell rendering mode inside `CrossInboxMatrixTableView`.
public enum CrossInboxMatrixCellDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case bilingual = "bilingual"
    case targetOnly = "target_only"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        CrossInboxMatrixL10n.string("cross_matrix.table.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Semantic rating badge for a matrix cell.
public enum CrossInboxMatrixCellStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case best = "best"
    case risk = "risk"
    case missing = "missing"
    case neutral = "neutral"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .best: "checkmark.seal.fill"
        case .risk: "exclamationmark.triangle.fill"
        case .missing: "questionmark.circle"
        case .neutral: "minus.circle"
        }
    }

    public func localizedBadge(localeCode: String) -> String {
        CrossInboxMatrixL10n.string("cross_matrix.table.status.\(rawValue)", localeCode: localeCode)
    }

    public static func from(raw: String) -> CrossInboxMatrixCellStatus {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "best", "win", "winner", "optimal", "recommended", "pass", "strong":
            return .best
        case "risk", "danger", "warning", "warn", "high_risk", "caution", "blocker":
            return .risk
        case "missing", "none", "unknown", "na", "n/a", "tbd", "omitted", "unmentioned":
            return .missing
        default:
            return .neutral
        }
    }
}

/// Recalled email candidate displayed in the studio source selector strip.
public struct CrossInboxMatrixCandidate: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let messageId: String
    public var citationIndex: Int
    public let subject: String
    public let senderLabel: String
    public let senderAddress: String
    public let snippet: String
    public let dateTs: Int64
    public let dateLabel: String
    public let sourceLanguageCode: String
    public let relevanceScore: Int
    public var isVip: Bool
    public var hasAttachments: Bool
    public var isSelected: Bool
    public var isSyntheticDemo: Bool

    public init(
        id: String? = nil,
        messageId: String,
        citationIndex: Int,
        subject: String,
        senderLabel: String,
        senderAddress: String,
        snippet: String,
        dateTs: Int64,
        dateLabel: String,
        sourceLanguageCode: String,
        relevanceScore: Int,
        isVip: Bool = false,
        hasAttachments: Bool = false,
        isSelected: Bool = true,
        isSyntheticDemo: Bool = false
    ) {
        self.id = id ?? messageId
        self.messageId = messageId
        self.citationIndex = citationIndex
        self.subject = subject
        self.senderLabel = senderLabel
        self.senderAddress = senderAddress
        self.snippet = snippet
        self.dateTs = dateTs
        self.dateLabel = dateLabel
        self.sourceLanguageCode = sourceLanguageCode
        self.relevanceScore = relevanceScore
        self.isVip = isVip
        self.hasAttachments = hasAttachments
        self.isSelected = isSelected
        self.isSyntheticDemo = isSyntheticDemo
    }
}

/// Column representing one cited email/entity in the comparison matrix.
public struct CrossInboxMatrixColumn: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let citationIndex: Int
    public let messageId: String
    public let entityLabel: String
    public let senderLabel: String
    public let sourceLanguageCode: String
    public let dateLabel: String

    public init(
        id: String,
        citationIndex: Int,
        messageId: String,
        entityLabel: String,
        senderLabel: String,
        sourceLanguageCode: String,
        dateLabel: String
    ) {
        self.id = id
        self.citationIndex = citationIndex
        self.messageId = messageId
        self.entityLabel = entityLabel
        self.senderLabel = senderLabel
        self.sourceLanguageCode = sourceLanguageCode
        self.dateLabel = dateLabel
    }
}

/// Bilingual cell inside a matrix row.
public struct CrossInboxMatrixCell: Identifiable, Codable, Hashable, Sendable {
    public var id: String { columnId }
    public let columnId: String
    public let translatedValue: String
    public let originalValue: String
    public let status: CrossInboxMatrixCellStatus
    public let note: String

    public init(
        columnId: String,
        translatedValue: String,
        originalValue: String,
        status: CrossInboxMatrixCellStatus = .neutral,
        note: String = ""
    ) {
        self.columnId = columnId
        self.translatedValue = translatedValue
        self.originalValue = originalValue
        self.status = status
        self.note = note
    }
}

/// Single comparison dimension row across candidate columns.
public struct CrossInboxMatrixRow: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let criterion: String
    public let criterionOriginal: String
    public let cells: [CrossInboxMatrixCell]

    public init(
        id: String = UUID().uuidString,
        criterion: String,
        criterionOriginal: String = "",
        cells: [CrossInboxMatrixCell]
    ) {
        self.id = id
        self.criterion = criterion
        self.criterionOriginal = criterionOriginal
        self.cells = cells
    }

    public func cell(for columnId: String) -> CrossInboxMatrixCell? {
        cells.first { $0.columnId == columnId }
    }
}

/// Full synthesized cross-inbox bilingual comparison matrix report.
public struct CrossInboxMatrixReport: Codable, Equatable, Sendable {
    public let title: String
    public let executiveRecommendation: String
    public let winnerSummary: String
    public let highestRiskSummary: String
    public let openQuestions: [String]
    public let columns: [CrossInboxMatrixColumn]
    public let rows: [CrossInboxMatrixRow]
    public let reasoningTrace: String
    public let isDemo: Bool
    public let targetLanguage: TranslationTargetLanguage
    public let generatedAt: Date

    public init(
        title: String,
        executiveRecommendation: String,
        winnerSummary: String = "",
        highestRiskSummary: String = "",
        openQuestions: [String] = [],
        columns: [CrossInboxMatrixColumn],
        rows: [CrossInboxMatrixRow],
        reasoningTrace: String = "",
        isDemo: Bool = false,
        targetLanguage: TranslationTargetLanguage = .zhHans,
        generatedAt: Date = Date()
    ) {
        self.title = title
        self.executiveRecommendation = executiveRecommendation
        self.winnerSummary = winnerSummary
        self.highestRiskSummary = highestRiskSummary
        self.openQuestions = openQuestions
        self.columns = columns
        self.rows = rows
        self.reasoningTrace = reasoningTrace
        self.isDemo = isDemo
        self.targetLanguage = targetLanguage
        self.generatedAt = generatedAt
    }
}
