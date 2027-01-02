import Foundation
import PlumeModels

/// Source format from which an email table was extracted.
public enum EmailTableSourceKind: String, Equatable, Hashable, Sendable {
    case html
    case markdown
}

/// Inferred semantic type for a table column.
public enum EmailTableColumnType: String, Equatable, Hashable, Sendable {
    case text, number, currency, percent, date

    public var isNumeric: Bool {
        self == .number || self == .currency || self == .percent
    }
}

/// Summary statistics computed across numeric values in a column.
public struct EmailTableNumericStats: Equatable, Hashable, Sendable {
    public let count: Int
    public let sum: Double
    public let average: Double
    public let min: Double
    public let max: Double
    public let currencySymbol: String?
    public let isPercent: Bool

    public init(
        count: Int, sum: Double, average: Double, min: Double, max: Double,
        currencySymbol: String? = nil, isPercent: Bool = false
    ) {
        self.count = count
        self.sum = sum
        self.average = average
        self.min = min
        self.max = max
        self.currencySymbol = currencySymbol
        self.isPercent = isPercent
    }
}

/// Metadata for a single column inside an extracted email table.
public struct EmailTableColumn: Identifiable, Equatable, Hashable, Sendable {
    public let id: Int
    public let index: Int
    public let header: String
    public let inferredType: EmailTableColumnType

    public init(index: Int, header: String, inferredType: EmailTableColumnType) {
        self.id = index
        self.index = index
        self.header = header
        self.inferredType = inferredType
    }
}

/// Sort state for table rows inside the Table Extractor studio.
public enum EmailTableSortOrder: Equatable, Hashable, Sendable {
    case none
    case ascending(column: Int)
    case descending(column: Int)
}

/// Stable indexed row projection preserving the exact 0-based `sourceIndex`
/// in `ExtractedEmailTable.rows`, even when filtering, sorting, or rendering duplicate rows.
public struct EmailTableIndexedRow: Identifiable, Equatable, Hashable, Sendable {
    public var id: Int { sourceIndex }
    public let sourceIndex: Int
    public let cells: [String]

    public init(sourceIndex: Int, cells: [String]) {
        self.sourceIndex = sourceIndex
        self.cells = cells
    }
}

/// Normalized, rectangular table extracted from an HTML or Markdown email body.
public struct ExtractedEmailTable: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let index: Int
    public let title: String?
    public let sourceKind: EmailTableSourceKind
    public let headers: [String]
    public let rows: [[String]]
    public let columns: [EmailTableColumn]

    public var rowCount: Int { rows.count }
    public var columnCount: Int { headers.count }

    public var indexedRows: [EmailTableIndexedRow] {
        rows.enumerated().map { EmailTableIndexedRow(sourceIndex: $0.offset, cells: $0.element) }
    }

    public func filteredAndSortedIndexedRows(
        searchQuery: String,
        sortOrder: EmailTableSortOrder
    ) -> [EmailTableIndexedRow] {
        EmailTableExtractor.filterAndSortIndexedRows(in: self, query: searchQuery, order: sortOrder)
    }

    public init(
        id: String, index: Int, title: String? = nil, sourceKind: EmailTableSourceKind,
        headers: [String], rows: [[String]], columns: [EmailTableColumn]? = nil
    ) {
        self.id = id
        self.index = index
        self.title = title
        self.sourceKind = sourceKind
        self.headers = headers
        self.rows = rows
        self.columns = columns ?? EmailTableExtractor.inferColumns(headers: headers, rows: rows)
    }
}

/// Pure-Swift, zero-dependency extractor for HTML `<table>` and Markdown pipe tables,
/// with layout-table filtering, `colspan`/`rowspan` expansion, column type inference,
/// numeric summary statistics, row filtering, and numeric-aware sorting.
public enum EmailTableExtractor: Sendable {
    public static let maxColumns: Int = 64
    public static let maxRows: Int = 500
    public static let maxTables: Int = 20

