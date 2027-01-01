import Foundation
import PlumeModels

/// Pure-Swift RFC 4180 CSV/TSV parser, column schema profiler, OWASP formula-injection shield,
/// and sanitized multi-format exporter.
public enum CsvDataExplorerEngine: Sendable {
    public static let maxInputBytes = 16 * 1024 * 1024
    public static let maxPreviewRows = 5_000

    private static let utf8Bom: [UInt8] = [0xEF, 0xBB, 0xBF]
    private static let currencySymbols: Set<Character> = ["$", "€", "£", "¥", "₹", "₩", "₿"]

    // MARK: - Attachment Detection

    public static func isCsvAttachment(filename: String, contentType: String) -> Bool {
        let lowerName = filename.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowerName.hasSuffix(".csv") || lowerName.hasSuffix(".tsv") { return true }
        let mime = contentType
            .split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return mime == "text/csv" || mime == "text/tab-separated-values"
            || mime == "application/csv" || mime == "application/x-csv"
            || mime == "text/x-csv" || mime == "text/comma-separated-values"
    }

    // MARK: - Delimiter Auto-Detection

    public static func detectDelimiter(in text: String) -> CsvDelimiter {
        let sample = String(text.prefix(16_384))
        let candidates = CsvDelimiter.allCases
        var countsPerLine: [CsvDelimiter: [Int]] = [.comma: [], .tab: [], .semicolon: []]
        var current: [CsvDelimiter: Int] = [.comma: 0, .tab: 0, .semicolon: 0]
        var inQuotes = false
        var lineHasContent = false
        var lineCount = 0

        let scalars = Array(sample.unicodeScalars)
        var i = 0
        while i < scalars.count && lineCount < 12 {
            let scalar = scalars[i]
            if scalar == "\"" {
                lineHasContent = true
                if inQuotes, i + 1 < scalars.count, scalars[i + 1] == "\"" { i += 2; continue }
                inQuotes.toggle(); i += 1; continue
            }
            if !inQuotes && (scalar == "\n" || scalar == "\r") {
                if scalar == "\r", i + 1 < scalars.count, scalars[i + 1] == "\n" { i += 1 }
                if lineHasContent {
                    for d in candidates { countsPerLine[d, default: []].append(current[d] ?? 0) }
                    lineCount += 1
                }
                current = [.comma: 0, .tab: 0, .semicolon: 0]
                lineHasContent = false; i += 1; continue
            }
            if !scalar.properties.isWhitespace || scalar == "\t" { lineHasContent = true }
            if !inQuotes {
                if scalar == "," { current[.comma, default: 0] += 1 }
                else if scalar == "\t" { current[.tab, default: 0] += 1 }
                else if scalar == ";" { current[.semicolon, default: 0] += 1 }
            }
            i += 1
        }
        if lineHasContent && lineCount < 12 {
            for d in candidates { countsPerLine[d, default: []].append(current[d] ?? 0) }
        }

        var bestDelimiter: CsvDelimiter = .comma
        var bestScore = -Double.infinity
        for d in candidates {
            let counts = countsPerLine[d] ?? []
            guard let headerCount = counts.first, counts.contains(where: { $0 > 0 }) else { continue }
            let positiveLines = counts.filter { $0 > 0 }.count
            let matchingHeader = headerCount > 0 ? counts.filter { $0 == headerCount }.count : 0
            let mean = Double(counts.reduce(0, +)) / Double(max(1, counts.count))
            let variance = counts.reduce(0.0) { $0 + pow(Double($1) - mean, 2) } / Double(max(1, counts.count))
            let score = (headerCount > 0 ? 1_000.0 : 0.0)
                + Double(matchingHeader) * 150.0 + Double(positiveLines) * 80.0
                + min(mean, 20.0) * 10.0 - variance * 40.0
            if score > bestScore { bestScore = score; bestDelimiter = d }
        }
        return bestDelimiter
    }

    // MARK: - Core Inspection Entrypoint

