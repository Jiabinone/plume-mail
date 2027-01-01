import Foundation
import PlumeModels

/// Supported tabular export formats in the Table Extractor Studio.
public enum EmailTableExportFormat: String, CaseIterable, Identifiable, Sendable {
    case csv
    case tsv
    case markdown
    case json

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .csv: "csv"
        case .tsv: "tsv"
        case .markdown: "md"
        case .json: "json"
        }
    }
}

/// Options governing CSV/TSV export serialization and spreadsheet formula-injection defense.
public struct EmailTableExportOptions: Equatable, Sendable {
    public var neutralizeFormulas: Bool
    public var includeUTF8BOM: Bool

    public init(neutralizeFormulas: Bool = true, includeUTF8BOM: Bool = false) {
        self.neutralizeFormulas = neutralizeFormulas
        self.includeUTF8BOM = includeUTF8BOM
    }
}

/// Pure-Swift serializers for extracted email tables (CSV, TSV, GitHub-Flavored Markdown, JSON).
public enum EmailTableExporter: Sendable {
    private static let formulaTriggerScalars: Set<Unicode.Scalar> = [
        "=", "+", "-", "@", "\t", "\r",
    ]

    /// Returns `true` when a cell begins with a spreadsheet formula trigger (`=`, `+`, `-`, `@`, `\t`, `\r`).
    public static func isFormulaInjectionRisk(_ cell: String) -> Bool {
        guard let first = cell.unicodeScalars.first else { return false }
        return formulaTriggerScalars.contains(first)
    }

    /// Prefixes risky formula-leading cells with an apostrophe (`'`) so Excel/Sheets treats them as text.
    public static func neutralizeFormulaCell(_ cell: String) -> String {
        isFormulaInjectionRisk(cell) ? "'" + cell : cell
    }

    // MARK: - CSV (RFC 4180)

    public static func toCSV(
        table: ExtractedEmailTable,
        rows: [[String]]? = nil,
        options: EmailTableExportOptions = .init()
    ) -> String {
        toCSV(headers: table.headers, rows: rows ?? table.rows, options: options)
    }

    public static func toCSV(
        headers: [String],
        rows: [[String]],
        options: EmailTableExportOptions = .init()
    ) -> String {
        let colCount = headers.count
        var lines: [String] = []
        lines.reserveCapacity(rows.count + 1)

        lines.append(formatCSVRow(headers, colCount: colCount, neutralizeFormulas: options.neutralizeFormulas))
        for row in rows {
            lines.append(formatCSVRow(row, colCount: colCount, neutralizeFormulas: options.neutralizeFormulas))
        }

        let body = lines.joined(separator: "\r\n") + "\r\n"
        return options.includeUTF8BOM ? "\u{FEFF}" + body : body
    }

    private static func formatCSVRow(_ row: [String], colCount: Int, neutralizeFormulas: Bool) -> String {
        (0..<colCount).map { idx in
            let raw = idx < row.count ? row[idx] : ""
            let safe = neutralizeFormulas ? neutralizeFormulaCell(raw) : raw
            return escapeCSVField(safe)
        }.joined(separator: ",")
    }

    private static func escapeCSVField(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return value
    }

    // MARK: - TSV

    public static func toTSV(
        table: ExtractedEmailTable,
        rows: [[String]]? = nil,
        options: EmailTableExportOptions = .init()
    ) -> String {
        toTSV(headers: table.headers, rows: rows ?? table.rows, options: options)
    }

    public static func toTSV(
        headers: [String],
        rows: [[String]],
        options: EmailTableExportOptions = .init()
    ) -> String {
        let colCount = headers.count
        var lines: [String] = []
        lines.reserveCapacity(rows.count + 1)

        lines.append(formatTSVRow(headers, colCount: colCount, neutralizeFormulas: options.neutralizeFormulas))
        for row in rows {
            lines.append(formatTSVRow(row, colCount: colCount, neutralizeFormulas: options.neutralizeFormulas))
        }

        return lines.joined(separator: "\n")
    }

