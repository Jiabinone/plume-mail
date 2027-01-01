import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("Email Table Extractor & Export Studio")
struct EmailTableExtractorTests {
    // MARK: - Slice 1: HTML Table Extraction, Span Expansion & Layout Rejection

    @Test("Extracts HTML table with thead/tbody/tfoot, strips tags/scripts/styles, and decodes entities")
    func htmlTableExtractionAndEntityDecoding() {
        let html = """
        <style>table { border-collapse: collapse; } /* <table><tr><td>Fake</td><td>CSS</td></tr></table> */</style>
        <script>const x = "<table><tr><td>Fake</td><td>JS</td></tr></table>";</script>
        <!-- <table><tr><td>Comment</td><td>Ignored</td></tr></table> -->
        <table>
          <caption>Cloud Billing &amp; Usage</caption>
          <thead>
            <tr><th>Service &amp; Tier</th><th>Usage</th><th>Cost &mdash; USD</th></tr>
          </thead>
          <tbody>
            <tr><td><strong>Compute</strong> <span>ARM64</span></td><td>120 hrs</td><td>$1,240.50</td></tr>
            <tr><td>Storage &ldquo;NVMe&rdquo;</td><td>500 GB</td><td>$45.00</td></tr>
          </tbody>
          <tfoot>
            <tr><td>Subtotal</td><td>&mdash;</td><td>$1,285.50</td></tr>
          </tfoot>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)

        let table = tables[0]
        #expect(table.sourceKind == .html)
        #expect(table.title == "Cloud Billing & Usage")
        #expect(table.headers == ["Service & Tier", "Usage", "Cost — USD"])
        #expect(table.rows.count == 3)
        #expect(table.rows[0] == ["Compute ARM64", "120 hrs", "$1,240.50"])
        #expect(table.rows[1] == ["Storage “NVMe”", "500 GB", "$45.00"])
        #expect(table.rows[2] == ["Subtotal", "—", "$1,285.50"])
    }

    @Test("Expands colspan and rowspan into rectangular grid within safe bounds")
    func htmlColspanAndRowspanExpansion() {
        let html = """
        <table>
          <tr>
            <th>Quarter</th>
            <th colspan="2">Revenue</th>
          </tr>
          <tr>
            <td rowspan="2">Q1 2026</td>
            <td>US</td>
            <td>$10,000</td>
          </tr>
          <tr>
            <td>EU</td>
            <td>$8,500</td>
          </tr>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)

