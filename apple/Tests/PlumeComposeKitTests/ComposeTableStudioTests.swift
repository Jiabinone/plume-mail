import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("Compose Table Studio")
struct ComposeTableStudioTests {
    // MARK: - Format Detection & Parsing

    @Test("Auto-detects TSV, CSV, and GFM pipe-Markdown reliably")
    func formatAutoDetection() {
        let tsv = "Item\tQty\tTotal\nSeat\t4\t$100.00"
        #expect(ComposeTableStudioEngine.detectFormat(tsv) == .tsv)

        let csv = "\"Service, Tier\",Users,Cost\nPro,12,\"$1,200.00\""
        #expect(ComposeTableStudioEngine.detectFormat(csv) == .csv)

        let md = """
        | Name | Role | Score |
        | :--- | :---: | ---: |
        | Alice | Eng | 98 |
        """
        #expect(ComposeTableStudioEngine.detectFormat(md) == .markdown)
    }

    @Test("Parses Excel/Sheets TSV with ragged rows padded to rectangular grid")
    func tsvParsingAndNormalization() {
        let tsv = "Region\tQ1\tQ2\r\nUS\t100\t120\r\nEU\t80\r\n\r\n"
        let doc = ComposeTableStudioEngine.parse(tsv)

        #expect(doc.columnCount == 3)
        #expect(doc.rowCount == 2)
        #expect(doc.headers == ["Region", "Q1", "Q2"])
        #expect(doc.rows[0] == ["US", "100", "120"])
        #expect(doc.rows[1] == ["EU", "80", ""])
    }

    @Test("Parses RFC 4180 CSV with quoted commas, escaped quotes, and embedded CRLF/LF newlines")
    func rfc4180CsvParsing() {
        let csv = "\"Item, Description\",Qty,\"Notes\"\r\n\"Desk, \"\"Oak\"\"\",2,\"Line 1\r\nLine 2\"\r\n\"Chair, Mesh\",4,\"In stock\""
        let doc = ComposeTableStudioEngine.parse(csv, format: .csv)

        #expect(doc.headers == ["Item, Description", "Qty", "Notes"])
        #expect(doc.rows.count == 2)
        #expect(doc.rows[0] == ["Desk, \"Oak\"", "2", "Line 1\nLine 2"])
        #expect(doc.rows[1] == ["Chair, Mesh", "4", "In stock"])
    }