    public static func inspect(
        data: Data,
        filename: String,
        delimiterOverride: CsvDelimiter? = nil,
        isDemoSample: Bool = false
    ) -> CsvExplorationReport? {
        guard !data.isEmpty, data.count <= maxInputBytes else { return nil }
        let (decodedText, encodingName, hadUtf8Bom, usedFallbackEncoding) = decodeText(from: data)
        guard let text = decodedText, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let resolvedDelimiter: CsvDelimiter
        if let delimiterOverride {
            resolvedDelimiter = delimiterOverride
        } else {
            let detected = detectDelimiter(in: text)
            let isTsvName = filename.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasSuffix(".tsv")
            resolvedDelimiter = (isTsvName && detected == .comma && !text.prefix(4_096).contains(",")) ? .tab : detected
        }

        let parsed = parseRfc4180(text: text, delimiter: resolvedDelimiter.character, maxDataRows: maxPreviewRows)
        guard let rawHeaders = parsed.headers, !rawHeaders.isEmpty else { return nil }

        let columnCount = max(rawHeaders.count, parsed.rows.map(\.count).max() ?? 0)
        guard columnCount > 0 else { return nil }

        var headers = rawHeaders
        if headers.count < columnCount {
            headers.append(contentsOf: (headers.count..<columnCount).map { "Column \($0 + 1)" })
        }
        let rows = parsed.rows.map { padRow($0, to: columnCount) }
        let findings = scanFindings(headers: headers, rows: rows)
        let profiles = buildColumnProfiles(headers: headers, rows: rows, findings: findings)

        return CsvExplorationReport(
            filename: filename,
            byteSize: data.count,
            delimiter: resolvedDelimiter,
            encodingName: encodingName,
            hadUtf8Bom: hadUtf8Bom,
            usedFallbackEncoding: usedFallbackEncoding,
            headers: headers,
            rows: rows,
            columnCount: columnCount,
            isTruncated: parsed.isTruncated,
            isDemoSample: isDemoSample,
            overallSeverity: findings.map(\.severity).max() ?? .safe,
            findings: findings,
            columnProfiles: profiles
        )
    }

    // MARK: - OWASP Formula-Injection Shield

    public static func isPotentialFormulaInjection(_ value: String) -> CsvRiskSeverity? {
        assessFormulaInjection(value)?.0
    }

    public static func neutralizeCell(_ value: String) -> String {
        isPotentialFormulaInjection(value) != nil ? "'" + value : value
    }

    public static func excelColumnName(for index: Int) -> String {
        var idx = max(0, index)
        var letters = ""
        repeat {
            if let scalar = UnicodeScalar(65 + (idx % 26)) { letters = String(scalar) + letters }
            idx = (idx / 26) - 1
        } while idx >= 0
        return letters
    }

    private static func assessFormulaInjection(_ value: String) -> (CsvRiskSeverity, CsvFormulaReason)? {
        guard !value.isEmpty else { return nil }
        if let firstScalar = value.unicodeScalars.first,
           firstScalar == "\t" || firstScalar == "\r" || firstScalar == "\n" {
            let stripped = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if isDdeOrCommandPayload(stripped) || isExternalLinkOrImportPayload(stripped) {
                return (.highRisk, .ddeOrCommandPayload)
            }
            return (.caution, .leadingControlTabOrCr)
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return nil }
        switch first {
        case "=":
            if isDdeOrCommandPayload(trimmed) { return (.highRisk, .ddeOrCommandPayload) }
            if isExternalLinkOrImportPayload(trimmed) { return (.highRisk, .externalHyperlinkOrImport) }
            return (.caution, .leadingEqualsFormula)
        case "@":
            if isDdeOrCommandPayload(trimmed) || isExternalLinkOrImportPayload(trimmed) {
                return (.highRisk, .ddeOrCommandPayload)
            }
            return (.caution, .leadingAtFunction)
        case "+", "-":
            if isLegitimateSignedNumericOrCurrencyLiteral(trimmed) { return nil }
            if isDdeOrCommandPayload(trimmed) { return (.highRisk, .ddeOrCommandPayload) }
            if isExternalLinkOrImportPayload(trimmed) { return (.highRisk, .externalHyperlinkOrImport) }
            return (.caution, .leadingOperatorExpression)
        default:
            return nil
        }
    }

