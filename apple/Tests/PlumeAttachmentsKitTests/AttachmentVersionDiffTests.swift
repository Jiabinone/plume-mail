import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeAttachmentsKit

@Suite("Attachment Version Diff Studio")
struct AttachmentVersionDiffTests {
    private static func makeItem(
        messageId: String = "msg-1",
        accountId: String = "acct-1",
        partId: String = "1",
        filename: String,
        contentType: String = "application/pdf",
        sizeBytes: UInt64 = 12_000,
        category: AttachmentCategory = .pdfInvoice,
        senderName: String = "Alice",
        senderAddr: String = "alice@example.com",
        subject: String = "Contract Review",
        dateTs: Int64 = 1_765_000_000
    ) -> IndexedAttachmentItem {
        IndexedAttachmentItem(
            messageId: messageId,
            accountId: accountId,
            partId: partId,
            filename: filename,
            contentType: contentType,
            sizeBytes: sizeBytes,
            category: category,
            senderName: senderName,
            senderAddr: senderAddr,
            subject: subject,
            messageDateTs: dateTs
        )
    }

    // MARK: - L10n Parity

    @Test func l10nEnAndZhParityAndPlaceholdersMatch() {
        let enKeys = Set(AttachmentVersionDiffL10n.enTable.keys)
        let zhKeys = Set(AttachmentVersionDiffL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let regex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
        let stripPosition: (String) -> String = { raw in
            raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
        }

        for key in enKeys {
            let enValue = AttachmentVersionDiffL10n.enTable[key]!
            let zhValue = AttachmentVersionDiffL10n.zhHansTable[key]!
            #expect(!enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enSpecs = regex.matches(in: enValue, range: NSRange(enValue.startIndex..., in: enValue))
                .compactMap { Range($0.range, in: enValue).map { String(enValue[$0]) } }
                .map(stripPosition)
                .sorted()
            let zhSpecs = regex.matches(in: zhValue, range: NSRange(zhValue.startIndex..., in: zhValue))
                .compactMap { Range($0.range, in: zhValue).map { String(zhValue[$0]) } }
                .map(stripPosition)
                .sorted()
            #expect(enSpecs == zhSpecs, "Placeholder mismatch for key: \(key)")
        }
    }

    // MARK: - Filename Normalization & Smart Pairing

    @Test func filenameNormalizationStripsVersionAndDateSuffixes() {
        let cases: [(String, String, String)] = [
            ("MSA_Contract_v1.pdf", "msa_contract", "pdf"),
            ("MSA_Contract_v2_final.pdf", "msa_contract", "pdf"),
            ("Q4_Budget.csv", "q4_budget", "csv"),
            ("Q4_Budget_Revised.csv", "q4_budget", "csv"),
            ("Spec_draft.md", "spec", "md"),
            ("Spec_rev3.markdown", "spec", "md"),
            ("Report (1).txt", "report", "txt"),
            ("Report (2).txt", "report", "txt"),
            ("Policy_2026-12-01_clean.html", "policy", "html"),
            ("Policy_20261215_redline.htm", "policy", "html"),
            ("Offer_copy.rtf", "offer", "rtf"),
        ]

        for (filename, expectedKey, expectedExt) in cases {
            let norm = AttachmentVersionDiffEngine.normalizeFilename(filename)
            #expect(norm.groupKey == expectedKey, "Failed key for \(filename): got \(norm.groupKey)")
            #expect(norm.canonicalExtension == expectedExt, "Failed ext for \(filename): got \(norm.canonicalExtension)")
        }
    }

    @Test func detectVersionPairsMatchesRevisionsAndExcludesNonComparable() {
        let items: [IndexedAttachmentItem] = [
            Self.makeItem(
                messageId: "m1",
                filename: "MSA_Contract_v1.pdf",
                senderAddr: "legal@acme.com",
                dateTs: 100
            ),
            Self.makeItem(
                messageId: "m2",
                filename: "MSA_Contract_v2_final.pdf",
                senderAddr: "legal@acme.com",
                dateTs: 200
            ),
            // Same timestamp tie-break via version rank (draft < rev2)
            Self.makeItem(
                messageId: "m3",
                partId: "1",
                filename: "Architecture_Spec_rev2.md",
                contentType: "text/markdown",
                category: .documents,
                dateTs: 300
            ),
            Self.makeItem(
                messageId: "m4",
                partId: "1",
                filename: "Architecture_Spec_draft.md",
                contentType: "text/markdown",
                category: .documents,
                dateTs: 300
            ),
            // Different extension should not pair with PDF
            Self.makeItem(
                messageId: "m5",
                filename: "MSA_Contract_v3.txt",
                contentType: "text/plain",
                category: .documents,
                dateTs: 400
            ),
            // Non-comparable image/archive should be ignored
            Self.makeItem(
                messageId: "m6",
                filename: "Banner_v1.png",
                contentType: "image/png",
                category: .images,
                dateTs: 100
            ),
            Self.makeItem(
                messageId: "m7",
                filename: "Banner_v2.png",
                contentType: "image/png",
                category: .images,
                dateTs: 200
            ),
            Self.makeItem(
                messageId: "m8",
                filename: "Archive_v1.zip",
                contentType: "application/zip",
                category: .archives,
                dateTs: 100
            ),
        ]

        let pairs = AttachmentVersionDiffEngine.detectVersionPairs(from: items)
        #expect(pairs.count == 2)

        let msaPair = pairs.first(where: { $0.fileExtension == "pdf" })
        #expect(msaPair != nil)
        #expect(msaPair?.older.messageId == "m1")
        #expect(msaPair?.newer.messageId == "m2")
        #expect(msaPair?.isSameSender == true)
        #expect((msaPair?.confidence ?? 0) >= 0.9)

        let specPair = pairs.first(where: { $0.fileExtension == "md" })
        #expect(specPair != nil)
        #expect(specPair?.older.filename == "Architecture_Spec_draft.md")
        #expect(specPair?.newer.filename == "Architecture_Spec_rev2.md")
    }

    // MARK: - Line LCS & Inline Word Diff

    @Test func computeDiffNormalizesLineEndingsAndHighlightsBilingualInlineTokens() {
        let oldText = "Header\r\nPayment within Net 30 days.\r\n保密期限为 2 年。\r\nFooter"
        let newText = "Header\nPayment within Net 45 days.\n保密期限为 3 年。\nAdded Clause\nFooter"

        let report = AttachmentVersionDiffEngine.computeDiff(
            oldText: oldText,
            newText: newText,
            oldName: "Contract_v1.txt",
            newName: "Contract_v2.txt"
        )

        #expect(!report.isCsvModeAvailable)
        #expect(!report.stats.usedFallback)
        #expect(!report.truncated)
        #expect(report.stats.unchangedLines == 2)
        #expect(report.stats.modifiedLines == 2)
        #expect(report.stats.addedLines == 1)
        #expect(report.stats.removedLines == 0)
        #expect(report.stats.similarityRatio > 0.3 && report.stats.similarityRatio < 1.0)
        #expect(report.stats.hunkIndices == [1])

        let paymentLine = report.lines[1]
        #expect(paymentLine.kind == .modified)
        let paymentSegments = paymentLine.inlineSegments ?? []
        #expect(paymentSegments.contains(where: { $0.kind == .removed && $0.text == "30" }))
        #expect(paymentSegments.contains(where: { $0.kind == .added && $0.text == "45" }))
        #expect(paymentSegments.contains(where: { $0.kind == .unchanged && $0.text.contains("Net ") }))

        let cjkLine = report.lines[2]
        #expect(cjkLine.kind == .modified)
        let cjkSegments = cjkLine.inlineSegments ?? []
        #expect(cjkSegments.contains(where: { $0.kind == .removed && $0.text == "2" }))
        #expect(cjkSegments.contains(where: { $0.kind == .added && $0.text == "3" }))
        #expect(cjkSegments.contains(where: { $0.kind == .unchanged && $0.text.contains("保密期限为") }))
    }

    @Test func computeDiffIdenticalAndDisjointTextsHaveExpectedSimilarity() {
        let identical = AttachmentVersionDiffEngine.computeDiff(
            oldText: "Line A\r\nLine B",
            newText: "Line A\nLine B"
        )
        #expect(identical.stats.similarityRatio == 1.0)
        #expect(identical.stats.hunkIndices.isEmpty)

        let disjoint = AttachmentVersionDiffEngine.computeDiff(
            oldText: "Alpha",
            newText: "Omega"
        )
        #expect(disjoint.stats.similarityRatio == 0.0)
        #expect(disjoint.stats.hunkIndices == [0])
    }

    // MARK: - Large Input Safety Fallback

    @Test func computeDiffUsesWindowedFallbackAbove800LinesAnd1200Words() {
        let oldLines = (1...850).map { "Row \($0): standard clause text" }
        var newLines = oldLines
        newLines[10] = "Row 11: updated clause text"
        newLines.insert("Row 400.5: inserted line", at: 400)

        let largeReport = AttachmentVersionDiffEngine.computeDiff(
            oldText: oldLines.joined(separator: "\n"),
            newText: newLines.joined(separator: "\n")
        )
        #expect(largeReport.stats.usedFallback == true)
        #expect(largeReport.stats.modifiedLines == 1)
        #expect(largeReport.stats.addedLines == 1)
        #expect(largeReport.stats.unchangedLines == 849)

        let longOldWords = (1...1_250).map { "w\($0)" }.joined(separator: " ")
        let longNewWords = (1...1_250).map { $0 == 600 ? "changed" : "w\($0)" }.joined(separator: " ")
        let longWordReport = AttachmentVersionDiffEngine.computeDiff(
            oldText: longOldWords,
            newText: longNewWords
        )
        #expect(longWordReport.stats.usedFallback == true)
        #expect(longWordReport.stats.modifiedLines == 1)
        #expect((longWordReport.lines.first?.inlineSegments?.isEmpty) == false)
    }

    // MARK: - RFC 4180 CSV / TSV Semantic Diff

    @Test func csvParsingAndSemanticDiffHandlesQuotesCommasAndRowChanges() {
        let oldCsv = #"""
        Vendor,Notes,Amount
        "Acme, Inc.","He said ""ok""",1000
        Beta Corp,Monthly,2500
        Gamma LLC,One-time,800
        """#.replacingOccurrences(of: "\n", with: "\r\n")
        let newCsv = #"""
        Vendor,Notes,Amount
        "Acme, Inc.","He said ""ok""",1250
        Beta Corp,Annual,2500
        """#

        let parsed = AttachmentVersionDiffEngine.parseCsvRecords(oldCsv)
        #expect(parsed.count == 4)
        #expect(parsed[1][0] == "Acme, Inc.")
        #expect(parsed[1][1] == "He said \"ok\"")

        let report = AttachmentVersionDiffEngine.computeDiff(
            oldText: oldCsv,
            newText: newCsv,
            oldName: "Budget_v1.csv",
            newName: "Budget_v2.csv"
        )
        #expect(report.isCsvModeAvailable == true)
        #expect(report.csvChanges.count == 5)

        let amountChange = report.csvChanges.first(where: { $0.rowIndex == 1 && $0.columnHeader == "Amount" })
        #expect(amountChange?.status == .modified)
        #expect(amountChange?.oldValue == "1000")
        #expect(amountChange?.newValue == "1250")

        let notesChange = report.csvChanges.first(where: { $0.rowIndex == 2 && $0.columnHeader == "Notes" })
        #expect(notesChange?.status == .modified)
        #expect(notesChange?.oldValue == "Monthly")
        #expect(notesChange?.newValue == "Annual")

        let removedRowChanges = report.csvChanges.filter { $0.rowIndex == 3 }
        #expect(removedRowChanges.count == 3)
        #expect(removedRowChanges.allSatisfy { $0.status == .removed })
    }

    @Test func tsvDiffUsesTabDelimiter() {
        let oldTsv = "Item\tPrice\nKeyboard\t120"
        let newTsv = "Item\tPrice\nKeyboard\t145"

        let report = AttachmentVersionDiffEngine.computeDiff(
            oldText: oldTsv,
            newText: newTsv,
            oldName: "Hardware_v1.tsv",
            newName: "Hardware_v2.tsv"
        )
        #expect(report.isCsvModeAvailable == true)
        #expect(report.csvChanges.count == 1)
        #expect(report.csvChanges[0].columnHeader == "Price")
        #expect(report.csvChanges[0].oldValue == "120")
        #expect(report.csvChanges[0].newValue == "145")
    }

    // MARK: - Markdown Export & Demo Fixtures

    @Test func markdownExportIncludesDeepLinksAndStats() {
        let pairs = AttachmentVersionDiffEngine.demoPairs()
        #expect(pairs.count == 2)

        let budgetPair = pairs.first(where: { $0.fileExtension == "csv" })!
        let oldText = AttachmentVersionDiffEngine.demoText(for: budgetPair.older)!
        let newText = AttachmentVersionDiffEngine.demoText(for: budgetPair.newer)!
        let report = AttachmentVersionDiffEngine.computeDiff(
            oldText: oldText,
            newText: newText,
            oldName: budgetPair.older.filename,
            newName: budgetPair.newer.filename
        )

        #expect(report.isCsvModeAvailable == true)
        #expect(!report.csvChanges.isEmpty)

        let mdEn = AttachmentVersionDiffEngine.exportMarkdownReport(
            older: budgetPair.older,
            newer: budgetPair.newer,
            report: report,
            localeCode: "en"
        )
        #expect(mdEn.contains("plume://message/\(budgetPair.older.messageId)"))
        #expect(mdEn.contains("plume://message/\(budgetPair.newer.messageId)"))
        #expect(mdEn.contains("Q4_Budget_v1.csv"))
        #expect(mdEn.contains("Q4_Budget_Revised.csv"))
        #expect(mdEn.contains("```diff"))
        #expect(mdEn.contains("## CSV / TSV Cell Changes"))

        let mdZh = AttachmentVersionDiffEngine.exportMarkdownReport(
            older: budgetPair.older,
            newer: budgetPair.newer,
            report: report,
            localeCode: "zh-Hans"
        )
        #expect(mdZh.contains("附件版本差异对比报告"))
        #expect(mdZh.contains("plume://message/\(budgetPair.older.messageId)"))
    }

    @Test func demoFixturesIncludeMsaPdfAndBudgetCsvWithActualDiffs() {
        let pairs = AttachmentVersionDiffEngine.demoPairs()
        #expect(pairs.contains(where: { $0.older.filename == "MSA_Contract_v1.pdf" && $0.newer.filename == "MSA_Contract_v2_final.pdf" }))
        #expect(pairs.contains(where: { $0.older.filename == "Q4_Budget_v1.csv" && $0.newer.filename == "Q4_Budget_Revised.csv" }))

        for pair in pairs {
            let oldText = AttachmentVersionDiffEngine.demoText(for: pair.older)
            let newText = AttachmentVersionDiffEngine.demoText(for: pair.newer)
            #expect(oldText != nil && !oldText!.isEmpty)
            #expect(newText != nil && !newText!.isEmpty)

            let report = AttachmentVersionDiffEngine.computeDiff(
                oldText: oldText!,
                newText: newText!,
                oldName: pair.older.filename,
                newName: pair.newer.filename
            )
            #expect(report.stats.totalChangedLines > 0)
        }
    }
}