        let table = tables[0]
        #expect(table.headers == ["Quarter", "Revenue", "Revenue"])
        #expect(table.rows.count == 2)
        #expect(table.rows[0] == ["Q1 2026", "US", "$10,000"])
        #expect(table.rows[1] == ["Q1 2026", "EU", "$8,500"])
    }

    @Test("Rejects layout, presentation, single-column, 1x1, and nested-only wrapper tables")
    func layoutAndSpacerTableRejection() {
        let html = """
        <table role="presentation">
          <tr><td>Header</td><td>Nav</td></tr>
          <tr><td>Body</td><td>Footer</td></tr>
        </table>
        <table role="none">
          <tr><td>A</td><td>B</td></tr>
          <tr><td>C</td><td>D</td></tr>
        </table>
        <table>
          <tr><td>Only One Column Row 1</td></tr>
          <tr><td>Only One Column Row 2</td></tr>
        </table>
        <table>
          <tr><td>Single Cell</td></tr>
        </table>
        <table>
          <tr>
            <td>
              <table>
                <tr><th>Item</th><th>Qty</th><th>Price</th></tr>
                <tr><td>Keyboard</td><td>2</td><td>$199.00</td></tr>
                <tr><td>Mouse</td><td>1</td><td>$79.00</td></tr>
              </table>
            </td>
            <td>
              <table>
                <tr><td>Spacer</td></tr>
              </table>
            </td>
          </tr>
          <tr>
            <td></td>
            <td></td>
          </tr>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)
        #expect(tables[0].headers == ["Item", "Qty", "Price"])
        #expect(tables[0].rows == [
            ["Keyboard", "2", "$199.00"],
            ["Mouse", "1", "$79.00"],
        ])
    }

    @Test("Merges 2-row thead with colspan and rowspan without leaking sub-headers into dataRows")
    func multiRowTheadColspanAndRowspanMerging() {
        let html = """
        <table>
          <thead>
            <tr>
              <th rowspan="2">Metric</th>
              <th colspan="2">Revenue</th>
              <th colspan="2">Cost</th>
            </tr>
            <tr>
              <th>Q1</th>
              <th>Q2</th>
              <th>Q1</th>
              <th>Q2</th>
            </tr>
          </thead>
          <tbody>
            <tr><td>MRR</td><td>$12,000</td><td>$15,000</td><td>$4,000</td><td>$4,500</td></tr>
            <tr><td>ARR</td><td>$144,000</td><td>$180,000</td><td>$48,000</td><td>$54,000</td></tr>
          </tbody>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)

        let table = tables[0]
        #expect(table.headers == ["Metric", "Revenue / Q1", "Revenue / Q2", "Cost / Q1", "Cost / Q2"])
        #expect(table.rows == [
            ["MRR", "$12,000", "$15,000", "$4,000", "$4,500"],
            ["ARR", "$144,000", "$180,000", "$48,000", "$54,000"],
        ])
        #expect(table.columns.map(\.inferredType) == [.text, .currency, .currency, .currency, .currency])
    }

    @Test("Merges 3-row thead hierarchies and deduplicates consecutive identical rowspan segments")
    func threeRowTheadMergingAndDeduplication() {
        let html = """
        <table>
          <thead>
            <tr>
              <th rowspan="3">Account</th>
              <th colspan="2">Region</th>
            </tr>
            <tr>
              <th rowspan="2">Europe</th>
              <th>North America</th>
            </tr>
            <tr>
              <th>Actual</th>
            </tr>
          </thead>
          <tbody>
            <tr><td>Acme</td><td>80</td><td>120</td></tr>
          </tbody>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)
        #expect(tables[0].headers == ["Account", "Region / Europe", "Region / North America / Actual"])
        #expect(tables[0].rows == [["Acme", "80", "120"]])
    }

    @Test("Skips blank upper or lower thead cells without producing leading or trailing separators")
    func multiRowTheadWithBlankHeaderCells() {
        let html = """
        <table>
          <thead>
            <tr><th></th><th colspan="2">Usage</th><th>Notes</th></tr>
            <tr><th>Service</th><th>Hours</th><th>Cost</th><th></th></tr>
          </thead>
          <tbody>
            <tr><td>Compute</td><td>100</td><td>$50</td><td>Active</td></tr>
          </tbody>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)
        #expect(tables[0].headers == ["Service", "Usage / Hours", "Usage / Cost", "Notes"])
        #expect(tables[0].rows == [["Compute", "100", "$50", "Active"]])
    }

    @Test("Falls back to single-row header when all rows are wrapped in thead")
    func allTheadRowsFallbackPreservesTable() {
        let html = """
        <table>
          <thead>
            <tr><th>Name</th><th>Role</th></tr>
            <tr><td>Alice</td><td>Engineer</td></tr>
            <tr><td>Bob</td><td>Designer</td></tr>
          </thead>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)
        #expect(tables[0].headers == ["Name", "Role"])
        #expect(tables[0].rows == [
            ["Alice", "Engineer"],
            ["Bob", "Designer"],
        ])
    }

    @Test("Prevents malformed large rowspan in thead from swallowing tbody rows into headers")
    func malformedLargeRowspanInTheadDoesNotSwallowTbody() {
        let html = """
        <table>
          <thead>
            <tr><th rowspan="99">Metric</th><th colspan="2">Revenue</th></tr>
            <tr><th>Q1</th><th>Q2</th></tr>
          </thead>
          <tbody>
            <tr><td>MRR</td><td>$100</td><td>$120</td></tr>
            <tr><td>ARR</td><td>$1,200</td><td>$1,440</td></tr>
          </tbody>
        </table>
        <table>
          <thead>
            <tr><th rowspan="99">Item</th><th>Qty</th></tr>
          </thead>
          <tbody>
            <tr><td>Desk</td><td>2</td></tr>
            <tr><td>Chair</td><td>4</td></tr>
          </tbody>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 2)
        #expect(tables[0].headers == ["Metric", "Revenue / Q1", "Revenue / Q2"])
        #expect(tables[0].rows == [
            ["MRR", "$100", "$120"],
            ["ARR", "$1,200", "$1,440"],
        ])
        #expect(tables[1].headers == ["Item", "Qty"])
        #expect(tables[1].rows == [
            ["Desk", "2"],
            ["Chair", "4"],
        ])
    }

    // MARK: - Slice 2: Markdown Pipe Tables, Type Inference, Stats, Filtering & Sorting

    @Test("Detects Markdown pipe tables outside fenced code blocks and respects escaped pipes")
    func markdownPipeTableDetection() {
        let body = """
        Here is the weekly KPI summary:

        ```markdown
        | Fake | InsideCode |
        | --- | --- |
        | 1 | 2 |
        ```

        | Region | Active \\| Paying | Growth | MRR |
        | :--- | ---: | ---: | ---: |
        | North America | 1,200 | 14.5% | $24,000.00 |
        | Europe | 850 | 9.2% | $16,500.50 |
        | APAC | 450 | -2.1% | $7,200.00 |
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: nil, bodyText: body)
        #expect(tables.count == 1)

        let table = tables[0]
        #expect(table.sourceKind == .markdown)
        #expect(table.headers == ["Region", "Active | Paying", "Growth", "MRR"])
        #expect(table.rows.count == 3)
        #expect(table.columns.map(\.inferredType) == [.text, .number, .percent, .currency])
    }

    @Test("Computes numeric stats, date detection, row filtering, and numeric-aware sorting")
    func columnInferenceStatsFilteringAndSorting() {
        let html = """
        <table>
          <thead>
            <tr><th>Invoice</th><th>Date</th><th>Seats</th><th>Discount</th><th>Total</th></tr>
          </thead>
          <tbody>
            <tr><td>INV-02</td><td>2026-12-02</td><td>2</td><td>10%</td><td>$20.00</td></tr>
            <tr><td>INV-10</td><td>2026-12-10</td><td>12</td><td>25%</td><td>$1,200.50</td></tr>
            <tr><td>INV-05</td><td>2026-12-05</td><td>5</td><td>5%</td><td>$95.50</td></tr>
          </tbody>
        </table>
        """

        let tables = EmailTableExtractor.extract(sanitizedHtml: html, bodyText: nil)
        #expect(tables.count == 1)
        let table = tables[0]

        #expect(table.columns.map(\.inferredType) == [.text, .date, .number, .percent, .currency])

        // Date and text columns do not return numeric stats
        #expect(EmailTableExtractor.numericStats(for: table, columnIndex: 0) == nil)
        #expect(EmailTableExtractor.numericStats(for: table, columnIndex: 1) == nil)

        // Currency column stats
        let totalStats = EmailTableExtractor.numericStats(for: table, columnIndex: 4)
        #expect(totalStats != nil)
        #expect(totalStats?.count == 3)
        #expect(abs((totalStats?.sum ?? 0) - 1316.0) < 0.001)
        #expect(abs((totalStats?.min ?? 0) - 20.0) < 0.001)
        #expect(abs((totalStats?.max ?? 0) - 1200.50) < 0.001)
        #expect(abs((totalStats?.average ?? 0) - (1316.0 / 3.0)) < 0.001)
        #expect(totalStats?.currencySymbol == "$")

        // Numeric sorting must order 2 < 5 < 12 (not lexicographic "12" < "2" < "5")
        let ascBySeats = EmailTableExtractor.sortRows(table.rows, in: table, order: .ascending(column: 2))
        #expect(ascBySeats.map { $0[2] } == ["2", "5", "12"])

        let descByTotal = EmailTableExtractor.sortRows(table.rows, in: table, order: .descending(column: 4))
        #expect(descByTotal.map { $0[4] } == ["$1,200.50", "$95.50", "$20.00"])

        // Filtering narrows rows and updates stats
        let filtered = EmailTableExtractor.filterRows(in: table, query: "INV-0")
        #expect(filtered.count == 2)
        let filteredStats = EmailTableExtractor.numericStats(for: table, rows: filtered, columnIndex: 4)
        #expect(filteredStats?.count == 2)
        #expect(abs((filteredStats?.sum ?? 0) - 115.50) < 0.001)
    }

    // MARK: - Slice 3: Safe CSV/TSV/Markdown/JSON Serialization & Demo Data

    @Test("CSV escaping and formula-injection neutralization protect spreadsheet exports")
    func csvEscapingAndFormulaNeutralization() {
        let headers = ["Note", "Formula", "Amount"]
        let rows = [
            ["Has \"quotes\", and comma", "=CMD('calc')", "-49.00"],
            ["Line1\nLine2", "+SUM(A1:A2)", "@IMPORTXML"],
            ["\tTabPrefix", "\rCRPrefix", "100.00"],
        ]

        let safeCSV = EmailTableExporter.toCSV(
            headers: headers,
            rows: rows,
            options: EmailTableExportOptions(neutralizeFormulas: true, includeUTF8BOM: false)
        )
        #expect(safeCSV.contains("\"Has \"\"quotes\"\", and comma\""))
        #expect(safeCSV.contains("'=CMD('calc')"))
        #expect(safeCSV.contains("'-49.00"))
        #expect(safeCSV.contains("'+SUM(A1:A2)"))
        #expect(safeCSV.contains("'@IMPORTXML"))
        #expect(safeCSV.contains("'\tTabPrefix"))
        #expect(safeCSV.contains("\"'\rCRPrefix\""))

        let rawCSV = EmailTableExporter.toCSV(
            headers: headers,
            rows: rows,
            options: EmailTableExportOptions(neutralizeFormulas: false, includeUTF8BOM: true)
        )
        #expect(rawCSV.hasPrefix("\u{FEFF}Note,Formula,Amount\r\n"))
        #expect(rawCSV.contains(",=CMD('calc'),-49.00"))
    }

    @Test("TSV, Markdown alignment, and JSON key disambiguation produce valid output")
    func tsvMarkdownAndJsonExports() throws {
        let headers = ["Item", "", "Amount", "Amount"]
        let rows = [
            ["Relay | Seat\t1", "A\nB", "$18.00", "$24.00"],
        ]
        let table = ExtractedEmailTable(
            id: "table-0",
            index: 0,
            sourceKind: .html,
            headers: headers,
            rows: rows
        )

        let tsv = EmailTableExporter.toTSV(table: table)
        let tsvLines = tsv.components(separatedBy: "\n")
        #expect(tsvLines.count == 2)
        #expect(tsvLines[1] == "Relay | Seat 1\tA B\t$18.00\t$24.00")

        let md = EmailTableExporter.toMarkdown(table: table)
        let mdLines = md.components(separatedBy: "\n")
        #expect(mdLines.count == 3)
        #expect(mdLines[0] == "| Item |  | Amount | Amount |")
        #expect(mdLines[1] == "| --- | --- | ---: | ---: |")
        #expect(mdLines[2] == "| Relay \\| Seat 1 | A B | $18.00 | $24.00 |")

        let json = EmailTableExporter.toJSON(table: table)
        let data = try #require(json.data(using: .utf8))
        let decoded = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: String]])
        #expect(decoded.count == 1)
        #expect(decoded[0]["Item"] == "Relay | Seat\t1")
        #expect(decoded[0]["column_2"] == "A\nB")
        #expect(decoded[0]["Amount"] == "$18.00")
        #expect(decoded[0]["Amount_2"] == "$24.00")
    }

    @Test("Demo fixtures yield structured tables in EN and ZH-Hans")
    func demoFixtureExtraction() {
        for locale in ["en", "zh-Hans"] {
            let stripeHtml = EmailTableDemoData.demoHtmlBody(for: "gmail:INBOX:110", localeCode: locale)
            #expect(stripeHtml != nil)
            let stripeTables = EmailTableExtractor.extract(sanitizedHtml: stripeHtml, bodyText: nil)
            #expect(stripeTables.count == 2)
            #expect(stripeTables[0].rowCount == 3)
            #expect(stripeTables[0].columnCount == 5)

            let cloudHtml = EmailTableDemoData.demoHtmlBody(for: "work:INBOX:203", localeCode: locale)
            #expect(cloudHtml != nil)
            let cloudTables = EmailTableExtractor.extract(sanitizedHtml: cloudHtml, bodyText: nil)
            #expect(cloudTables.count == 1)
            #expect(cloudTables[0].rowCount == 3)
        }
    }

    // MARK: - Slice 4: Localization Parity

    @Test("EN and ZH-Hans localization tables have 100% key and placeholder parity")
    func localizationParity() {
        let enKeys = Set(EmailTableExtractorL10n.enTable.keys)
        let zhKeys = Set(EmailTableExtractorL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let enVal = EmailTableExtractorL10n.enTable[key] ?? ""
            let zhVal = EmailTableExtractorL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(formatSpecifiers(in: enVal) == formatSpecifiers(in: zhVal))
        }

        #expect(EmailTableExtractorL10n.pillLabel(tableCount: 1, localeCode: "en") == "1 table")
        #expect(EmailTableExtractorL10n.pillLabel(tableCount: 2, localeCode: "en") == "2 tables")
        #expect(EmailTableExtractorL10n.pillLabel(tableCount: 2, localeCode: "zh-Hans") == "2 个表格")
    }

    private func formatSpecifiers(in text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|\\.\\d+f)")
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