    private static func isLegitimateSignedNumericOrCurrencyLiteral(_ trimmed: String) -> Bool {
        guard let first = trimmed.first, first == "+" || first == "-" else { return false }
        var body = String(trimmed.dropFirst())
        if let sym = body.first, currencySymbols.contains(sym) { body = String(body.dropFirst()) }
        if body.hasSuffix("%") { body = String(body.dropLast()) }
        guard !body.isEmpty else { return false }

        var sawDigit = false
        var sawDot = false
        for ch in body {
            if ch.isASCII && ch.isNumber { sawDigit = true }
            else if ch == "." && !sawDot { sawDot = true }
            else if ch == "," && sawDigit && !sawDot { continue }
            else { return false }
        }
        return sawDigit
    }

    private static func isDdeOrCommandPayload(_ text: String) -> Bool {
        let upper = text.uppercased()
        if upper.contains("|") && (upper.contains("!") || upper.contains("CMD") || upper.contains("EXEC") || upper.contains("CALC") || upper.contains("SH")) {
            return true
        }
        let ddeHeads = ["CMD", "EXEC", "SYSTEM", "SHELL", "MSEXCEL", "POWERSHELL", "SQL.REQUEST", "CALL", "REGISTER", "RTD", "DDE"]
        for fn in ddeHeads {
            if upper.contains("\(fn)|") || upper.contains("\(fn)(")
                || upper.hasPrefix("=\(fn)") || upper.hasPrefix("+\(fn)")
                || upper.hasPrefix("-\(fn)") || upper.hasPrefix("@\(fn)") {
                return true
            }
        }
        return upper.contains("\\\\") || upper.contains("FILE://")
    }

    private static func isExternalLinkOrImportPayload(_ text: String) -> Bool {
        let upper = text.uppercased()
        let exfil = ["HYPERLINK", "IMPORTXML", "IMPORTHTML", "IMPORTRANGE", "IMPORTDATA", "IMPORTFEED", "WEBSERVICE", "FILTERXML"]
        return exfil.contains { upper.contains("\($0)(") } || upper.contains("HTTP://") || upper.contains("HTTPS://")
    }

    // MARK: - Numeric Parsing & Exporters