    private static func formatTSVRow(_ row: [String], colCount: Int, neutralizeFormulas: Bool) -> String {
        (0..<colCount).map { idx in
            let raw = idx < row.count ? row[idx] : ""
            let safe = neutralizeFormulas ? neutralizeFormulaCell(raw) : raw
            return safe
                .replacingOccurrences(of: "\t", with: " ")
                .replacingOccurrences(of: "\r\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
        }.joined(separator: "\t")
    }

    // MARK: - GitHub-Flavored Markdown

    public static func toMarkdown(
        table: ExtractedEmailTable,
        rows: [[String]]? = nil
    ) -> String {
        let activeRows = rows ?? table.rows
        let colCount = table.headers.count
        guard colCount > 0 else { return "" }

        let headerLine = "| " + table.headers.map(escapeMarkdownCell).joined(separator: " | ") + " |"
        let alignCells = (0..<colCount).map { idx -> String in
            if idx < table.columns.count && table.columns[idx].inferredType.isNumeric {
                return "---:"
            }
            return "---"
        }
        let alignLine = "| " + alignCells.joined(separator: " | ") + " |"

        var lines = [headerLine, alignLine]
        lines.reserveCapacity(activeRows.count + 2)

        for row in activeRows {
            let cells = (0..<colCount).map { idx in
                escapeMarkdownCell(idx < row.count ? row[idx] : "")
            }
            lines.append("| " + cells.joined(separator: " | ") + " |")
        }

        return lines.joined(separator: "\n")
    }

    private static func escapeMarkdownCell(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "|", with: "\\|")
    }

    // MARK: - JSON (Order-Preserving Array of Objects)

    public static func toJSON(
        table: ExtractedEmailTable,
        rows: [[String]]? = nil
    ) -> String {
        toJSON(headers: table.headers, rows: rows ?? table.rows)
    }

    public static func toJSON(headers: [String], rows: [[String]]) -> String {
        let keys = disambiguatedKeys(from: headers)
        guard !keys.isEmpty else { return "[]" }
        guard !rows.isEmpty else { return "[]" }

        let encoder = JSONEncoder()
        var objectBlocks: [String] = []
        objectBlocks.reserveCapacity(rows.count)

        for row in rows {
            var fieldLines: [String] = []
            fieldLines.reserveCapacity(keys.count)
            for (idx, key) in keys.enumerated() {
                let val = idx < row.count ? row[idx] : ""
                let encodedKey = encodeJSONString(key, using: encoder)
                let encodedVal = encodeJSONString(val, using: encoder)
                fieldLines.append("    \(encodedKey): \(encodedVal)")
            }
            objectBlocks.append("  {\n" + fieldLines.joined(separator: ",\n") + "\n  }")
        }

        return "[\n" + objectBlocks.joined(separator: ",\n") + "\n]"
    }

    /// Produces unique, non-empty JSON keys from table headers (disambiguating blanks and duplicates).
    public static func disambiguatedKeys(from headers: [String]) -> [String] {
        var used = Set<String>()
        var result: [String] = []
        result.reserveCapacity(headers.count)

        for (idx, rawHeader) in headers.enumerated() {
            let trimmed = rawHeader.trimmingCharacters(in: .whitespacesAndNewlines)
            let base = trimmed.isEmpty ? "column_\(idx + 1)" : trimmed

            if !used.contains(base) {
                used.insert(base)
                result.append(base)
            } else {
                var suffix = 2
                while used.contains("\(base)_\(suffix)") {
                    suffix += 1
                }
                let unique = "\(base)_\(suffix)"
                used.insert(unique)
                result.append(unique)
            }
        }
        return result
    }

    private static func encodeJSONString(_ value: String, using encoder: JSONEncoder) -> String {
        guard let data = try? encoder.encode(value),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }

    // MARK: - Safe Filename

