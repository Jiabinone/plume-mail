import Foundation
import PlumeModels

/// Pure, deterministic engine for parsing spreadsheets (TSV, RFC 4180 CSV, GFM Markdown),
/// editing/sorting/aggregating table documents, and rendering safe GFM Markdown & inline HTML.
public enum ComposeTableStudioEngine {
    private static let placeholderTokens: Set<String> = ["-", "—", "–", "n/a", "na", "null", "none"]

    // MARK: - Format Detection & Parsing

    /// Automatically detects whether pasted text is TSV, RFC 4180 CSV, or GFM pipe-Markdown.
    public static func detectFormat(_ raw: String) -> ComposeTableInputFormat {
        let normalized = normalizeNewlines(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return .tsv }

        let lines = normalized
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return .tsv }

        // Check for GFM pipe-Markdown first: either a valid separator line or >=2 pipe-framed lines without tabs.
        let hasSeparatorLine = lines.contains(where: isMarkdownSeparatorLine)
        let pipeFramedLines = lines.filter { $0.hasPrefix("|") && $0.hasSuffix("|") && $0.count >= 3 }
        if hasSeparatorLine || (pipeFramedLines.count >= 2 && !normalized.contains("\t")) {
            return .markdown
        }

        // Spreadsheet clipboards (Excel, Numbers, Google Sheets) always emit tab-separated values.
        if lines.contains(where: { $0.contains("\t") }) {
            return .tsv
        }

        // Check for comma-separated values (including quoted multiline CSV).
        if normalized.contains(",") || (lines.first?.hasPrefix("\"") == true) {
            return .csv
        }