    public static func parseNumericValue(_ raw: String) -> (value: Double, isCurrency: Bool, currencySymbol: String?)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        var isNegative = false
        if s.hasPrefix("-") { isNegative = true; s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces) }
        else if s.hasPrefix("+") { s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces) }

        var isCurrency = false
        var detectedCurrency: String?
        if let first = s.first, currencySymbols.contains(first) {
            isCurrency = true; detectedCurrency = String(first)
            s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
        } else {
            for code in ["USD", "EUR", "GBP", "CNY", "JPY"] where s.uppercased().hasPrefix(code + " ") {
                isCurrency = true; detectedCurrency = code
                s = String(s.dropFirst(code.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        let cleaned = s.replacingOccurrences(of: ",", with: "")
        var sawDigit = false; var sawDot = false
        for ch in cleaned {
            if ch.isASCII && ch.isNumber { sawDigit = true }
            else if ch == "." && !sawDot { sawDot = true }
            else { return nil }
        }
        guard sawDigit, let magnitude = Double(cleaned), magnitude.isFinite else { return nil }
        return (isNegative ? -magnitude : magnitude, isCurrency, detectedCurrency)
    }

    public static func exportSafeCsv(report: CsvExplorationReport, rows: [[String]]? = nil) -> String {
        let targetRows = rows ?? report.rows
        var lines = [formatDelimitedRow(report.headers.map { neutralizeCell($0) }, delimiter: ",")]
        lines.reserveCapacity(targetRows.count + 1)
        for row in targetRows {
            lines.append(formatDelimitedRow(padRow(row, to: report.columnCount).map { neutralizeCell($0) }, delimiter: ","))
        }
        return lines.joined(separator: "\n")
    }

    public static func exportTsv(report: CsvExplorationReport, rows: [[String]]? = nil) -> String {
        let targetRows = rows ?? report.rows
        var lines = [formatDelimitedRow(report.headers.map { neutralizeCell($0) }, delimiter: "\t")]
        lines.reserveCapacity(targetRows.count + 1)
        for row in targetRows {
            lines.append(formatDelimitedRow(padRow(row, to: report.columnCount).map { neutralizeCell($0) }, delimiter: "\t"))
        }
        return lines.joined(separator: "\n")
    }

    public static func exportJson(report: CsvExplorationReport, rows: [[String]]? = nil) -> String {
        let targetRows = rows ?? report.rows
        let keys = deduplicatedHeaderKeys(report.headers)
        let objects: [[String: String]] = targetRows.map { row in
            let padded = padRow(row, to: report.columnCount)
            var dict: [String: String] = [:]
            for (idx, key) in keys.enumerated() { dict[key] = idx < padded.count ? padded[idx] : "" }
            return dict
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(objects), let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json
    }

    public static func exportMarkdownTable(report: CsvExplorationReport, rows: [[String]]? = nil, maxRows: Int = 100) -> String {
        let targetRows = rows ?? report.rows
        let slice = Array(targetRows.prefix(max(1, maxRows)))
        var lines = [
            "| " + report.headers.map { escapeMarkdownCell($0.isEmpty ? " " : $0) }.joined(separator: " | ") + " |",
            "| " + Array(repeating: "---", count: report.columnCount).joined(separator: " | ") + " |",
        ]
        for row in slice {
            lines.append("| " + padRow(row, to: report.columnCount).map { escapeMarkdownCell($0) }.joined(separator: " | ") + " |")
        }
        if targetRows.count > slice.count {
            lines.append("")
            lines.append("_Showing first \(slice.count) of \(targetRows.count) rows._")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Dataset

    public static func makeDemoCsv() -> Data {
        let csv = """
        Date,Vendor,Category,Contact Email,Invoice URL,Amount,Approved,Notes
        2026-10-02,Cloudflare Enterprise,Infrastructure,billing@cloudflare.example,https://dash.cloudflare.example/inv/8812,$1240.00,true,Annual CDN & WAF renewal
        2026-10-05,Figma Organization,Design Tools,ar@figma.example,https://billing.figma.example/rec/441,$480.50,true,"15 editor seats, Q4 cycle"
        2026-10-08,AWS Marketplace,Cloud Compute,invoices@aws.example,https://console.aws.example/bill/902,-$125.00,true,Credit memo for reserved instance refund
        2026-10-11,Linear Orbit,Engineering Ops,finance@linear.example,https://linear.app/billing/771,$210.00,true,Workspace seat expansion
        2026-10-14,Vendor Portal Note,Consulting,ops@vendor-portal.example,https://portal.vendor.example/tx/19,$890.00,false,=CMD|' /C calc'!A0
        2026-10-17,Postmark Transactional,Email Delivery,billing@postmark.example,https://account.postmark.example/inv/55,-42.50,true,Overcharge adjustment credit
        2026-10-19,Sheet Audit Helper,Analytics,audit@analytics.example,https://analytics.example/rep/301,$315.25,false,@SUM(1+1)
        2026-10-22,Tailscale Team,Zero Trust VPN,ar@tailscale.example,https://login.tailscale.example/bill/604,$180.00,true,
        """
        return Data(csv.utf8)
    }

    // MARK: - Private Parsing & Profiling Helpers

    private static func decodeText(from data: Data) -> (text: String?, encodingName: String, hadBom: Bool, usedFallback: Bool) {
        let hadBom = data.count >= utf8Bom.count && Array(data.prefix(utf8Bom.count)) == utf8Bom
        let payload = hadBom ? data.dropFirst(utf8Bom.count) : data
        if let utf8 = String(data: payload, encoding: .utf8) {
            return (utf8, hadBom ? "UTF-8 (BOM)" : "UTF-8", hadBom, false)
        }
        if let cp1252 = String(data: payload, encoding: .windowsCP1252) {
            return (cp1252, "Windows-1252", false, true)
        }
        if let latin1 = String(data: payload, encoding: .isoLatin1) {
            return (latin1, "ISO-8859-1", false, true)
        }
        return (nil, "Unknown", false, true)
    }

    private static func parseRfc4180(
        text: String, delimiter: Character, maxDataRows: Int
    ) -> (headers: [String]?, rows: [[String]], isTruncated: Bool) {
        var headers: [String]?
        var dataRows: [[String]] = []
        var isTruncated = false
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var fieldStartedWithQuote = false
        var atFieldStart = true

        func commitRow() -> Bool {
            currentRow.append(currentField); currentField = ""
            inQuotes = false; fieldStartedWithQuote = false; atFieldStart = true
            if currentRow.count == 1 && currentRow[0].isEmpty { currentRow = []; return true }
            if headers == nil { headers = currentRow; currentRow = []; return true }
            if dataRows.count < maxDataRows { dataRows.append(currentRow); currentRow = []; return true }
            isTruncated = true; currentRow = []; return false
        }

        let scalars = Array(text.unicodeScalars)
        guard let delimiterScalar = delimiter.unicodeScalars.first else { return (nil, [], false) }
        var i = 0
        while i < scalars.count {
            let sc = scalars[i]
            if inQuotes {
                if sc == "\"" {
                    if i + 1 < scalars.count && scalars[i + 1] == "\"" {
                        currentField.unicodeScalars.append("\""); i += 2
                    } else {
                        inQuotes = false; i += 1
                    }
                } else {
                    currentField.unicodeScalars.append(sc); i += 1
                }
                continue
            }
            if atFieldStart && sc == "\"" {
                inQuotes = true; fieldStartedWithQuote = true; atFieldStart = false; i += 1; continue
            }
            if sc == delimiterScalar {
                currentRow.append(currentField); currentField = ""; fieldStartedWithQuote = false; atFieldStart = true
                i += 1; continue
            }
            if sc == "\r" || sc == "\n" {
                i += (sc == "\r" && i + 1 < scalars.count && scalars[i + 1] == "\n") ? 2 : 1
                if !commitRow() { break }
                continue
            }
            currentField.unicodeScalars.append(sc); atFieldStart = false; i += 1
        }
        if !isTruncated && (!currentField.isEmpty || !currentRow.isEmpty || fieldStartedWithQuote) {
            _ = commitRow()
        }
        return (headers, dataRows, isTruncated)
    }

    private static func scanFindings(headers: [String], rows: [[String]]) -> [CsvFormulaFinding] {
        var findings: [CsvFormulaFinding] = []
        for (colIdx, header) in headers.enumerated() {
            if let (severity, reason) = assessFormulaInjection(header) {
                findings.append(CsvFormulaFinding(
                    rowIndex: -1, columnIndex: colIdx,
                    columnHeader: header.isEmpty ? "Column \(colIdx + 1)" : header,
                    cellRef: "\(excelColumnName(for: colIdx))1",
                    severity: severity, reason: reason,
                    previewSnippet: sanitizeSnippet(header),
                    neutralizedPreview: sanitizeSnippet(neutralizeCell(header))
                ))
            }
        }
        for (rowIdx, row) in rows.enumerated() {
            for colIdx in 0..<headers.count {
                let value = colIdx < row.count ? row[colIdx] : ""
                guard let (severity, reason) = assessFormulaInjection(value) else { continue }
                let header = headers[colIdx].isEmpty ? "Column \(colIdx + 1)" : headers[colIdx]
                findings.append(CsvFormulaFinding(
                    rowIndex: rowIdx, columnIndex: colIdx, columnHeader: header,
                    cellRef: "\(excelColumnName(for: colIdx))\(rowIdx + 2)",
                    severity: severity, reason: reason,
                    previewSnippet: sanitizeSnippet(value),
                    neutralizedPreview: sanitizeSnippet(neutralizeCell(value))
                ))
            }
        }
        return findings
    }

    private static func buildColumnProfiles(
        headers: [String], rows: [[String]], findings: [CsvFormulaFinding]
    ) -> [CsvColumnProfile] {
        let flaggedByCol = Dictionary(grouping: findings.filter { $0.rowIndex >= 0 }, by: \.columnIndex).mapValues(\.count)
        return (0..<headers.count).map { colIdx in
            let header = headers[colIdx].isEmpty ? "Column \(colIdx + 1)" : headers[colIdx]
            var nonEmpty = 0; var empty = 0
            var uniqueSet: Set<String> = []; var samples: [String] = []
            var numericValues: [Double] = []; var currencyCounts: [String: Int] = [:]
            var typeCounts: [CsvColumnType: Int] = [:]

            for row in rows {
                let trimmed = (colIdx < row.count ? row[colIdx] : "").trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty { empty += 1; continue }
                nonEmpty += 1
                if uniqueSet.insert(trimmed).inserted && samples.count < 3 { samples.append(sanitizeSnippet(trimmed, maxLength: 48)) }
                typeCounts[classifyCellType(trimmed), default: 0] += 1
                if let num = parseNumericValue(trimmed) {
                    numericValues.append(num.value)
                    if let sym = num.currencySymbol { currencyCounts[sym, default: 0] += 1 }
                }
            }

            let inferredType = resolveDominantType(typeCounts: typeCounts, nonEmptyCount: nonEmpty)
            let showStats = (inferredType == .number || inferredType == .currency) && !numericValues.isEmpty
            let sumVal = showStats ? numericValues.reduce(0, +) : nil
            return CsvColumnProfile(
                columnIndex: colIdx, header: header, inferredType: inferredType,
                nonEmptyCount: nonEmpty, emptyCount: empty, uniqueCount: uniqueSet.count,
                flaggedCount: flaggedByCol[colIdx] ?? 0, sampleValues: samples,
                minNumeric: showStats ? numericValues.min() : nil,
                maxNumeric: showStats ? numericValues.max() : nil,
                sumNumeric: sumVal,
                avgNumeric: sumVal.map { $0 / Double(numericValues.count) },
                currencySymbol: inferredType == .currency ? currencyCounts.max(by: { $0.value < $1.value })?.key : nil
            )
        }
    }

    private static func classifyCellType(_ value: String) -> CsvColumnType {
        let lower = value.lowercased()
        if lower == "true" || lower == "false" || lower == "yes" || lower == "no" { return .boolean }
        if let parsed = parseNumericValue(value) { return parsed.isCurrency ? .currency : .number }
        if (lower.hasPrefix("https://") || lower.hasPrefix("http://")) && !value.contains(" ") && value.count > 10 { return .url }
        if !value.contains(" "), let at = value.firstIndex(of: "@") {
            let local = value[..<at]; let domain = value[value.index(after: at)...]
            if !local.isEmpty && domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".") { return .email }
        }
        let datePatterns = [
            #/^\d{4}[-/]\d{1,2}[-/]\d{1,2}(?:[T ]\d{1,2}:\d{2}(?::\d{2})?(?:Z|[+-]\d{2}:?\d{2})?)?$/#,
            #/^\d{1,2}/\d{1,2}/\d{4}$/#,
        ]
        if datePatterns.contains(where: { value.wholeMatch(of: $0) != nil }) { return .date }
        return .text
    }

    private static func resolveDominantType(typeCounts: [CsvColumnType: Int], nonEmptyCount: Int) -> CsvColumnType {
        guard nonEmptyCount > 0 else { return .text }
        let threshold = max(1, Int(ceil(Double(nonEmptyCount) * 0.75)))
        let currencyCount = typeCounts[.currency] ?? 0
        let numberCount = typeCounts[.number] ?? 0
        if currencyCount + numberCount >= threshold {
            return currencyCount >= numberCount && currencyCount > 0 ? .currency : .number
        }
        for kind in [CsvColumnType.boolean, .date, .email, .url] where (typeCounts[kind] ?? 0) >= threshold {
            return kind
        }
        return .text
    }

    private static func sanitizeSnippet(_ value: String, maxLength: Int = 140) -> String {
        let escaped = value.replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: "\\t")
        return escaped.count <= maxLength ? escaped : String(escaped.prefix(maxLength - 1)) + "…"
    }

    private static func formatDelimitedRow(_ fields: [String], delimiter: String) -> String {
        fields.map { field in
            guard field.contains(delimiter) || field.contains("\"") || field.contains("\n") || field.contains("\r") || field.contains("\r\n") else { return field }
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: delimiter)
    }

    private static func padRow(_ row: [String], to width: Int) -> [String] {
        row.count >= width ? Array(row.prefix(width)) : row + Array(repeating: "", count: width - row.count)
    }

    private static func deduplicatedHeaderKeys(_ headers: [String]) -> [String] {
        var seen: [String: Int] = [:]
        return headers.enumerated().map { idx, raw in
            let base = raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Column \(idx + 1)" : raw
            let count = seen[base, default: 0] + 1
            seen[base] = count
            return count == 1 ? base : "\(base) (\(count))"
        }
    }

    private static func escapeMarkdownCell(_ value: String) -> String {
        value.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "|", with: "\\|")
    }
}
