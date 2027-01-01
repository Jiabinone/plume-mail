import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import PlumeModels
@testable import PlumeAttachmentsKit

@Suite("PDF Privacy Scrubber & Inspector")
struct PdfPrivacyTests {
    @Test func inspectsDemoSensitivePdfWithAllExpectedFindings() {
        let data = PdfPrivacyEngine.makeDemoSensitivePDF()
        #expect(!data.isEmpty)

        let report = PdfPrivacyEngine.inspect(
            data: data,
            filename: "Series-A-Term-Sheet-Draft.pdf",
            isDemoSample: true
        )
        #expect(report != nil)
        guard let report else { return }

        #expect(report.filename == "Series-A-Term-Sheet-Draft.pdf")
        #expect(report.pageCount == 2)
        #expect(report.byteSize == data.count)
        #expect(!report.isEncrypted)
        #expect(report.isDemoSample)
        #expect(!report.isAlreadyClean)
        #expect(report.overallSeverity == .high)

        let kinds = Set(report.metadataFields.map(\.kind))
        #expect(kinds.contains(.author))
        #expect(kinds.contains(.creator))
        #expect(kinds.contains(.subject))
        #expect(kinds.contains(.keywords))
        #expect(kinds.contains(.creationDate))
        #expect(kinds.contains(.modificationDate))

        let authorField = report.metadataFields.first(where: { $0.kind == .author })
        #expect(authorField?.value == "Alice Chen (Internal Legal)")
        #expect(authorField?.severity == .medium)

        #expect(report.outlineBookmarkCount == 1)
        #expect(report.annotationFindings.count == 2)
        #expect(report.annotationFindings.allSatisfy { $0.annotationType == "Text" })
        #expect(report.annotationFindings.allSatisfy { $0.severity == .high })
        #expect(report.sensitiveFieldCount == report.metadataFields.count + report.annotationFindings.count + report.outlineBookmarkCount)
    }

    @Test func scrubAllOptionsRemovesAuthorSubjectKeywordsAnnotationsAndOutlinesAndPreservesText() {
        let data = PdfPrivacyEngine.makeDemoSensitivePDF()
        let options = PdfScrubOptions(
            stripAuthorAndSubject: true,
            stripSoftwareIdentity: true,
            stripTimestamps: true,
            removeCommentAnnotations: true,
            stripOutlineBookmarks: true,
            stripFormFields: true
        )

        let result = PdfPrivacyEngine.scrub(
            data: data,
            filename: "contract.pdf",
            options: options
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.suggestedFilename == "contract-clean.pdf")
        #expect(result.after.pageCount == 2)
        #expect(result.after.annotationFindings.isEmpty)
        #expect(result.after.outlineBookmarkCount == 0)
        #expect(result.removedAnnotationCount == 2)
        #expect(result.removedOutlineCount == 1)

        let remainingKinds = Set(result.after.metadataFields.map(\.kind))
        #expect(!remainingKinds.contains(.author))
        #expect(!remainingKinds.contains(.subject))
        #expect(!remainingKinds.contains(.title))
        #expect(!remainingKinds.contains(.keywords))
        #expect(!remainingKinds.contains(.creator))
        #expect(!remainingKinds.contains(.creationDate))
        #expect(!remainingKinds.contains(.modificationDate))

        // Verify vector text selectability is preserved after scrubbing.
        let reparsed = PDFDocument(data: result.data)
        #expect(reparsed?.page(at: 0)?.string?.contains("ACME ROBOTICS") == true)
    }

    @Test func selectiveScrubCommentsOnlyPreservesMetadataAndOutlines() {
        let data = PdfPrivacyEngine.makeDemoSensitivePDF()
        let options = PdfScrubOptions(
            stripAuthorAndSubject: false,
            stripSoftwareIdentity: false,
            stripTimestamps: false,
            removeCommentAnnotations: true,
            stripOutlineBookmarks: false,
            stripFormFields: false
        )

        let result = PdfPrivacyEngine.scrub(
            data: data,
            filename: "TermSheet.pdf",
            options: options
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.after.annotationFindings.isEmpty)
        #expect(result.removedAnnotationCount == 2)
        #expect(result.after.outlineBookmarkCount == 1)
        #expect(result.removedOutlineCount == 0)
        #expect(result.after.metadataFields.first(where: { $0.kind == .author })?.value == "Alice Chen (Internal Legal)")
        #expect(result.after.metadataFields.first(where: { $0.kind == .subject })?.value == "Series A Term Sheet Draft v3")
    }