    private static let ignoredBlockRegex = try! NSRegularExpression(
        pattern: #"<!--[\s\S]*?-->|<style\b[^>]*>[\s\S]*?</style>|<script\b[^>]*>[\s\S]*?</script>|<noscript\b[^>]*>[\s\S]*?</noscript>"#,
        options: [.caseInsensitive]
    )
    private static let whitespaceRegex = try! NSRegularExpression(pattern: #"\s+"#)
    private static let numericEntityRegex = try! NSRegularExpression(pattern: #"&#(?:x([0-9a-fA-F]+)|([0-9]+));"#)
    private static let markdownSeparatorRegex = try! NSRegularExpression(
        pattern: #"^\s*\|?\s*:?-{2,}:?\s*(?:\|\s*:?-{2,}:?\s*)+\|?\s*$"#
    )
    private static let isoDateRegex = try! NSRegularExpression(
        pattern: #"^(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{4}年\d{1,2}月\d{1,2}日|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},?\s+\d{4})$"#,
        options: [.caseInsensitive]
    )

    private static let placeholderTokens: Set<String> = ["-", "--", "—", "–", "n/a", "na", "null", "none", "tbd"]

    private static let namedEntities: [String: String] = [
        "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
        "&nbsp;": " ", "&mdash;": "—", "&ndash;": "–", "&hellip;": "…", "&lsquo;": "‘", "&rsquo;": "’",
        "&ldquo;": "“", "&rdquo;": "”", "&middot;": "·", "&copy;": "©", "&reg;": "®", "&trade;": "™",
        "&yen;": "¥", "&euro;": "€", "&pound;": "£", "&times;": "×", "&minus;": "-", "&plus;": "+", "&percnt;": "%",
    ]

    // MARK: - Public Extraction Seam

    /// Extracts valid data tables from sanitized HTML and/or plain-text Markdown bodies.
    public static func extract(sanitizedHtml: String?, bodyText: String?) -> [ExtractedEmailTable] {
        var collected: [ExtractedEmailTable] = []
        var seenFingerprints = Set<String>()

        if let html = sanitizedHtml, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            for candidate in extractHtmlTables(from: html) where collected.count < maxTables {
                let idx = collected.count
                let table = ExtractedEmailTable(
                    id: "table-\(idx)", index: idx, title: candidate.title,
                    sourceKind: .html, headers: candidate.headers, rows: candidate.rows
                )
                collected.append(table)
                seenFingerprints.insert(fingerprint(headers: table.headers, rows: table.rows))
            }
        }

        if let text = bodyText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           collected.count < maxTables {
            for candidate in extractMarkdownTables(from: text) where collected.count < maxTables {
                let fp = fingerprint(headers: candidate.headers, rows: candidate.rows)
                if seenFingerprints.contains(fp) { continue }
                let idx = collected.count
                let table = ExtractedEmailTable(
                    id: "table-\(idx)", index: idx, title: candidate.title,
                    sourceKind: .markdown, headers: candidate.headers, rows: candidate.rows
                )
                collected.append(table)
                seenFingerprints.insert(fp)
            }
        }

        return collected
    }

    // MARK: - Filtering, Sorting & Statistics

    /// Filters table rows case-insensitively across all cells.
    public static func filterRows(in table: ExtractedEmailTable, query: String) -> [[String]] {
        filterIndexedRows(in: table, query: query).map(\.cells)
    }

    /// Filters table rows while preserving each row's exact 0-based `sourceIndex`.
    public static func filterIndexedRows(in table: ExtractedEmailTable, query: String) -> [EmailTableIndexedRow] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return table.indexedRows }
        return table.indexedRows.filter { row in row.cells.contains { $0.lowercased().contains(trimmed) } }
    }

    /// Sorts indexed rows using numeric-aware comparison with deterministic `sourceIndex` tie-breaking.
    public static func sortIndexedRows(
        _ rows: [EmailTableIndexedRow], in table: ExtractedEmailTable, order: EmailTableSortOrder
    ) -> [EmailTableIndexedRow] {
        let columnIndex: Int
        let ascending: Bool
        switch order {
        case .none: return rows
        case .ascending(let col): columnIndex = col; ascending = true
        case .descending(let col): columnIndex = col; ascending = false
        }
        guard columnIndex >= 0 && columnIndex < table.columnCount else { return rows }

        return rows.sorted { lhs, rhs in
            let leftRaw = columnIndex < lhs.cells.count ? lhs.cells[columnIndex] : ""
            let rightRaw = columnIndex < rhs.cells.count ? rhs.cells[columnIndex] : ""
            let leftEmpty = isBlankOrPlaceholder(leftRaw)
            let rightEmpty = isBlankOrPlaceholder(rightRaw)
            if leftEmpty != rightEmpty { return !leftEmpty }
            if leftEmpty && rightEmpty { return lhs.sourceIndex < rhs.sourceIndex }

            if let lNum = parseNumericValue(leftRaw)?.value,
               let rNum = parseNumericValue(rightRaw)?.value,
               lNum != rNum {
                return ascending ? (lNum < rNum) : (lNum > rNum)
            }
            let cmp = leftRaw.localizedStandardCompare(rightRaw)
            if cmp == .orderedSame { return lhs.sourceIndex < rhs.sourceIndex }
            return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }
    }

    /// Filters and sorts table rows while retaining exact 0-based `sourceIndex` identities.
    public static func filterAndSortIndexedRows(
        in table: ExtractedEmailTable, query: String, order: EmailTableSortOrder
    ) -> [EmailTableIndexedRow] {
        let filtered = filterIndexedRows(in: table, query: query)
        return sortIndexedRows(filtered, in: table, order: order)
    }

    /// Sorts rows using numeric-aware comparison when both cells parse as numbers,
    /// falling back to localized standard string comparison.
    public static func sortRows(
        _ rows: [[String]], in table: ExtractedEmailTable, order: EmailTableSortOrder
    ) -> [[String]] {
        let columnIndex: Int
        let ascending: Bool
        switch order {
        case .none: return rows
        case .ascending(let col): columnIndex = col; ascending = true
        case .descending(let col): columnIndex = col; ascending = false
        }
        guard columnIndex >= 0 && columnIndex < table.columnCount else { return rows }

        return rows.sorted { lhs, rhs in
            let leftRaw = columnIndex < lhs.count ? lhs[columnIndex] : ""
            let rightRaw = columnIndex < rhs.count ? rhs[columnIndex] : ""
            let leftEmpty = isBlankOrPlaceholder(leftRaw)
            let rightEmpty = isBlankOrPlaceholder(rightRaw)
            if leftEmpty != rightEmpty { return !leftEmpty }
            if leftEmpty && rightEmpty { return false }

            if let lNum = parseNumericValue(leftRaw)?.value,
               let rNum = parseNumericValue(rightRaw)?.value,
               lNum != rNum {
                return ascending ? (lNum < rNum) : (lNum > rNum)
            }
            let cmp = leftRaw.localizedStandardCompare(rightRaw)
            if cmp == .orderedSame { return false }
            return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }
    }

    /// Computes summary statistics for a single column over the supplied rows (or all table rows).
    public static func numericStats(
        for table: ExtractedEmailTable, rows: [[String]]? = nil, columnIndex: Int
    ) -> EmailTableNumericStats? {
        guard columnIndex >= 0 && columnIndex < table.columns.count else { return nil }
        let column = table.columns[columnIndex]
        guard column.inferredType.isNumeric else { return nil }

        let targetRows = rows ?? table.rows
        var values: [Double] = []
        var detectedCurrency: String? = nil
        var hasPercent = column.inferredType == .percent

        for row in targetRows where columnIndex < row.count {
            guard let parsed = parseNumericValue(row[columnIndex]) else { continue }
            values.append(parsed.value)
            if detectedCurrency == nil, let sym = parsed.currencySymbol { detectedCurrency = sym }
            if parsed.type == .percent { hasPercent = true }
        }

        guard !values.isEmpty else { return nil }
        let sum = values.reduce(0, +)
        return EmailTableNumericStats(
            count: values.count, sum: sum, average: sum / Double(values.count),
            min: values.min() ?? 0, max: values.max() ?? 0,
            currencySymbol: detectedCurrency, isPercent: hasPercent && detectedCurrency == nil
        )
    }

    /// Computes summary statistics for every numeric column in the table.
    public static func allNumericStats(
        for table: ExtractedEmailTable, rows: [[String]]? = nil
    ) -> [(column: EmailTableColumn, stats: EmailTableNumericStats)] {
        table.columns.compactMap { col in
            numericStats(for: table, rows: rows, columnIndex: col.index).map { (col, $0) }
        }
    }

    // MARK: - Column Type Inference & Numeric Parsing

    public struct ParsedNumericValue: Equatable, Sendable {
        public let value: Double
        public let type: EmailTableColumnType
        public let currencySymbol: String?
    }

    /// Parses numbers, currencies (`$1,240.50`, `¥500`, `€99.00`, `£42`), and percentages (`12.5%`, `-3.1%`).
    public static func parseNumericValue(_ raw: String) -> ParsedNumericValue? {
        var text = collapseWhitespace(raw)
        guard !text.isEmpty, !placeholderTokens.contains(text.lowercased()) else { return nil }

        var isNegative = false
        if text.hasPrefix("(") && text.hasSuffix(")") && text.count >= 3 {
            isNegative = true
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        if text.hasPrefix("-") {
            isNegative.toggle()
            text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        } else if text.hasPrefix("+") {
            text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        var currencySymbol: String? = nil
        let currencyPrefixes: [(String, String)] = [
            ("US$", "$"), ("HK$", "HK$"), ("CA$", "CA$"), ("AU$", "AU$"),
            ("USD", "$"), ("CNY", "¥"), ("RMB", "¥"), ("EUR", "€"), ("GBP", "£"),
            ("$", "$"), ("¥", "¥"), ("￥", "¥"), ("€", "€"), ("£", "£"),
        ]
        for (prefix, sym) in currencyPrefixes where text.uppercased().hasPrefix(prefix.uppercased()) {
            currencySymbol = sym
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            break
        }

        if text.hasPrefix("-") {
            isNegative.toggle()
            text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        } else if text.hasPrefix("+") {
            text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        }

        var isPercent = false
        if currencySymbol == nil && text.hasSuffix("%") {
            isPercent = true
            text = String(text.dropLast()).trimmingCharacters(in: .whitespaces)
        }
        if currencySymbol == nil {
            let suffixes: [(String, String)] = [("USD", "$"), ("CNY", "¥"), ("RMB", "¥"), ("EUR", "€"), ("GBP", "£"), ("元", "¥")]
            for (suffix, sym) in suffixes where text.uppercased().hasSuffix(suffix.uppercased()) {
                currencySymbol = sym
                text = String(text.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        let cleanNum = text.replacingOccurrences(of: ",", with: "")
        guard !cleanNum.isEmpty,
              cleanNum.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." }),
              cleanNum.contains(where: { $0 >= "0" && $0 <= "9" }),
              cleanNum.filter({ $0 == "." }).count <= 1,
              let parsed = Double(cleanNum), parsed.isFinite else {
            return nil
        }

        let signedValue = isNegative ? -parsed : parsed
        let kind: EmailTableColumnType = currencySymbol != nil ? .currency : (isPercent ? .percent : .number)
        return ParsedNumericValue(value: signedValue, type: kind, currencySymbol: currencySymbol)
    }

    public static func inferColumns(headers: [String], rows: [[String]]) -> [EmailTableColumn] {
        headers.enumerated().map { colIdx, header in
            EmailTableColumn(index: colIdx, header: header, inferredType: inferColumnType(columnIndex: colIdx, rows: rows))
        }
    }

    private static func inferColumnType(columnIndex: Int, rows: [[String]]) -> EmailTableColumnType {
        var meaningfulCount = 0, numericCount = 0, currencyCount = 0, percentCount = 0, dateCount = 0

        for row in rows where columnIndex < row.count {
            let cell = collapseWhitespace(row[columnIndex])
            if isBlankOrPlaceholder(cell) { continue }
            meaningfulCount += 1

            if let parsed = parseNumericValue(cell) {
                numericCount += 1
                if parsed.type == .currency { currencyCount += 1 }
                else if parsed.type == .percent { percentCount += 1 }
            } else if isLikelyDate(cell) {
                dateCount += 1
            }
        }

        guard meaningfulCount > 0 else { return .text }
        if numericCount > 0 && Double(numericCount) / Double(meaningfulCount) >= 0.75 {
            if currencyCount > 0 { return .currency }
            if percentCount > 0 { return .percent }
            return .number
        }
        if dateCount > 0 && Double(dateCount) / Double(meaningfulCount) >= 0.75 {
            return .date
        }
        return .text
    }

    private static func isLikelyDate(_ text: String) -> Bool {
        isoDateRegex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
    }

    private static func isBlankOrPlaceholder(_ text: String) -> Bool {
        let trimmed = collapseWhitespace(text)
        return trimmed.isEmpty || placeholderTokens.contains(trimmed.lowercased())
    }

    // MARK: - HTML Table Parsing

    private struct TableCandidate {
        let title: String?
        let headers: [String]
        let rows: [[String]]
    }

    private struct ParsedHtmlCell {
        let isHeader: Bool
        let colspan: Int
        let rowspan: Int
        var rawText: String = ""
    }

    private struct ParsedHtmlRow {
        var inThead: Bool = false
        var cells: [ParsedHtmlCell] = []
    }

    private struct ActiveHtmlTable {
        let isRejectedAttribute: Bool
        var caption: String = ""
        var inCaption: Bool = false
        var inThead: Bool = false
        var directLeafTextCells: Int = 0
        var rows: [ParsedHtmlRow] = []
        var currentRow: ParsedHtmlRow? = nil
        var currentCell: ParsedHtmlCell? = nil

        mutating func finalizeCurrentCell() {
            guard var cell = currentCell else { return }
            currentCell = nil
            let cleaned = EmailTableExtractor.collapseWhitespace(EmailTableExtractor.decodeHtmlEntities(cell.rawText))
            cell.rawText = cleaned
            if !cleaned.isEmpty { directLeafTextCells += 1 }
            currentRow?.cells.append(cell)
        }

        mutating func finalizeCurrentRow() {
            finalizeCurrentCell()
            guard let row = currentRow else { return }
            currentRow = nil
            if !row.cells.isEmpty { rows.append(row) }
        }
    }

    private static func extractHtmlTables(from html: String) -> [TableCandidate] {
        let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let cleanedHtml = ignoredBlockRegex.stringByReplacingMatches(in: html, range: fullRange, withTemplate: " ")

        var stack: [ActiveHtmlTable] = []
        var completed: [TableCandidate] = []
        var idx = cleanedHtml.startIndex

        while idx < cleanedHtml.endIndex {
            guard let ltIdx = cleanedHtml[idx...].firstIndex(of: "<") else {
                appendTextToTop(&stack, text: String(cleanedHtml[idx...]))
                break
            }
            if ltIdx > idx { appendTextToTop(&stack, text: String(cleanedHtml[idx..<ltIdx])) }

            let nextAfterLt = cleanedHtml.index(after: ltIdx)
            guard nextAfterLt < cleanedHtml.endIndex else { break }
            let nextChar = cleanedHtml[nextAfterLt]
            let isTagStart = nextChar == "/" || (nextChar.isASCII && nextChar.isLetter)
            guard isTagStart, let gtIdx = cleanedHtml[nextAfterLt...].firstIndex(of: ">") else {
                appendTextToTop(&stack, text: "<")
                idx = nextAfterLt
                continue
            }

            let tagBody = String(cleanedHtml[nextAfterLt..<gtIdx])
            idx = cleanedHtml.index(after: gtIdx)
            let isClosing = tagBody.hasPrefix("/")
            let trimmedTag = (isClosing ? String(tagBody.dropFirst()) : tagBody).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedTag.isEmpty else { continue }

            let nameEnd = trimmedTag.firstIndex(where: { $0.isWhitespace || $0 == "/" }) ?? trimmedTag.endIndex
            let tagName = String(trimmedTag[..<nameEnd]).lowercased()
            let attrs = nameEnd < trimmedTag.endIndex ? String(trimmedTag[nameEnd...]) : ""

            if !isClosing && tagName == "table" {
                let role = attributeValue("role", in: attrs)?.lowercased()
                let ariaHidden = attributeValue("aria-hidden", in: attrs)?.lowercased()
                stack.append(ActiveHtmlTable(isRejectedAttribute: role == "presentation" || role == "none" || ariaHidden == "true"))
                continue
            }
            if isClosing && tagName == "table" {
                if var tableState = stack.popLast() {
                    tableState.finalizeCurrentRow()
                    if let candidate = buildHtmlTableCandidate(from: tableState) { completed.append(candidate) }
                }
                continue
            }

            guard !stack.isEmpty else { continue }
            let top = stack.count - 1
            switch (isClosing, tagName) {
            case (false, "caption"): stack[top].inCaption = true
            case (true, "caption"): stack[top].inCaption = false
            case (false, "thead"):
                stack[top].finalizeCurrentRow()
                stack[top].inThead = true
            case (true, "thead"):
                stack[top].finalizeCurrentRow()
                stack[top].inThead = false
            case (false, "tbody"), (false, "tfoot"):
                stack[top].finalizeCurrentRow()
                stack[top].inThead = false
            case (true, "tfoot"): stack[top].finalizeCurrentRow()
            case (false, "tr"):
                stack[top].finalizeCurrentRow()
                stack[top].currentRow = ParsedHtmlRow(inThead: stack[top].inThead)
            case (true, "tr"): stack[top].finalizeCurrentRow()
            case (false, "td"), (false, "th"):
                if stack[top].currentRow == nil {
                    stack[top].currentRow = ParsedHtmlRow(inThead: stack[top].inThead)
                }
                stack[top].finalizeCurrentCell()
                stack[top].currentCell = ParsedHtmlCell(
                    isHeader: tagName == "th" || stack[top].inThead,
                    colspan: clampedSpanAttribute("colspan", in: attrs, max: maxColumns),
                    rowspan: clampedSpanAttribute("rowspan", in: attrs, max: maxRows)
                )
            case (true, "td"), (true, "th"): stack[top].finalizeCurrentCell()
            case (_, "br"), (true, "p"), (true, "div"), (true, "li"), (true, "h1"), (true, "h2"), (true, "h3"), (true, "h4"):
                appendTextToTop(&stack, text: " ")
            default: break
            }
        }
        return completed
    }

    private static func appendTextToTop(_ stack: inout [ActiveHtmlTable], text: String) {
        guard !stack.isEmpty else { return }
        let top = stack.count - 1
        if stack[top].inCaption { stack[top].caption.append(text) }
        else if stack[top].currentCell != nil { stack[top].currentCell?.rawText.append(text) }
    }

    private static func buildHtmlTableCandidate(from state: ActiveHtmlTable) -> TableCandidate? {
        guard !state.isRejectedAttribute, state.directLeafTextCells >= 2, state.rows.count >= 2 else { return nil }

        let sourceRows = Array(state.rows.prefix(maxRows))
        var grid: [[String?]] = []
        grid.reserveCapacity(sourceRows.count)
        var rowIsThead = Array(repeating: false, count: sourceRows.count)

        for (rowIndex, parsedRow) in sourceRows.enumerated() {
            while grid.count <= rowIndex { grid.append([]) }
            rowIsThead[rowIndex] = parsedRow.inThead
            // Clamp rowspan to the contiguous thead group so malformed large rowspans cannot spill into tbody.
            let groupEnd = parsedRow.inThead
                ? (sourceRows[rowIndex...].firstIndex(where: { !$0.inThead }) ?? sourceRows.count)
                : sourceRows.count
            var colIndex = 0
            for cell in parsedRow.cells {
                while colIndex < maxColumns && colIndex < grid[rowIndex].count && grid[rowIndex][colIndex] != nil {
                    colIndex += 1
                }
                if colIndex >= maxColumns { break }
                let cSpan = min(cell.colspan, maxColumns - colIndex)
                let rSpan = min(cell.rowspan, max(1, groupEnd - rowIndex))

                for r in rowIndex..<(rowIndex + rSpan) {
                    while grid.count <= r { grid.append([]) }
                    if grid[r].count < colIndex + cSpan {
                        grid[r].append(contentsOf: repeatElement(nil, count: (colIndex + cSpan) - grid[r].count))
                    }
                    for c in colIndex..<(colIndex + cSpan) where grid[r][c] == nil {
                        grid[r][c] = cell.rawText
                    }
                }
                colIndex += cSpan
            }
        }

        let colCount = min(grid.map(\.count).max() ?? 0, maxColumns)
        guard colCount >= 2 else { return nil }

        var normalizedRows: [[String]] = []
        var normalizedIsThead: [Bool] = []
        normalizedRows.reserveCapacity(grid.count)
        normalizedIsThead.reserveCapacity(grid.count)

        for (rowIndex, row) in grid.enumerated() {
            let values = (0..<colCount).map { $0 < row.count ? (row[$0] ?? "") : "" }
            if values.contains(where: { !$0.isEmpty }) {
                normalizedRows.append(values)
                normalizedIsThead.append(rowIndex < rowIsThead.count ? rowIsThead[rowIndex] : false)
            }
        }
        guard normalizedRows.count >= 2 else { return nil }

        var effectiveColCount = colCount
        while effectiveColCount > 2 && normalizedRows.allSatisfy({ $0[effectiveColCount - 1].isEmpty }) {
            effectiveColCount -= 1
        }
        if effectiveColCount < colCount {
            normalizedRows = normalizedRows.map { Array($0.prefix(effectiveColCount)) }
        }
        guard (0..<effectiveColCount).filter({ c in normalizedRows.contains { !$0[c].isEmpty } }).count >= 2 else {
            return nil
        }

        let leadingTheadCount = normalizedIsThead.prefix(while: { $0 }).count
        let headers: [String]
        let dataRows: [[String]]
        if leadingTheadCount >= 2 && leadingTheadCount < normalizedRows.count {
            headers = mergeTheadHeaders(
                rows: normalizedRows,
                headerRowCount: leadingTheadCount,
                columnCount: effectiveColCount
            )
            dataRows = Array(normalizedRows.dropFirst(leadingTheadCount).prefix(maxRows))
        } else {
            headers = normalizedRows[0]
            dataRows = Array(normalizedRows.dropFirst().prefix(maxRows))
        }
        guard !dataRows.isEmpty else { return nil }

        let captionText = collapseWhitespace(decodeHtmlEntities(state.caption))
        return TableCandidate(title: captionText.isEmpty ? nil : captionText, headers: headers, rows: dataRows)
    }

    private static func mergeTheadHeaders(rows: [[String]], headerRowCount: Int, columnCount: Int) -> [String] {
        (0..<columnCount).map { colIndex in
            var segments: [String] = []
            for rowIndex in 0..<headerRowCount {
                let label = collapseWhitespace(rows[rowIndex][colIndex])
                guard !label.isEmpty else { continue }
                if segments.last != label {
                    segments.append(label)
                }
            }
            return segments.joined(separator: " / ")
        }
    }

    private static func attributeValue(_ name: String, in attributes: String) -> String? {
        let pattern = "(?:^|\\s)\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'=<>`]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: attributes, range: NSRange(attributes.startIndex..<attributes.endIndex, in: attributes)) else {
            return nil
        }
        for group in 1...3 {
            if let r = Range(match.range(at: group), in: attributes) { return String(attributes[r]) }
        }
        return nil
    }

    private static func clampedSpanAttribute(_ name: String, in attributes: String, max: Int) -> Int {
        guard let raw = attributeValue(name, in: attributes),
              let parsed = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)), parsed >= 1 else {
            return 1
        }
        return min(parsed, max)
    }

    // MARK: - Markdown Pipe Table Parsing

    private static func extractMarkdownTables(from bodyText: String) -> [TableCandidate] {
        let lines = bodyText.components(separatedBy: .newlines)
        var candidates: [TableCandidate] = []
        var i = 0
        var inCodeFence = false

        while i < lines.count {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inCodeFence.toggle(); i += 1; continue
            }
            if !inCodeFence, i + 1 < lines.count, trimmed.contains("|"), isMarkdownSeparatorLine(lines[i + 1]) {
                let headerCells = splitMarkdownPipeRow(trimmed)
                let sepCells = splitMarkdownPipeRow(lines[i + 1])
                if headerCells.count >= 2 && sepCells.count >= 2 {
                    let colCount = min(max(headerCells.count, sepCells.count), maxColumns)
                    let headers = normalizeMarkdownRow(headerCells, colCount: colCount)
                    var rows: [[String]] = []
                    var j = i + 2
                    while j < lines.count && rows.count < maxRows {
                        let rowTrimmed = lines[j].trimmingCharacters(in: .whitespaces)
                        if rowTrimmed.isEmpty || !rowTrimmed.contains("|") || rowTrimmed.hasPrefix("```") || rowTrimmed.hasPrefix("~~~") {
                            break
                        }
                        let rowCells = normalizeMarkdownRow(splitMarkdownPipeRow(rowTrimmed), colCount: colCount)
                        if rowCells.contains(where: { !$0.isEmpty }) { rows.append(rowCells) }
                        j += 1
                    }
                    if !rows.isEmpty {
                        candidates.append(TableCandidate(title: nil, headers: headers, rows: rows))
                        i = j
                        continue
                    }
                }
            }
            i += 1
        }
        return candidates
    }

    private static func isMarkdownSeparatorLine(_ line: String) -> Bool {
        markdownSeparatorRegex.firstMatch(in: line, range: NSRange(line.startIndex..<line.endIndex, in: line)) != nil
    }

    private static func splitMarkdownPipeRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") && !trimmed.hasSuffix("\\|") { trimmed.removeLast() }

        var cells: [String] = []
        var current = ""
        var escaped = false
        for ch in trimmed {
            if escaped {
                current.append(ch == "|" ? "|" : "\\\(ch)")
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                cells.append(collapseWhitespace(current))
                current = ""
            } else {
                current.append(ch)
            }
        }
        if escaped { current.append("\\") }
        cells.append(collapseWhitespace(current))
        return cells
    }

    private static func normalizeMarkdownRow(_ cells: [String], colCount: Int) -> [String] {
        if cells.count == colCount { return cells }
        if cells.count > colCount { return Array(cells.prefix(colCount)) }
        return cells + repeatElement("", count: colCount - cells.count)
    }

    // MARK: - Text & Entity Helpers

    private static func fingerprint(headers: [String], rows: [[String]]) -> String {
        let h = headers.map { $0.lowercased() }.joined(separator: "\u{1F}")
        let r0 = (rows.first ?? []).map { $0.lowercased() }.joined(separator: "\u{1F}")
        return "\(h)\u{1E}\(rows.count)\u{1E}\(r0)"
    }

    private static func collapseWhitespace(_ text: String) -> String {
        whitespaceRegex
            .stringByReplacingMatches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text), withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func decodeHtmlEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = text
        for (entity, replacement) in namedEntities where result.contains(entity) {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        let matches = numericEntityRegex.matches(in: result, range: NSRange(result.startIndex..<result.endIndex, in: result))
        for match in matches.reversed() {
            guard let fullRange = Range(match.range, in: result) else { continue }
            var scalarValue: UInt32? = nil
            if let hexRange = Range(match.range(at: 1), in: result) { scalarValue = UInt32(result[hexRange], radix: 16) }
            else if let decRange = Range(match.range(at: 2), in: result) { scalarValue = UInt32(result[decRange], radix: 10) }
            if let value = scalarValue, let scalar = Unicode.Scalar(value) {
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return result
    }
}
