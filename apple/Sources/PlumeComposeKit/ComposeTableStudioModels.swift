import Foundation
import PlumeModels

/// Column alignment for Compose Table Studio documents.
public enum ComposeTableAlignment: String, Codable, CaseIterable, Sendable, Identifiable {
    case left
    case center
    case right

    public var id: String { rawValue }

    /// Cycles alignment in standard order: left -> center -> right -> left.
    public var next: ComposeTableAlignment {
        switch self {
        case .left: .center
        case .center: .right
        case .right: .left
        }
    }

    /// GFM Markdown separator cell marker.
    public var markdownDelimiter: String {
        switch self {
        case .left: ":---"
        case .center: ":---:"
        case .right: "---:"
        }
    }

    /// CSS `text-align` value for inline-styled email HTML.
    public var cssTextAlign: String {
        rawValue
    }

    /// SF Symbol name representing this alignment.
    public var sfSymbol: String {
        switch self {
        case .left: "text.alignleft"
        case .center: "text.aligncenter"
        case .right: "text.alignright"
        }
    }
}

/// Input format for parsing spreadsheet or table text into Compose Table Studio.
public enum ComposeTableInputFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case tsv
    case csv
    case markdown

    public var id: String { rawValue }
}

/// Live preview tab in Compose Table Studio.
public enum ComposeTablePreviewMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case rendered
    case markdown
    case html

    public var id: String { rawValue }
}

/// Built-in starter templates for Compose Table Studio.
public enum ComposeTableTemplate: String, Codable, CaseIterable, Sendable, Identifiable {
    case projectStatus
    case budgetPricing
    case meetingAgenda
    case schedule

    public var id: String { rawValue }
}

/// Computed per-column totals for optional totals footer row rendering.
public struct ComposeTableTotalsSummary: Equatable, Sendable {
    public let columnTotals: [String?]
    public let hasAnyNumericTotal: Bool

    public init(columnTotals: [String?]) {
        self.columnTotals = columnTotals
        self.hasAnyNumericTotal = columnTotals.contains { $0 != nil }
    }
}

/// Editable structured table document backing Compose Table Studio.
public struct ComposeTableDocument: Equatable, Codable, Sendable {
    public var headers: [String]
    public var rows: [[String]]
    public var alignments: [ComposeTableAlignment]
    public var includeHeaderRow: Bool
    public var showTotalsRow: Bool

    public static let empty = ComposeTableDocument(
        headers: [],
        rows: [],
        alignments: [],
        includeHeaderRow: true,
        showTotalsRow: false
    )

    public init(
        headers: [String],
        rows: [[String]],
        alignments: [ComposeTableAlignment]? = nil,
        includeHeaderRow: Bool = true,
        showTotalsRow: Bool = false
    ) {
        let maxRowCols = rows.map(\.count).max() ?? 0
        let colCount = max(headers.count, maxRowCols, alignments?.count ?? 0)
        if colCount == 0 {
            self.headers = []
            self.rows = []
            self.alignments = []
        } else {
            var normHeaders = Array(headers.prefix(colCount))
            while normHeaders.count < colCount {
                normHeaders.append("")
            }
            self.headers = normHeaders

            self.rows = rows.map { row in
                var padded = Array(row.prefix(colCount))
                while padded.count < colCount {
                    padded.append("")
                }
                return padded
            }

            var normAlignments = Array((alignments ?? []).prefix(colCount))
            while normAlignments.count < colCount {
                normAlignments.append(.left)
            }
            self.alignments = normAlignments
        }
        self.includeHeaderRow = includeHeaderRow
        self.showTotalsRow = showTotalsRow
    }

    public var columnCount: Int { headers.count }
    public var rowCount: Int { rows.count }
    public var isEmpty: Bool { headers.isEmpty && rows.isEmpty }

    /// Returns a normalized rectangular copy where every row and alignment array matches `columnCount`.
    public func normalized() -> ComposeTableDocument {
        ComposeTableDocument(
            headers: headers,
            rows: rows,
            alignments: alignments,
            includeHeaderRow: includeHeaderRow,
            showTotalsRow: showTotalsRow
        )
    }
}