    @Test func detectsAndOptionallyStripsFormWidgetsAndExternalLinks() {
        let base = PdfPrivacyEngine.makeDemoSensitivePDF()
        guard let doc = PDFDocument(data: base), let page0 = doc.page(at: 0) else {
            Issue.record("Failed to parse demo PDF")
            return
        }

        let widget = PDFAnnotation(bounds: CGRect(x: 60, y: 200, width: 140, height: 24), forType: .widget, withProperties: nil)
        widget.widgetFieldType = .text
        widget.fieldName = "internal_reviewer_id"
        page0.addAnnotation(widget)

        let link = PDFAnnotation(bounds: CGRect(x: 60, y: 160, width: 180, height: 20), forType: .link, withProperties: nil)
        link.action = PDFActionURL(url: URL(string: "https://internal.acme.local/deal-room")!)
        page0.addAnnotation(link)

        guard let augmented = doc.dataRepresentation(),
              let report = PdfPrivacyEngine.inspect(data: augmented, filename: "with-form.pdf") else {
            Issue.record("Failed to inspect augmented PDF")
            return
        }

        #expect(report.formFieldCount == 1)
        #expect(report.annotationFindings.contains(where: { $0.hasExternalLink }))

        let scrubbed = PdfPrivacyEngine.scrub(
            data: augmented,
            filename: "with-form.pdf",
            options: PdfScrubOptions(stripFormFields: true)
        )
        #expect(scrubbed != nil)
        #expect(scrubbed?.after.formFieldCount == 0)
        #expect(scrubbed?.removedFormFieldCount == 1)
    }

    @Test func suggestedCleanFilenameHandlesExtensionsAndExistingSuffix() {
        #expect(PdfPrivacyEngine.suggestedCleanFilename("contract.pdf") == "contract-clean.pdf")
        #expect(PdfPrivacyEngine.suggestedCleanFilename("Report.PDF") == "Report-clean.pdf")
        #expect(PdfPrivacyEngine.suggestedCleanFilename("contract-clean.pdf") == "contract-clean.pdf")
        #expect(PdfPrivacyEngine.suggestedCleanFilename("   ") == "document-clean.pdf")
    }

    @Test func invalidOrEmptyBytesReturnNilSafely() {
        let garbage = Data("not-a-pdf-payload".utf8)
        #expect(PdfPrivacyEngine.inspect(data: Data(), filename: "empty.pdf") == nil)
        #expect(PdfPrivacyEngine.inspect(data: garbage, filename: "corrupt.pdf") == nil)
        #expect(PdfPrivacyEngine.scrub(data: Data(), filename: "empty.pdf") == nil)
        #expect(PdfPrivacyEngine.scrub(data: garbage, filename: "corrupt.pdf") == nil)
    }

    @Test func exportsBilingualMarkdownComparisonReport() {
        let data = PdfPrivacyEngine.makeDemoSensitivePDF()
        guard let result = PdfPrivacyEngine.scrub(
            data: data,
            filename: "contract.pdf",
            options: PdfScrubOptions(stripOutlineBookmarks: true)
        ) else {
            Issue.record("Expected non-nil scrub result")
            return
        }

        let enReport = PdfPrivacyEngine.exportMarkdownReport(
            before: result.before,
            after: result.after,
            localeCode: "en"
        )
        #expect(enReport.contains("PDF Privacy Scrubbing Audit Report"))
        #expect(enReport.contains("`contract.pdf`"))
        #expect(enReport.contains("`contract-clean.pdf`"))

        let zhReport = PdfPrivacyEngine.exportMarkdownReport(
            before: result.before,
            after: result.after,
            localeCode: "zh-Hans"
        )
        #expect(zhReport.contains("PDF 隐私检测与脱敏审计报告"))
        #expect(zhReport.contains("脱敏前"))
        #expect(zhReport.contains("脱敏后"))
    }

    @Test func localizationTablesHaveExactKeyParityAndNonEmptyValues() {
        let enKeys = Set(PdfPrivacyL10n.enTable.keys)
        let zhKeys = Set(PdfPrivacyL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let enValue = PdfPrivacyL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let zhValue = PdfPrivacyL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!enValue.isEmpty, "Empty EN value for key: \(key)")
            #expect(!zhValue.isEmpty, "Empty ZH value for key: \(key)")
        }
    }
}