    public static func suggestedFilename(for subject: String, tableIndex: Int, totalTables: Int) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let parts = subject.components(separatedBy: invalid)
        let collapsed = parts
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
        let base = collapsed.isEmpty ? "email-table" : String(collapsed.prefix(48)).trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        let safeBase = base.isEmpty ? "email-table" : base
        if totalTables > 1 {
            return "\(safeBase)-table-\(tableIndex + 1).csv"
        }
        return "\(safeBase).csv"
    }
}

/// Curated `--demo` HTML billing & cloud-usage table fixtures so `--demo` immediately showcases
/// multi-table extraction, numeric summaries, sorting, and CSV/TSV/Markdown/JSON export.
public enum EmailTableDemoData: Sendable {
    public static func demoHtmlBody(for messageId: String, localeCode: String) -> String? {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        switch messageId {
        case "gmail:INBOX:110":
            return isZh ? stripeReceiptZhHtml : stripeReceiptEnHtml
        case "work:INBOX:203":
            return isZh ? cloudOpsQuoteZhHtml : cloudOpsQuoteEnHtml
        default:
            return nil
        }
    }

    private static let stripeReceiptEnHtml = """
    <div style="font-family:-apple-system,sans-serif;max-width:640px;line-height:1.65">
      <h2 style="margin-bottom:6px">Stripe Receipt #2026-1208</h2>
      <p style="opacity:0.8;margin-top:0">Payment of <strong>$49.00 USD</strong> succeeded on Dec 8, 2026 (Visa ending in 4242).</p>
      <table style="width:100%;border-collapse:collapse;margin:16px 0">
        <caption>December 2026 Line Items</caption>
        <thead>
          <tr>
            <th align="left">Item</th>
            <th align="right">Qty</th>
            <th align="right">Unit Price</th>
            <th align="right">Discount</th>
            <th align="right">Amount</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Plume Cloud Sync Pro</td>
            <td align="right">1</td>
            <td align="right">$29.00</td>
            <td align="right">0%</td>
            <td align="right">$29.00</td>
          </tr>
          <tr>
            <td>Dedicated Relay Seat</td>
            <td align="right">4</td>
            <td align="right">$6.00</td>
            <td align="right">25%</td>
            <td align="right">$18.00</td>
          </tr>
          <tr>
            <td>Encrypted Search Index Add-on</td>
            <td align="right">1</td>
            <td align="right">$2.00</td>
            <td align="right">0%</td>
            <td align="right">$2.00</td>
          </tr>
        </tbody>
      </table>
      <table style="width:100%;border-collapse:collapse;margin:16px 0">
        <caption>Billing &amp; Tax Breakdown</caption>
        <thead>
          <tr>
            <th align="left">Category</th>
            <th align="left">Date</th>
            <th align="right">Subtotal</th>
            <th align="right">Tax</th>
            <th align="right">Total</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Subscription Services</td>
            <td>2026-12-08</td>
            <td align="right">$47.00</td>
            <td align="right">$0.00</td>
            <td align="right">$47.00</td>
          </tr>
          <tr>
            <td>Search Index Storage</td>
            <td>2026-12-08</td>
            <td align="right">$2.00</td>
            <td align="right">$0.00</td>
            <td align="right">$2.00</td>
          </tr>
        </tbody>
      </table>
      <p style="font-size:13px;opacity:0.75">Your PDF receipt and Q4 release assets archive are attached for your records.</p>
    </div>
    """