        return .tsv
    }

    /// Parses raw TSV, RFC 4180 CSV, or GFM pipe-Markdown into a normalized rectangular `ComposeTableDocument`.
    public static func parse(
        _ raw: String,
        format: ComposeTableInputFormat = .auto
    ) -> ComposeTableDocument {
        let resolvedFormat = (format == .auto) ? detectFormat(raw) : format
        switch resolvedFormat {
        case .auto, .tsv:
            return parseTSV(raw)
        case .csv:
            return parseCSV(raw)
        case .markdown:
            return parseMarkdown(raw)
        }
    }

    private static func parseTSV(_ raw: String) -> ComposeTableDocument {
        let normalized = normalizeNewlines(raw)
        let trimmedOuter = trimTrailingEmptyLines(normalized)
        guard !trimmedOuter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }

        let rows = parseDelimitedGrid(trimmedOuter, delimiter: "\t")
        guard let firstRow = rows.first else { return .empty }
        let dataRows = Array(rows.dropFirst())
        return ComposeTableDocument(headers: firstRow, rows: dataRows)
    }

    private static func parseCSV(_ raw: String) -> ComposeTableDocument {
        let normalized = normalizeNewlines(raw)
        let trimmedOuter = trimTrailingEmptyLines(normalized)
        guard !trimmedOuter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }

        let rows = parseDelimitedGrid(trimmedOuter, delimiter: ",")
        guard let firstRow = rows.first else { return .empty }
        let dataRows = Array(rows.dropFirst())
        return ComposeTableDocument(headers: firstRow, rows: dataRows)
    }

    /// RFC 4180-compliant state-machine parser supporting quoted fields, `""` escapes,
    /// embedded delimiters, and embedded `\n` newlines inside quotes.
    private static func parseDelimitedGrid(_ input: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var atFieldStart = true

        let chars = Array(input)
        var i = 0
        while i < chars.count {
            let ch = chars[i]

            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                        i += 1
                        continue
                    }
                } else {
                    currentField.append(ch)
                    i += 1
                    continue
                }
            }

            if atFieldStart && ch == "\"" {
                inQuotes = true
                atFieldStart = false
                i += 1
                continue
            }

            if ch == delimiter {
                currentRow.append(currentField.trimmingCharacters(in: .whitespaces))
                currentField = ""
                atFieldStart = true
                i += 1
                continue
            }

            if ch == "\n" {
                currentRow.append(currentField.trimmingCharacters(in: .whitespaces))
                rows.append(currentRow)
                currentRow = []
                currentField = ""
                atFieldStart = true
                i += 1
                continue
            }

            currentField.append(ch)
            atFieldStart = false
            i += 1
        }

        if !atFieldStart || !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField.trimmingCharacters(in: .whitespaces))
            rows.append(currentRow)
        }

        return rows
    }

    private static func parseMarkdown(_ raw: String) -> ComposeTableDocument {
        let lines = normalizeNewlines(raw)
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.contains("|") }

        guard !lines.isEmpty else { return .empty }

        if let sepIndex = lines.firstIndex(where: isMarkdownSeparatorLine) {
            let alignments = splitMarkdownRow(lines[sepIndex]).map(parseMarkdownAlignment)
            let headers: [String]
            if sepIndex > 0 {
                headers = splitMarkdownRow(lines[sepIndex - 1])
            } else {
                headers = Array(repeating: "", count: alignments.count)
            }
            let dataRows = lines.dropFirst(sepIndex + 1).map(splitMarkdownRow)
            return ComposeTableDocument(
                headers: headers,
                rows: dataRows,
                alignments: alignments
            )
        }

        let parsedRows = lines.map(splitMarkdownRow)
        guard let first = parsedRows.first else { return .empty }
        return ComposeTableDocument(headers: first, rows: Array(parsedRows.dropFirst()))
    }

    private static func isMarkdownSeparatorLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") || trimmed.contains("-") else { return false }
        let cells = splitMarkdownRow(trimmed)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let s = cell.trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty else { return false }
            let core = s.drop(while: { $0 == ":" }).reversed().drop(while: { $0 == ":" })
            return !core.isEmpty && core.allSatisfy { $0 == "-" }
        }
    }

    private static func parseMarkdownAlignment(_ cell: String) -> ComposeTableAlignment {
        let s = cell.trimmingCharacters(in: .whitespaces)
        let startsColon = s.hasPrefix(":")
        let endsColon = s.hasSuffix(":")
        if startsColon && endsColon { return .center }
        if endsColon { return .right }
        return .left
    }

    private static func splitMarkdownRow(_ line: String) -> [String] {
        var working = line.trimmingCharacters(in: .whitespaces)
        if working.hasPrefix("|") {
            working.removeFirst()
        }
        if working.hasSuffix("|") && !hasUnescapedTrailingBackslash(working.dropLast()) {
            working.removeLast()
        }

        var cells: [String] = []
        var current = ""
        let chars = Array(working)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\\" && i + 1 < chars.count && chars[i + 1] == "|" {
                current.append("|")
                i += 2
                continue
            }
            if ch == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
                i += 1
                continue
            }
            current.append(ch)
            i += 1
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func hasUnescapedTrailingBackslash(_ sub: Substring) -> Bool {
        var count = 0
        for ch in sub.reversed() {
            if ch == "\\" { count += 1 } else { break }
        }
        return count % 2 == 1
    }

    // MARK: - Alignment, Sorting & Totals

    /// Automatically sets `.right` alignment for columns whose non-empty cells are all numeric
    /// (numbers, currencies, or percentages). Non-numeric columns keep their existing alignment.
    public static func autoAlignNumericColumns(_ doc: ComposeTableDocument) -> ComposeTableDocument {
        var updated = doc.normalized()
        guard updated.columnCount > 0 else { return updated }

        let sampleRows = updated.includeHeaderRow ? updated.rows : ([updated.headers] + updated.rows)
        for col in 0..<updated.columnCount {
            let nonEmptyValues = sampleRows.compactMap { row -> String? in
                guard col < row.count else { return nil }
                let trimmed = row[col].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !placeholderTokens.contains(trimmed.lowercased()) else { return nil }
                return trimmed
            }
            guard !nonEmptyValues.isEmpty else { continue }
            if nonEmptyValues.allSatisfy({ parseNumericValue($0) != nil }) {
                updated.alignments[col] = .right
            }
        }
        return updated
    }

    /// Sorts table rows by `col` using numeric-aware comparison, keeping blank/placeholder cells at the bottom.
    public static func sortRows(
        _ doc: ComposeTableDocument,
        byColumn col: Int,
        ascending: Bool
    ) -> ComposeTableDocument {
        var updated = doc.normalized()
        guard col >= 0 && col < updated.columnCount else { return updated }

        let sortPredicate: ([String], [String]) -> Bool = { lhs, rhs in
            let lRaw = col < lhs.count ? lhs[col].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let rRaw = col < rhs.count ? rhs[col].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let lEmpty = lRaw.isEmpty || placeholderTokens.contains(lRaw.lowercased())
            let rEmpty = rRaw.isEmpty || placeholderTokens.contains(rRaw.lowercased())
            if lEmpty != rEmpty { return !lEmpty }
            if lEmpty && rEmpty { return false }

            if let lNum = parseNumericValue(lRaw)?.value,
               let rNum = parseNumericValue(rRaw)?.value,
               lNum != rNum {
                return ascending ? (lNum < rNum) : (lNum > rNum)
            }

            let cmp = lRaw.localizedStandardCompare(rRaw)
            if cmp == .orderedSame { return false }
            return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }

        if updated.includeHeaderRow {
            updated.rows = updated.rows.sorted(by: sortPredicate)
        } else {
            let allRows = ([updated.headers] + updated.rows).sorted(by: sortPredicate)
            if let first = allRows.first {
                updated.headers = first
                updated.rows = Array(allRows.dropFirst())
            }
        }
        return updated
    }

    /// Computes formatted column sums for numeric/currency columns.
    /// Returns `nil` for text columns, percentage columns, or columns mixing distinct currency symbols.
    public static func computeColumnTotals(_ doc: ComposeTableDocument) -> [String?] {
        let norm = doc.normalized()
        guard norm.columnCount > 0 else { return [] }

        let dataRows = norm.includeHeaderRow ? norm.rows : ([norm.headers] + norm.rows)
        return (0..<norm.columnCount).map { col in
            var values: [Double] = []
            var currencies: Set<String> = []
            var hasPercent = false
            var anyDecimals = false

            for row in dataRows where col < row.count {
                let raw = row[col].trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty || placeholderTokens.contains(raw.lowercased()) {
                    continue
                }
                guard let parsed = parseNumericValue(raw) else {
                    return nil
                }
                if parsed.isPercent {
                    hasPercent = true
                }
                if let sym = parsed.currencySymbol {
                    currencies.insert(sym)
                }
                if parsed.decimalPlaces > 0 {
                    anyDecimals = true
                }
                values.append(parsed.value)
            }

            guard !values.isEmpty, !hasPercent, currencies.count <= 1 else {
                return nil
            }

            let sum = values.reduce(0, +)
            let uniformCurrency = currencies.first
            return formatNumericTotal(
                sum,
                currencySymbol: uniformCurrency,
                preferDecimals: anyDecimals || abs(sum.rounded() - sum) >= 1e-6
            )
        }
    }

    /// Returns a `ComposeTableTotalsSummary` wrapping `computeColumnTotals(_:)`.
    public static func totalsSummary(_ doc: ComposeTableDocument) -> ComposeTableTotalsSummary {
        ComposeTableTotalsSummary(columnTotals: computeColumnTotals(doc))
    }

    // MARK: - Rendering (GFM Markdown & XSS-Safe Inline HTML)

    /// Renders the document as GFM pipe-Markdown, escaping `|` inside cells and honoring alignments.
    public static func renderMarkdown(
        _ doc: ComposeTableDocument,
        totalsLabel: String = "Total"
    ) -> String {
        let norm = doc.normalized()
        guard norm.columnCount > 0 else { return "" }

        var lines: [String] = []
        if norm.includeHeaderRow {
            lines.append(formatMarkdownRow(norm.headers))
        } else {
            lines.append(formatMarkdownRow(Array(repeating: "", count: norm.columnCount)))
        }

        let separatorCells = norm.alignments.map(\.markdownDelimiter)
        lines.append("| " + separatorCells.joined(separator: " | ") + " |")

        if !norm.includeHeaderRow && norm.headers.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            lines.append(formatMarkdownRow(norm.headers))
        }

        for row in norm.rows {
            lines.append(formatMarkdownRow(row))
        }

        if norm.showTotalsRow, let footerRow = buildTotalsFooterRow(for: norm, totalsLabel: totalsLabel) {
            lines.append(formatMarkdownRow(footerRow))
        }

        return lines.joined(separator: "\n")
    }

    /// Renders the document as email-safe inline-styled HTML with strict entity escaping (`& < > " '`).
    public static func renderInlineHtml(
        _ doc: ComposeTableDocument,
        isDarkPreview: Bool = false,
        totalsLabel: String = "Total"
    ) -> String {
        let norm = doc.normalized()
        guard norm.columnCount > 0 else { return "" }

        let borderColor = isDarkPreview ? "#2A303C" : "#D6D3CB"
        let headerBg = isDarkPreview ? "#1C212B" : "#F3F1EC"
        let bodyBg = isDarkPreview ? "#15171C" : "#FFFFFF"
        let stripeBg = isDarkPreview ? "#181C24" : "#FAF9F6"
        let footerBg = isDarkPreview ? "#1B222D" : "#F6F5F0"
        let textColor = isDarkPreview ? "#EDF1F7" : "#1D1E22"
        let mutedTextColor = isDarkPreview ? "#B4BDCB" : "#565B66"

        var html = "<table cellpadding=\"0\" cellspacing=\"0\" style=\"border-collapse:collapse;width:100%;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;font-size:13px;line-height:1.45;color:\(textColor);background-color:\(bodyBg);border:1px solid \(borderColor);\">"

        if norm.includeHeaderRow {
            html += "<thead><tr>"
            for (idx, cell) in norm.headers.enumerated() {
                let align = norm.alignments[idx].cssTextAlign
                let escaped = escapeHtmlText(cell)
                html += "<th style=\"padding:8px 12px;text-align:\(align);font-weight:600;background-color:\(headerBg);color:\(textColor);border:1px solid \(borderColor);\">\(escaped)</th>"
            }
            html += "</tr></thead>"
        }

        var bodyRows: [[String]] = []
        if !norm.includeHeaderRow && norm.headers.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            bodyRows.append(norm.headers)
        }
        bodyRows.append(contentsOf: norm.rows)

        if !bodyRows.isEmpty {
            html += "<tbody>"
            for (rowIdx, row) in bodyRows.enumerated() {
                let rowBg = rowIdx % 2 == 1 ? stripeBg : bodyBg
                html += "<tr>"
                for (colIdx, cell) in row.enumerated() {
                    let align = norm.alignments[colIdx].cssTextAlign
                    let escaped = escapeHtmlText(cell)
                    html += "<td style=\"padding:8px 12px;text-align:\(align);background-color:\(rowBg);color:\(textColor);border:1px solid \(borderColor);\">\(escaped)</td>"
                }
                html += "</tr>"
            }
            html += "</tbody>"
        }

        if norm.showTotalsRow, let footerRow = buildTotalsFooterRow(for: norm, totalsLabel: totalsLabel) {
            html += "<tfoot><tr>"
            for (colIdx, cell) in footerRow.enumerated() {
                let align = norm.alignments[colIdx].cssTextAlign
                let escaped = escapeHtmlText(cell)
                let color = cell.isEmpty ? mutedTextColor : textColor
                html += "<td style=\"padding:8px 12px;text-align:\(align);font-weight:600;background-color:\(footerBg);color:\(color);border-top:2px solid \(borderColor);border-right:1px solid \(borderColor);border-bottom:1px solid \(borderColor);border-left:1px solid \(borderColor);\">\(escaped)</td>"
            }
            html += "</tr></tfoot>"
        }

        html += "</table>"
        return html
    }

    /// Escapes HTML metacharacters (`&`, `<`, `>`, `"`, `'`) and converts newlines to `<br>`.
    public static func escapeHtmlText(_ raw: String) -> String {
        var escaped = raw
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
        escaped = normalizeNewlines(escaped)
            .replacingOccurrences(of: "\n", with: "<br>")
        return escaped
    }

    /// Inserts generated table Markdown into an existing compose body with clean blank-line separation
    /// while keeping any trailing RFC 3676 signature block intact.
    public static func insertTableMarkdown(
        _ tableMarkdown: String,
        into body: String,
        signature: String? = nil
    ) -> String {
        let trimmedTable = tableMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTable.isEmpty else { return body }

        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: signature)
        var editable = split.editableBody
        while editable.hasSuffix("\n") {
            editable.removeLast()
        }

        let updatedEditable: String
        if editable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updatedEditable = trimmedTable
        } else {
            updatedEditable = editable + "\n\n" + trimmedTable
        }

        return ComposeSignatureHelper.rejoin(
            editableBody: updatedEditable,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
    }

    // MARK: - Starter Templates & Demo Fixtures

    /// Returns one of the 4 localized starter templates.
    public static func template(_ kind: ComposeTableTemplate, localeCode: String) -> ComposeTableDocument {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch kind {
        case .projectStatus:
            if isZh {
                return ComposeTableDocument(
                    headers: ["里程碑", "负责人", "状态", "截止日期"],
                    rows: [
                        ["API 契约冻结", "林嘉彬", "已完成", "2026-04-12"],
                        ["桌面端表格工坊", "Alex Chen", "进行中", "2026-04-18"],
                        ["全量回归验收", "QA 小组", "待开始", "2026-04-24"],
                    ],
                    alignments: [.left, .left, .center, .right]
                )
            }
            return ComposeTableDocument(
                headers: ["Milestone", "Owner", "Status", "Target Date"],
                rows: [
                    ["API Contract Freeze", "Jiabin", "Done", "2026-04-12"],
                    ["Compose Table Studio", "Alex Chen", "In Progress", "2026-04-18"],
                    ["Release QA Sign-off", "QA Team", "Planned", "2026-04-24"],
                ],
                alignments: [.left, .left, .center, .right]
            )

        case .budgetPricing:
            if isZh {
                return ComposeTableDocument(
                    headers: ["费用项", "数量", "单价", "小计"],
                    rows: [
                        ["企业邮箱授权", "25", "¥120.00", "¥3,000.00"],
                        ["安全归档存储", "2", "¥450.00", "¥900.00"],
                        ["专属部署支持", "1", "¥1,500.00", "¥1,500.00"],
                    ],
                    alignments: [.left, .right, .right, .right],
                    showTotalsRow: true
                )
            }
            return ComposeTableDocument(
                headers: ["Line Item", "Qty", "Unit Price", "Subtotal"],
                rows: [
                    ["Team Mail Seats", "25", "$18.00", "$450.00"],
                    ["Compliance Archive", "2", "$120.00", "$240.00"],
                    ["Onboarding Support", "1", "$350.00", "$350.00"],
                ],
                alignments: [.left, .right, .right, .right],
                showTotalsRow: true
            )

        case .meetingAgenda:
            if isZh {
                return ComposeTableDocument(
                    headers: ["时段", "议题", "主讲人", "时长（分钟）"],
                    rows: [
                        ["10:00", "发布目标与风险回顾", "Alex", "15"],
                        ["10:15", "性能基准与内存数据", "Sam", "20"],
                        ["10:35", "上线排期与值班分工", "Maya", "15"],
                    ],
                    alignments: [.center, .left, .left, .right]
                )
            }
            return ComposeTableDocument(
                headers: ["Time", "Topic", "Lead", "Minutes"],
                rows: [
                    ["10:00 AM", "Release Goals & Risks", "Alex", "15"],
                    ["10:15 AM", "Performance & Memory", "Sam", "20"],
                    ["10:35 AM", "Launch Schedule & On-Call", "Maya", "15"],
                ],
                alignments: [.center, .left, .left, .right]
            )

        case .schedule:
            if isZh {
                return ComposeTableDocument(
                    headers: ["日期", "阶段", "负责人", "地点 / 频道"],
                    rows: [
                        ["周一", "设计走查", "设计团队", "Atelier 会议室"],
                        ["周三", "灰度发布", "基础设施组", "#release-ops"],
                        ["周五", "客户复盘", "产品与客服", "Zoom 线上"],
                    ],
                    alignments: [.center, .left, .left, .left]
                )
            }
            return ComposeTableDocument(
                headers: ["Day", "Session", "Owner", "Location"],
                rows: [
                    ["Mon", "Design Critique", "Design Team", "Atelier Room"],
                    ["Wed", "Canary Rollout", "Infra Ops", "#release-ops"],
                    ["Fri", "Customer Retro", "Product & CS", "Zoom Room B"],
                ],
                alignments: [.center, .left, .left, .left]
            )
        }
    }

    /// Realistic spreadsheet TSV sample for `--demo` mode.
    public static func demoPasteSample(localeCode: String) -> String {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return [
                "区域\t活跃客户\t增长率\t季度营收",
                "华东区\t420\t14.5%\t¥128,400.00",
                "华南区\t310\t9.2%\t¥86,250.00",
                "海外团队\t185\t18.0%\t¥64,800.00",
            ].joined(separator: "\n")
        }
        return [
            "Region\tActive Teams\tGrowth\tQuarterly ARR",
            "North America\t420\t14.5%\t$128,400.00",
            "Europe\t310\t9.2%\t$86,250.00",
            "APAC\t185\t18.0%\t$64,800.00",
        ].joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private struct ParsedNumber {
        let value: Double
        let currencySymbol: String?
        let isPercent: Bool
        let decimalPlaces: Int
    }

    private static func parseNumericValue(_ raw: String) -> ParsedNumber? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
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
        let prefixes: [(String, String)] = [
            ("US$", "$"), ("HK$", "HK$"), ("CA$", "CA$"), ("AU$", "AU$"),
            ("USD", "$"), ("CNY", "¥"), ("RMB", "¥"), ("EUR", "€"), ("GBP", "£"),
            ("$", "$"), ("¥", "¥"), ("￥", "¥"), ("€", "€"), ("£", "£"),
        ]
        for (prefix, sym) in prefixes where text.uppercased().hasPrefix(prefix.uppercased()) {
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

        let clean = text.replacingOccurrences(of: ",", with: "")
        guard !clean.isEmpty,
              clean.allSatisfy({ ($0 >= "0" && $0 <= "9") || $0 == "." }),
              clean.contains(where: { $0 >= "0" && $0 <= "9" }),
              clean.filter({ $0 == "." }).count <= 1,
              let parsed = Double(clean),
              parsed.isFinite else {
            return nil
        }

        let decimalPlaces: Int
        if let dotIdx = clean.firstIndex(of: ".") {
            decimalPlaces = clean.distance(from: clean.index(after: dotIdx), to: clean.endIndex)
        } else {
            decimalPlaces = 0
        }

        return ParsedNumber(
            value: isNegative ? -parsed : parsed,
            currencySymbol: currencySymbol,
            isPercent: isPercent,
            decimalPlaces: decimalPlaces
        )
    }

    private static func formatNumericTotal(
        _ value: Double,
        currencySymbol: String?,
        preferDecimals: Bool
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = preferDecimals ? 2 : 0
        formatter.maximumFractionDigits = preferDecimals ? 2 : 0
        let formattedNumber = formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
        guard let sym = currencySymbol else {
            return formattedNumber
        }
        if value < 0 && formattedNumber.hasPrefix("-") {
            return "-\(sym)\(formattedNumber.dropFirst())"
        }
        return "\(sym)\(formattedNumber)"
    }

    private static func buildTotalsFooterRow(
        for doc: ComposeTableDocument,
        totalsLabel: String
    ) -> [String]? {
        let totals = computeColumnTotals(doc)
        guard totals.contains(where: { $0 != nil }) else { return nil }
        var row = totals.map { $0 ?? "" }
        if let firstLabelCol = totals.firstIndex(where: { $0 == nil }) {
            row[firstLabelCol] = totalsLabel
        }
        return row
    }

    private static func formatMarkdownRow(_ cells: [String]) -> String {
        let escaped = cells.map { cell in
            normalizeNewlines(cell)
                .replacingOccurrences(of: "\n", with: "<br>")
                .replacingOccurrences(of: "|", with: "\\|")
        }
        return "| " + escaped.joined(separator: " | ") + " |"
    }

    private static func normalizeNewlines(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func trimTrailingEmptyLines(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeFirst()
        }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }
}
