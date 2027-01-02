import Foundation

/// Supported output languages for CSV/TSV AI Data Analyst insights and header translation.
public enum CsvAiLanguageOption: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case zhCN = "zh-CN"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case de = "de"
    case fr = "fr"
    case es = "es"

    public var id: String { rawValue }

    public var nativeTitle: String {
        switch self {
        case .zhCN: "简体中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .de: "Deutsch"
        case .fr: "Français"
        case .es: "Español"
        }
    }

    public var promptDescription: String {
        switch self {
        case .zhCN: "Simplified Chinese (简体中文)"
        case .en: "English"
        case .ja: "Japanese (日本語)"
        case .ko: "Korean (한국어)"
        case .de: "German (Deutsch)"
        case .fr: "French (Français)"
        case .es: "Spanish (Español)"
        }
    }

    public func localizedDisplayName(localeCode: String) -> String {
        let isZh = CsvAiAnalystL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        switch self {
        case .zhCN: return isZh ? "简体中文" : "Simplified Chinese"
        case .en: return isZh ? "英文 (English)" : "English"
        case .ja: return isZh ? "日文 (日本語)" : "Japanese"
        case .ko: return isZh ? "韩文 (한국어)" : "Korean"
        case .de: return isZh ? "德文 (Deutsch)" : "German"
        case .fr: return isZh ? "法文 (Français)" : "French"
        case .es: return isZh ? "西班牙文 (Español)" : "Spanish"
        }
    }

    public static func from(code: String) -> CsvAiLanguageOption {
        let norm = code
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if norm.hasPrefix("zh") { return .zhCN }
        if norm.hasPrefix("ja") { return .ja }
        if norm.hasPrefix("ko") { return .ko }
        if norm.hasPrefix("de") { return .de }
        if norm.hasPrefix("fr") { return .fr }
        if norm.hasPrefix("es") { return .es }
        return .en
    }

    public static func defaultFor(settingsTarget: String, localeCode: String) -> CsvAiLanguageOption {
        let trimmed = settingsTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return from(code: trimmed)
        }
        return from(code: localeCode)
    }
}

/// Severity level for an AI-detected anomaly or data-quality flag inside a CSV/TSV dataset.
public enum CsvAiAnomalySeverity: String, Codable, Sendable, CaseIterable, Comparable, Hashable {
    case info
    case caution
    case high

    private var rank: Int {
        switch self {
        case .info: 0
        case .caution: 1
        case .high: 2
        }
    }

    public static func < (lhs: CsvAiAnomalySeverity, rhs: CsvAiAnomalySeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    public static func parse(_ raw: String?) -> CsvAiAnomalySeverity {
        let norm = (raw ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch norm {
        case "high", "high_risk", "critical", "error", "severe", "danger":
            return .high
        case "caution", "warn", "warning", "medium":
            return .caution
        default:
            return .info
        }
    }
}

/// Structured executive insight item extracted from the CSV/TSV dataset.
public struct CsvAiInsightItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public var title: String
    public var metric: String
    public var detail: String

    public init(
        id: String = UUID().uuidString,
        title: String,
        metric: String,
        detail: String
    ) {
        self.id = id
        self.title = title
        self.metric = metric
        self.detail = detail
    }
}

/// AI-detected anomaly or data-quality flag, optionally anchored to a 0-based CSV data row index.
public struct CsvAiAnomalyFinding: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public var severity: CsvAiAnomalySeverity
    public var title: String
    public var detail: String
    /// 0-based index into `CsvExplorationReport.rows`, or `nil` for dataset-wide flags.
    public var rowIndex: Int?

    public init(
        id: String = UUID().uuidString,
        severity: CsvAiAnomalySeverity,
        title: String,
        detail: String,
        rowIndex: Int? = nil
    ) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
        self.rowIndex = rowIndex
    }
}

/// Side-by-side bilingual translation metadata for a single CSV/TSV column header.
public struct CsvAiHeaderTranslation: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: Int { columnIndex }
    public let columnIndex: Int
    public let originalHeader: String
    public let translatedHeader: String
    public let inferredType: CsvColumnType

    public init(
        columnIndex: Int,
        originalHeader: String,
        translatedHeader: String,
        inferredType: CsvColumnType
    ) {
        self.columnIndex = columnIndex
        self.originalHeader = originalHeader
        self.translatedHeader = translatedHeader
        self.inferredType = inferredType
    }
}

/// Full AI executive analysis report for a parsed CSV/TSV attachment.
public struct CsvAiBriefReport: Codable, Sendable, Equatable, Hashable {
    public var summary: String
    public var insights: [CsvAiInsightItem]
    public var anomalies: [CsvAiAnomalyFinding]
    public var nextActions: [String]
    public var outputLanguage: String
    public var isDemoFallback: Bool
    public var generatedAt: Date

    public init(
        summary: String,
        insights: [CsvAiInsightItem] = [],
        anomalies: [CsvAiAnomalyFinding] = [],
        nextActions: [String] = [],
        outputLanguage: String,
        isDemoFallback: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.summary = summary
        self.insights = insights
        self.anomalies = anomalies
        self.nextActions = nextActions
        self.outputLanguage = outputLanguage
        self.isDemoFallback = isDemoFallback
        self.generatedAt = generatedAt
    }
}

/// Single user question & grounded AI response turn in "Ask this CSV".
public struct CsvAiQaTurn: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let question: String
    public let answer: String
    /// 0-based row indices into `CsvExplorationReport.rows`.
    public let citedRows: [Int]
    public let calculationNote: String?
    public let isDemoFallback: Bool
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        question: String,
        answer: String,
        citedRows: [Int] = [],
        calculationNote: String? = nil,
        isDemoFallback: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        self.citedRows = citedRows
        self.calculationNote = calculationNote
        self.isDemoFallback = isDemoFallback
        self.createdAt = createdAt
    }
}

/// Cache envelope for persisting bilingual header translations in SQLite KV cache.
public struct CsvAiHeaderTranslationCachePayload: Codable, Sendable, Equatable {
    public let language: String
    public let translations: [CsvAiHeaderTranslation]
    public let isDemoFallback: Bool
    public let generatedAt: Date

    public init(
        language: String,
        translations: [CsvAiHeaderTranslation],
        isDemoFallback: Bool,
        generatedAt: Date = Date()
    ) {
        self.language = language
        self.translations = translations
        self.isDemoFallback = isDemoFallback
        self.generatedAt = generatedAt
    }
}