    private static let stripeReceiptZhHtml = """
    <div style="font-family:-apple-system,'PingFang SC',sans-serif;max-width:640px;line-height:1.7">
      <h2 style="margin-bottom:6px">Stripe 收据 #2026-1208</h2>
      <p style="opacity:0.8;margin-top:0">已完成支付 <strong>$49.00 USD</strong>（2026-12-08 · 尾号 4242 Visa 卡）。</p>
      <table style="width:100%;border-collapse:collapse;margin:16px 0">
        <caption>2026 年 12 月账单明细</caption>
        <thead>
          <tr>
            <th align="left">项目</th>
            <th align="right">数量</th>
            <th align="right">单价</th>
            <th align="right">折扣</th>
            <th align="right">金额</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>Plume 云同步专业版</td>
            <td align="right">1</td>
            <td align="right">$29.00</td>
            <td align="right">0%</td>
            <td align="right">$29.00</td>
          </tr>
          <tr>
            <td>团队中继席位</td>
            <td align="right">4</td>
            <td align="right">$6.00</td>
            <td align="right">25%</td>
            <td align="right">$18.00</td>
          </tr>
          <tr>
            <td>加密索引存储扩展</td>
            <td align="right">1</td>
            <td align="right">$2.00</td>
            <td align="right">0%</td>
            <td align="right">$2.00</td>
          </tr>
        </tbody>
      </table>
      <table style="width:100%;border-collapse:collapse;margin:16px 0">
        <caption>结算与税费汇总</caption>
        <thead>
          <tr>
            <th align="left">分类</th>
            <th align="left">结算日期</th>
            <th align="right">小计</th>
            <th align="right">税费</th>
            <th align="right">实付</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>核心订阅服务</td>
            <td>2026-12-08</td>
            <td align="right">$47.00</td>
            <td align="right">$0.00</td>
            <td align="right">$47.00</td>
          </tr>
          <tr>
            <td>检索索引存储</td>
            <td>2026-12-08</td>
            <td align="right">$2.00</td>
            <td align="right">$0.00</td>
            <td align="right">$2.00</td>
          </tr>
        </tbody>
      </table>
      <p style="font-size:13px;opacity:0.75">随信附带完整 PDF 收据与 Q4 发布归档包。</p>
    </div>
    """

    private static let cloudOpsQuoteEnHtml = """
    <div style="font-family:-apple-system,sans-serif;max-width:640px;line-height:1.65">
      <h2>Q1 Dedicated ARM64 Cluster Renewal Quote</h2>
      <p>Please review the updated node allocation and reserved-instance savings for Q1 2026:</p>
      <table style="width:100%;border-collapse:collapse;margin:16px 0">
        <caption>ARM64 Cluster Nodes</caption>
        <thead>
          <tr>
            <th>Region</th>
            <th>Instance</th>
            <th>Nodes</th>
            <th>Discount</th>
            <th>Monthly Cost</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>ap-east-1 (HK)</td>
            <td>c7g.2xlarge</td>
            <td>6</td>
            <td>18%</td>
            <td>$1,180.00</td>
          </tr>
          <tr>
            <td>us-west-2 (OR)</td>
            <td>c7g.xlarge</td>
            <td>4</td>
            <td>15%</td>
            <td>$420.00</td>
          </tr>
          <tr>
            <td>eu-central-1 (FRA)</td>
            <td>r7g.large</td>
            <td>2</td>
            <td>12%</td>
            <td>$215.50</td>
          </tr>
        </tbody>
      </table>
    </div>
    """

    private static let cloudOpsQuoteZhHtml = """
    <div style="font-family:-apple-system,'PingFang SC',sans-serif;max-width:640px;line-height:1.7">
      <h2>Q1 专属 ARM64 集群续费报价</h2>
      <p>请确认以下 Q1 节点配额与预留实例折扣方案：</p>
      <table style="width:100%;border-collapse:collapse;margin:16px 0">
        <caption>ARM64 集群节点明细</caption>
        <thead>
          <tr>
            <th>区域</th>
            <th>机型规格</th>
            <th>节点数</th>
            <th>折扣率</th>
            <th>月度费用</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td>ap-east-1（香港）</td>
            <td>c7g.2xlarge</td>
            <td>6</td>
            <td>18%</td>
            <td>$1,180.00</td>
          </tr>
          <tr>
            <td>us-west-2（俄勒冈）</td>
            <td>c7g.xlarge</td>
            <td>4</td>
            <td>15%</td>
            <td>$420.00</td>
          </tr>
          <tr>
            <td>eu-central-1（法兰克福）</td>
            <td>r7g.large</td>
            <td>2</td>
            <td>12%</td>
            <td>$215.50</td>
          </tr>
        </tbody>
      </table>
    </div>
    """
}