    @Test("Parses GFM pipe-Markdown preserving alignment markers and escaped pipes")
    func gfmMarkdownParsing() {
        let md = """
        | Feature | Owner \\| Team | Progress | Budget |
        | :--- | :---: | ---: | ---: |
        | Table Studio | App \\| UI | 85% | $2,400.00 |
        | Sync Engine | Core | 100% | $4,100.50 |
        """
        let doc = ComposeTableStudioEngine.parse(md, format: .markdown)

        #expect(doc.headers == ["Feature", "Owner | Team", "Progress", "Budget"])
        #expect(doc.alignments == [.left, .center, .right, .right])
        #expect(doc.rows == [
            ["Table Studio", "App | UI", "85%", "$2,400.00"],
            ["Sync Engine", "Core", "100%", "$4,100.50"],
        ])
    }

    // MARK: - Auto-Alignment, Sorting & Totals

    @Test("Auto-aligns numeric, currency, and percent columns right without touching dates or IDs")
    func autoAlignNumericColumns() {
        let doc = ComposeTableDocument(
            headers: ["Invoice", "Date", "Seats", "Growth", "Amount"],
            rows: [
                ["INV-01", "2026-04-01", "12", "14.5%", "$1,200.00"],
                ["INV-02", "2026-04-02", "4", "-2.0%", "$450.50"],
            ],
            alignments: [.left, .center, .left, .left, .left]
        )

        let aligned = ComposeTableStudioEngine.autoAlignNumericColumns(doc)
        #expect(aligned.alignments == [.left, .center, .right, .right, .right])
    }

    @Test("Sorts rows numerically and places empty or placeholder cells at the bottom")
    func numericAwareSorting() {
        let doc = ComposeTableDocument(
            headers: ["Item", "Seats", "Amount"],
            rows: [
                ["Tier B", "12", "$1,200.50"],
                ["Tier C", "—", ""],
                ["Tier A", "2", "$20.00"],
                ["Tier D", "5", "$95.50"],
            ]
        )

        let ascSeats = ComposeTableStudioEngine.sortRows(doc, byColumn: 1, ascending: true)
        #expect(ascSeats.rows.map { $0[1] } == ["2", "5", "12", "—"])

        let descAmount = ComposeTableStudioEngine.sortRows(doc, byColumn: 2, ascending: false)
        #expect(descAmount.rows.map { $0[2] } == ["$1,200.50", "$95.50", "$20.00", ""])
    }

    @Test("Computes column totals preserving uniform currency symbols and rejecting mixed currencies")
    func columnTotalsComputation() {
        let doc = ComposeTableDocument(
            headers: ["Item", "Qty", "Growth", "USD Total", "Mixed"],
            rows: [
                ["Alpha", "2", "10%", "$1,200.00", "$50"],
                ["Beta", "5", "25%", "$350.50", "€40"],
            ]
        )

        let totals = ComposeTableStudioEngine.computeColumnTotals(doc)
        #expect(totals == [nil, "7", nil, "$1,550.50", nil])

        let cnyDoc = ComposeTableDocument(
            headers: ["项目", "金额"],
            rows: [
                ["云主机", "¥1,000"],
                ["域名", "¥250"],
            ]
        )
        #expect(ComposeTableStudioEngine.computeColumnTotals(cnyDoc) == [nil, "¥1,250"])
    }

    // MARK: - Rendering, XSS Escaping & Compose Insertion

    @Test("Renders GFM Markdown with escaped pipes and optional totals footer")
    func markdownRenderingWithEscapingAndTotals() {
        let doc = ComposeTableDocument(
            headers: ["Item", "Notes | Tag", "Cost"],
            rows: [
                ["Seat A", "Pro | Annual", "$100.00"],
                ["Seat B", "Team", "$250.50"],
            ],
            alignments: [.left, .center, .right],
            includeHeaderRow: true,
            showTotalsRow: true
        )

        let md = ComposeTableStudioEngine.renderMarkdown(doc, totalsLabel: "Total")
        let lines = md.components(separatedBy: "\n")
        #expect(lines == [
            "| Item | Notes \\| Tag | Cost |",
            "| :--- | :---: | ---: |",
            "| Seat A | Pro \\| Annual | $100.00 |",
            "| Seat B | Team | $250.50 |",
            "| Total |  | $350.50 |",
        ])
    }

    @Test("Renders headerless tables cleanly in both Markdown and inline HTML")
    func headerlessTableRendering() {
        let doc = ComposeTableDocument(
            headers: ["Alice", "10"],
            rows: [["Bob", "20"]],
            alignments: [.left, .right],
            includeHeaderRow: false,
            showTotalsRow: true
        )

        let md = ComposeTableStudioEngine.renderMarkdown(doc, totalsLabel: "Total")
        #expect(md.contains("|  |  |\n| :--- | ---: |\n| Alice | 10 |\n| Bob | 20 |\n| Total | 30 |"))

        let html = ComposeTableStudioEngine.renderInlineHtml(doc, isDarkPreview: false, totalsLabel: "Total")
        #expect(!html.contains("<thead>"))
        #expect(html.contains("<tbody>"))
        #expect(html.contains("Alice"))
        #expect(html.contains("<tfoot>"))
        #expect(html.contains(">30<"))
    }

    @Test("Strictly escapes HTML metacharacters to prevent XSS injection from untrusted cells")
    func htmlXssEscaping() {
        let doc = ComposeTableDocument(
            headers: ["Name & <Script>", "Payload \"Quote\" 'Single'"],
            rows: [
                ["<script>alert('xss')</script>", "<img src=x onerror=\"alert(1)\"> & 'test'"],
            ],
            alignments: [.left, .right]
        )

        let lightHtml = ComposeTableStudioEngine.renderInlineHtml(doc, isDarkPreview: false)
        #expect(!lightHtml.contains("<script>"))
        #expect(!lightHtml.contains("<img"))
        #expect(lightHtml.contains("Name &amp; &lt;Script&gt;"))
        #expect(lightHtml.contains("Payload &quot;Quote&quot; &#39;Single&#39;"))
        #expect(lightHtml.contains("&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;"))
        #expect(lightHtml.contains("&lt;img src=x onerror=&quot;alert(1)&quot;&gt; &amp; &#39;test&#39;"))
        #expect(lightHtml.contains("text-align:right;"))

        let darkHtml = ComposeTableStudioEngine.renderInlineHtml(doc, isDarkPreview: true)
        #expect(darkHtml.contains("background-color:#15171C"))
    }

    @Test("Inserts table Markdown with blank-line spacing and preserves trailing signature")
    func composeBodyInsertionPreservesSignature() {
        let table = "| A | B |\n| :--- | :--- |\n| 1 | 2 |"
        let sig = "Best,\nJiabin"
        let body = "Hi Alex,\n\nHere is the breakdown.\n\n-- \n\(sig)"

        let inserted = ComposeTableStudioEngine.insertTableMarkdown(table, into: body, signature: sig)
        #expect(inserted == "Hi Alex,\n\nHere is the breakdown.\n\n\(table)\n\n-- \n\(sig)")

        let emptyInserted = ComposeTableStudioEngine.insertTableMarkdown(table, into: "", signature: nil)
        #expect(emptyInserted == table)
    }

    // MARK: - Templates, Demo Sample & L10n Parity

    @Test("All 4 templates and demo paste sample populate valid localized tables in EN and ZH-Hans")
    func templatesAndDemoFixtures() {
        for locale in ["en", "zh-Hans"] {
            for kind in ComposeTableTemplate.allCases {
                let doc = ComposeTableStudioEngine.template(kind, localeCode: locale)
                #expect(doc.columnCount >= 3)
                #expect(doc.rowCount >= 3)
                #expect(!ComposeTableStudioEngine.renderMarkdown(doc).isEmpty)
            }

            let sample = ComposeTableStudioEngine.demoPasteSample(localeCode: locale)
            #expect(ComposeTableStudioEngine.detectFormat(sample) == .tsv)
            let parsed = ComposeTableStudioEngine.autoAlignNumericColumns(ComposeTableStudioEngine.parse(sample))
            #expect(parsed.columnCount == 4)
            #expect(parsed.rowCount == 3)
            #expect(parsed.alignments == [.left, .right, .right, .right])
        }
    }

    @Test("EN and ZH-Hans localization tables have 100% key and format-specifier parity")
    func localizationParity() {
        let enKeys = Set(ComposeTableStudioL10n.enTable.keys)
        let zhKeys = Set(ComposeTableStudioL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let enVal = ComposeTableStudioL10n.enTable[key] ?? ""
            let zhVal = ComposeTableStudioL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(formatSpecifiers(in: enVal) == formatSpecifiers(in: zhVal))
        }
    }

    private func formatSpecifiers(in text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|\\.\\d+f)")
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
