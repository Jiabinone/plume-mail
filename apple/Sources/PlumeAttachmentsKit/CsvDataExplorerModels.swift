import Foundation

/// Supported delimiters for CSV/TSV auto-detection and manual override.
public enum CsvDelimiter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case comma
    case tab
    case semicolon

    public var id: String { rawValue }

    public var character: Character {
        switch self {
        case .comma: ","
        case .tab: "\t"
        case .semicolon: ";"
        }
    }

    public var scalarString: String {
        String(character)
    }

    public var displaySymbol: String {
        switch self {
        case .comma: ","
        case .tab: "\\t"
        case .semicolon: ";"
        }
    }
}

/// Delimiter selection mode exposed in the explorer toolbar.
public enum CsvDelimiterMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case auto
    case comma
    case tab
    case semicolon

    public var id: String { rawValue }

    public var overrideDelimiter: CsvDelimiter? {
        switch self {
        case .auto: nil
        case .comma: .comma
        case .tab: .tab
        case .semicolon: .semicolon
        }
    }
}

/// Dominant inferred semantic type for a CSV/TSV column.
public enum CsvColumnType: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case number
    case currency
    case date
    case email
    case url
    case boolean
    case text

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .number: "number"
        case .currency: "dollarsign.circle"
        case .date: "calendar"
        case .email: "envelope"
        case .url: "link"
        case .boolean: "checkmark.square"
        case .text: "textformat"
        }
    }
}

/// Security severity for individual formula findings and the overall report verdict.
public enum CsvRiskSeverity: String, Codable, Sendable, CaseIterable, Comparable {
    case safe
    case caution
    case highRisk = "high_risk"

    /// Semantic alias for finding-level warnings.
    public static var warning: CsvRiskSeverity { .caution }

    private var rank: Int {
        switch self {
        case .safe: 0
        case .caution: 1
        case .highRisk: 2
        }
    }

    public static func < (lhs: CsvRiskSeverity, rhs: CsvRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// Specific OWASP spreadsheet formula-injection trigger reason.
public enum CsvFormulaReason: String, Codable, Sendable, CaseIterable, Hashable {
    case ddeOrCommandPayload = "dde_command"
    case externalHyperlinkOrImport = "external_link_import"
    case leadingEqualsFormula = "leading_equals"
    case leadingOperatorExpression = "leading_operator"
    case leadingAtFunction = "leading_at"
    case leadingControlTabOrCr = "leading_control"
}

/// Coordinate-addressed formula-injection finding inside a parsed CSV/TSV sheet.
public struct CsvFormulaFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    /// `-1` for the header row (A1 row 1), or `0...` for parsed data rows (A1 row `rowIndex + 2`).
    public let rowIndex: Int
    public let columnIndex: Int
    public let columnHeader: String
    public let cellRef: String
    public let severity: CsvRiskSeverity
    public let reason: CsvFormulaReason
    public let previewSnippet: String
    public let neutralizedPreview: String

    public init(
        rowIndex: Int,
        columnIndex: Int,
        columnHeader: String,
        cellRef: String,
        severity: CsvRiskSeverity,
        reason: CsvFormulaReason,
        previewSnippet: String,
        neutralizedPreview: String
    ) {
        self.id = "\(rowIndex):\(columnIndex)"
        self.rowIndex = rowIndex
        self.columnIndex = columnIndex
        self.columnHeader = columnHeader
        self.cellRef = cellRef
        self.severity = severity
        self.reason = reason
        self.previewSnippet = previewSnippet
        self.neutralizedPreview = neutralizedPreview
    }
}

/// Statistical and schema profile for a single CSV/TSV column.
public struct CsvColumnProfile: Identifiable, Codable, Sendable, Equatable {
    public var id: Int { columnIndex }
    public let columnIndex: Int
    public let header: String
    public let inferredType: CsvColumnType
    public let nonEmptyCount: Int
    public let emptyCount: Int
    public let uniqueCount: Int
    public let flaggedCount: Int
    public let sampleValues: [String]
    public let minNumeric: Double?
    public let maxNumeric: Double?
    public let sumNumeric: Double?
    public let avgNumeric: Double?
    public let currencySymbol: String?

    public init(
        columnIndex: Int,
        header: String,
        inferredType: CsvColumnType,
        nonEmptyCount: Int,
        emptyCount: Int,
        uniqueCount: Int,
        flaggedCount: Int,
        sampleValues: [String],
        minNumeric: Double? = nil,
        maxNumeric: Double? = nil,
        sumNumeric: Double? = nil,
        avgNumeric: Double? = nil,
        currencySymbol: String? = nil
    ) {
        self.columnIndex = columnIndex
        self.header = header
        self.inferredType = inferredType
        self.nonEmptyCount = nonEmptyCount
        self.emptyCount = emptyCount
        self.uniqueCount = uniqueCount
        self.flaggedCount = flaggedCount
        self.sampleValues = sampleValues
        self.minNumeric = minNumeric
        self.maxNumeric = maxNumeric
        self.sumNumeric = sumNumeric
        self.avgNumeric = avgNumeric
        self.currencySymbol = currencySymbol
    }
}

/// Full parsed dataset, column profiles, and OWASP formula audit report.
public struct CsvExplorationReport: Codable, Sendable, Equatable {
    public let filename: String
    public let byteSize: Int
    public let delimiter: CsvDelimiter
    public let encodingName: String
    public let hadUtf8Bom: Bool
    public let usedFallbackEncoding: Bool
    public let headers: [String]
    public let rows: [[String]]
    public let columnCount: Int
    public let rowCount: Int
    public let isTruncated: Bool
    public let isDemoSample: Bool
    public let overallSeverity: CsvRiskSeverity
    public let findings: [CsvFormulaFinding]
    public let columnProfiles: [CsvColumnProfile]

    public init(
        filename: String,
        byteSize: Int,
        delimiter: CsvDelimiter,
        encodingName: String,
        hadUtf8Bom: Bool,
        usedFallbackEncoding: Bool,
        headers: [String],
        rows: [[String]],
        columnCount: Int,
        isTruncated: Bool,
        isDemoSample: Bool = false,
        overallSeverity: CsvRiskSeverity,
        findings: [CsvFormulaFinding],
        columnProfiles: [CsvColumnProfile]
    ) {
        self.filename = filename
        self.byteSize = byteSize
        self.delimiter = delimiter
        self.encodingName = encodingName
        self.hadUtf8Bom = hadUtf8Bom
        self.usedFallbackEncoding = usedFallbackEncoding
        self.headers = headers
        self.rows = rows
        self.columnCount = columnCount
        self.rowCount = rows.count
        self.isTruncated = isTruncated
        self.isDemoSample = isDemoSample
        self.overallSeverity = overallSeverity
        self.findings = findings
        self.columnProfiles = columnProfiles
    }
}

/// Segmented workspace tabs inside `CsvDataExplorerSheetView`.
public enum CsvExplorerTab: String, CaseIterable, Identifiable, Sendable {
    case dataGrid = "data_grid"
    case columnProfile = "column_profile"
    case formulaAudit = "formula_audit"
    case aiAnalyst = "ai_analyst"

    public var id: String { rawValue }
}

/// Supported export formats in the explorer footer bar.
public enum CsvExportFormat: String, CaseIterable, Identifiable, Sendable {
    case safeCsv = "safe_csv"
    case tsv
    case json
    case markdown

    public var id: String { rawValue }
}

/// Active column sort specification for the Data Grid tab.
public struct CsvSortOrder: Sendable, Equatable {
    public let columnIndex: Int
    public let ascending: Bool

    public init(columnIndex: Int, ascending: Bool) {
        self.columnIndex = columnIndex
        self.ascending = ascending
    }
}
