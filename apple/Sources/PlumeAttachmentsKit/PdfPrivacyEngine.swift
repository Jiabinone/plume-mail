import CoreGraphics
import CoreText
import Foundation
import PlumeModels
import PDFKit

/// Pure local `PDFKit` + `CoreGraphics` engine for inspecting and scrubbing PDF metadata,
/// hidden sticky-note annotations, outline bookmarks, and form widgets.
public enum PdfPrivacyEngine: Sendable {
    private static let cachedDemoPdfData: Data = buildDemoSensitivePDF()

    private static let commentAnnotationTypes: Set<String> = [
        "Text",
        "Popup",
        "FreeText",
        "Highlight",
        "Underline",
        "StrikeOut",
        "Ink",
        "Stamp",
    ]

    private static let highRiskAnnotationTypes: Set<String> = [
        "Text",
        "Popup",
        "FreeText",
    ]

    private static let attributeMapping: [(kind: PdfMetadataFieldKind, attr: PDFDocumentAttribute, rawKey: String)] = [
        (.author, .authorAttribute, "Author"),
        (.creator, .creatorAttribute, "Creator"),
        (.producer, .producerAttribute, "Producer"),
        (.title, .titleAttribute, "Title"),
        (.subject, .subjectAttribute, "Subject"),
        (.keywords, .keywordsAttribute, "Keywords"),
        (.creationDate, .creationDateAttribute, "CreationDate"),
        (.modificationDate, .modificationDateAttribute, "ModDate"),
    ]

    private static let utcDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss 'UTC'"
        return formatter
    }()

    // MARK: - Inspection

    /// Parses and inspects PDF bytes in memory without modifying the original payload.
    /// Returns `nil` for empty, non-PDF, or corrupted payloads.
    public static func inspect(
        data: Data,
        filename: String,
        isDemoSample: Bool = false
    ) -> PdfPrivacyInspectionReport? {
        guard !data.isEmpty,
              let document = PDFDocument(data: data),
              (document.pageCount > 0 || document.isEncrypted) else {
            return nil
        }

        let metadataFields = extractMetadataFields(from: document)
        var annotationFindings: [PdfAnnotationFinding] = []
        var formFieldCount = 0

        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            for (annIndex, annotation) in page.annotations.enumerated() {
                let rawType = normalizedAnnotationType(annotation.type)
                if rawType == "Widget" {
                    formFieldCount += 1
                    continue
                }

                let contents = normalizedPreview(annotation.contents)
                let userName = normalizedText(annotation.userName)
                let hasExternalLink = (annotation.action is PDFActionURL) || (annotation.url != nil)

                let severity: PdfRiskSeverity
                if highRiskAnnotationTypes.contains(rawType) && (userName != nil || contents != nil) {
                    severity = .high
                } else if userName != nil || contents != nil || hasExternalLink {
                    severity = .medium
                } else {
                    severity = .low
                }

                annotationFindings.append(
                    PdfAnnotationFinding(
                        id: "p\(pageIndex)-a\(annIndex)-\(rawType)",
                        pageIndex: pageIndex,
                        annotationType: rawType,
                        contentsPreview: contents,
                        userName: userName,
                        hasExternalLink: hasExternalLink,
                        severity: severity
                    )
                )
            }
        }

        let outlineBookmarkCount = document.outlineRoot.map(countOutlineDescendants) ?? 0
        let sensitiveFieldCount = metadataFields.count + annotationFindings.count + outlineBookmarkCount
        let isAlreadyClean = (sensitiveFieldCount == 0 && formFieldCount == 0)

        var overallSeverity: PdfRiskSeverity = .clean
        for field in metadataFields {
            overallSeverity = max(overallSeverity, field.severity)
        }
        for finding in annotationFindings {
            overallSeverity = max(overallSeverity, finding.severity)
        }
        if overallSeverity == .clean && (outlineBookmarkCount > 0 || formFieldCount > 0) {
            overallSeverity = .low
        }

        return PdfPrivacyInspectionReport(
            filename: filename,
            pageCount: document.pageCount,
            byteSize: data.count,
            isEncrypted: document.isEncrypted,
            metadataFields: metadataFields,
            annotationFindings: annotationFindings,
            outlineBookmarkCount: outlineBookmarkCount,
            formFieldCount: formFieldCount,
            overallSeverity: overallSeverity,
            sensitiveFieldCount: sensitiveFieldCount,
            isAlreadyClean: isAlreadyClean,
            isDemoSample: isDemoSample
        )
    }

    // MARK: - Scrubbing

    /// Applies selected privacy scrubbing rules in memory and re-inspects the serialized PDF
    /// so `after` reflects the true on-disk output state.
    public static func scrub(
        data: Data,
        filename: String,
        options: PdfScrubOptions = PdfScrubOptions(),
        isDemoSample: Bool = false
    ) -> PdfScrubResult? {
        guard let before = inspect(data: data, filename: filename, isDemoSample: isDemoSample),
              let document = PDFDocument(data: data),
              !(document.isEncrypted && document.isLocked),
              document.pageCount > 0 else {
            return nil
        }

        var attrs = document.documentAttributes ?? [:]
        if options.stripAuthorAndSubject {
            removeAttribute(.authorAttribute, from: &attrs)
            removeAttribute(.subjectAttribute, from: &attrs)
            removeAttribute(.titleAttribute, from: &attrs)
            removeAttribute(.keywordsAttribute, from: &attrs)
        }
        if options.stripSoftwareIdentity {
            removeAttribute(.creatorAttribute, from: &attrs)
            removeAttribute(.producerAttribute, from: &attrs)
        }
        if options.stripTimestamps {
            removeAttribute(.creationDateAttribute, from: &attrs)
            removeAttribute(.modificationDateAttribute, from: &attrs)
        }
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let snapshot = page.annotations
            for annotation in snapshot {
                if shouldRemoveAnnotation(annotation, options: options) {
                    if let popup = annotation.popup {
                        page.removeAnnotation(popup)
                    }
                    page.removeAnnotation(annotation)
                }
            }
        }

        if options.stripOutlineBookmarks, document.outlineRoot != nil {
            let keptAnnotationsByPage = collectKeptAnnotations(from: document, options: options)
            guard let strippedData = rebuildVectorPagesWithoutOutline(from: document),
                  let rebuiltDoc = PDFDocument(data: strippedData) else {
                return nil
            }
            for (pageIndex, annotations) in keptAnnotationsByPage where pageIndex < rebuiltDoc.pageCount {
                guard let targetPage = rebuiltDoc.page(at: pageIndex) else { continue }
                for ann in annotations {
                    targetPage.addAnnotation(ann)
                }
            }
            rebuiltDoc.documentAttributes = attrs
            guard let finalData = rebuiltDoc.dataRepresentation() else {
                return nil
            }
            return buildScrubResult(
                scrubbedData: finalData,
                filename: filename,
                before: before,
                isDemoSample: isDemoSample
            )
        }

        document.documentAttributes = attrs

        guard let scrubbedData = document.dataRepresentation() else {
            return nil
        }

        return buildScrubResult(
            scrubbedData: scrubbedData,
            filename: filename,
            before: before,
            isDemoSample: isDemoSample
        )
    }

    private static func buildScrubResult(
        scrubbedData: Data,
        filename: String,
        before: PdfPrivacyInspectionReport,
        isDemoSample: Bool
    ) -> PdfScrubResult? {
        let cleanFilename = suggestedCleanFilename(filename)
        guard let after = inspect(data: scrubbedData, filename: cleanFilename, isDemoSample: isDemoSample) else {
            return nil
        }

        let removedMetadataCount = max(0, before.metadataFields.count - after.metadataFields.count)
        let removedAnnotationCount = max(0, before.annotationFindings.count - after.annotationFindings.count)
        let removedOutlineCount = max(0, before.outlineBookmarkCount - after.outlineBookmarkCount)
        let removedFormFieldCount = max(0, before.formFieldCount - after.formFieldCount)

        return PdfScrubResult(
            data: scrubbedData,
            suggestedFilename: cleanFilename,
            before: before,
            after: after,
            removedMetadataCount: removedMetadataCount,
            removedAnnotationCount: removedAnnotationCount,
            removedOutlineCount: removedOutlineCount,
            removedFormFieldCount: removedFormFieldCount
        )
    }

    private static func shouldRemoveAnnotation(_ annotation: PDFAnnotation, options: PdfScrubOptions) -> Bool {
        let rawType = normalizedAnnotationType(annotation.type)
        if options.removeCommentAnnotations && commentAnnotationTypes.contains(rawType) {
            return true
        }
        if options.stripFormFields && rawType == "Widget" {
            return true
        }
        return false
    }

    private static func collectKeptAnnotations(
        from document: PDFDocument,
        options: PdfScrubOptions
    ) -> [Int: [PDFAnnotation]] {
        var result: [Int: [PDFAnnotation]] = [:]
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let kept = page.annotations.filter { !shouldRemoveAnnotation($0, options: options) }
            if !kept.isEmpty {
                result[pageIndex] = kept
            }
        }
        return result
    }

    private static func rebuildVectorPagesWithoutOutline(from document: PDFDocument) -> Data? {
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            return nil
        }

        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let rawBox = page.bounds(for: .mediaBox)
            let rotation = ((page.rotation % 360) + 360) % 360
            let swapsAxes = rotation == 90 || rotation == 270
            let width = max(1, swapsAxes ? rawBox.height : rawBox.width)
            let height = max(1, swapsAxes ? rawBox.width : rawBox.height)
            var outputBox = CGRect(x: 0, y: 0, width: width, height: height)
            let pageInfo: [CFString: Any] = [
                kCGPDFContextMediaBox: Data(bytes: &outputBox, count: MemoryLayout<CGRect>.size)
            ]
            ctx.beginPDFPage(pageInfo as CFDictionary)
            ctx.saveGState()
            if let cgPage = page.pageRef {
                let transform = cgPage.getDrawingTransform(.mediaBox, rect: outputBox, rotate: 0, preserveAspectRatio: true)
                ctx.concatenate(transform)
                ctx.drawPDFPage(cgPage)
            } else {
                page.draw(with: .mediaBox, to: ctx)
            }
            ctx.restoreGState()
            ctx.endPDFPage()
        }

        ctx.closePDF()
        return out as Data
    }

    // MARK: - Filenames & Audit Report

    /// Suggests a clean output filename, e.g. `contract.pdf` -> `contract-clean.pdf`.
    public static func suggestedCleanFilename(_ filename: String) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "document-clean.pdf" }

        let base: String
        if trimmed.lowercased().hasSuffix(".pdf") {
            base = String(trimmed.dropLast(4))
        } else {
            base = trimmed
        }
        let safeBase = base.isEmpty ? "document" : base
        if safeBase.lowercased().hasSuffix("-clean") {
            return "\(safeBase).pdf"
        }
        return "\(safeBase)-clean.pdf"
    }

    /// Exports a Markdown Before/After audit comparison table for compliance or legal records.
    public static func exportMarkdownReport(
        before: PdfPrivacyInspectionReport,
        after: PdfPrivacyInspectionReport,
        localeCode: String = "en"
    ) -> String {
        let l = { (key: String) in PdfPrivacyL10n.string(key, localeCode: localeCode) }
        let sevLabel = { (sev: PdfRiskSeverity) in
            PdfPrivacyL10n.string("pdf_privacy.severity.\(sev.rawValue)", localeCode: localeCode)
        }

        var lines: [String] = [
            "## \(l("pdf_privacy.report.title"))",
            "",
            "| \(l("pdf_privacy.report.metric")) | \(l("pdf_privacy.report.before")) | \(l("pdf_privacy.report.after")) |",
            "| --- | --- | --- |",
            "| \(l("pdf_privacy.report.file")) | `\(before.filename)` | `\(after.filename)` |",
            "| \(l("pdf_privacy.report.severity")) | \(sevLabel(before.overallSeverity)) | \(sevLabel(after.overallSeverity)) |",
            "| \(l("pdf_privacy.report.metadata_count")) | \(before.metadataFields.count) | \(after.metadataFields.count) |",
            "| \(l("pdf_privacy.report.annotation_count")) | \(before.annotationFindings.count) | \(after.annotationFindings.count) |",
            "| \(l("pdf_privacy.report.outline_count")) | \(before.outlineBookmarkCount) | \(after.outlineBookmarkCount) |",
            "| \(l("pdf_privacy.report.form_count")) | \(before.formFieldCount) | \(after.formFieldCount) |",
            "| \(l("pdf_privacy.report.byte_size")) | \(before.byteSize) | \(after.byteSize) |",
            "",
            "### \(l("pdf_privacy.report.remaining_section"))",
        ]

        if after.metadataFields.isEmpty && after.annotationFindings.isEmpty && after.outlineBookmarkCount == 0 && after.formFieldCount == 0 {
            lines.append("- \(l("pdf_privacy.report.none_remaining"))")
        } else {
            for field in after.metadataFields {
                lines.append("- `\(field.rawKey)`: \(field.value)")
            }
            for note in after.annotationFindings {
                let pageTag = PdfPrivacyL10n.format("pdf_privacy.annotation.page", localeCode: localeCode, note.pageIndex + 1)
                let preview = note.contentsPreview ?? l("pdf_privacy.annotation.no_text")
                lines.append("- \(pageTag) [`\(note.annotationType)`]: \(preview)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Sensitive Sample

    /// Builds and caches a realistic 2-page business contract PDF containing author/software
    /// metadata, timestamps, an outline bookmark, and 2 confidential sticky-note annotations.
    public static func makeDemoSensitivePDF() -> Data {
        cachedDemoPdfData
    }

    private static func buildDemoSensitivePDF() -> Data {
        let baseData = renderBaseContractVectorPDF()
        guard let document = PDFDocument(data: baseData), document.pageCount >= 2 else {
            return baseData
        }

        let created = Date(timeIntervalSince1970: 1_797_753_600) // 2026-12-20 08:00:00 UTC
        let modified = Date(timeIntervalSince1970: 1_798_476_130) // 2026-12-28 16:42:10 UTC

        document.documentAttributes = [
            PDFDocumentAttribute.titleAttribute: "Acme Corp - Series A Term Sheet (Confidential)",
            PDFDocumentAttribute.authorAttribute: "Alice Chen (Internal Legal)",
            PDFDocumentAttribute.subjectAttribute: "Series A Term Sheet Draft v3",
            PDFDocumentAttribute.creatorAttribute: "Microsoft Word for Mac 16.92",
            PDFDocumentAttribute.producerAttribute: "Adobe Acrobat Distiller 24.0 (macOS)",
            PDFDocumentAttribute.keywordsAttribute: ["confidential", "valuation", "internal-only"],
            PDFDocumentAttribute.creationDateAttribute: created,
            PDFDocumentAttribute.modificationDateAttribute: modified,
        ]

        if let page0 = document.page(at: 0) {
            let note1 = PDFAnnotation(
                bounds: CGRect(x: 492, y: 618, width: 24, height: 24),
                forType: .text,
                withProperties: nil
            )
            note1.userName = "Alice Chen (Internal Legal)"
            note1.contents = "Internal note: Founder agreed to 18% option pool floor if valuation drops below $42M."
            page0.addAnnotation(note1)
        }

        if let page1 = document.page(at: 1) {
            let note2 = PDFAnnotation(
                bounds: CGRect(x: 492, y: 548, width: 24, height: 24),
                forType: .text,
                withProperties: nil
            )
            note2.userName = "Bob Wang (CFO)"
            note2.contents = "TODO before sending externally: strip negotiation margin comments on clause 4.2."
            page1.addAnnotation(note2)
        }

        return document.dataRepresentation() ?? baseData
    }

    private static func renderBaseContractVectorPDF() -> Data {
        let out = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            return Data()
        }

        let pages: [(title: String, body: [String], footer: String)] = [
            (
                "ACME ROBOTICS INC. — SERIES A TERM SHEET",
                [
                    "1. Offering Terms & Pre-Money Valuation",
                    "Issuer: Acme Robotics Inc. (Delaware C-Corp)",
                    "Lead Investor: Horizon Ventures IV, L.P.",
                    "Pre-Money Valuation: USD 45,000,000 (Fully Diluted)",
                    "Total Investment Amount: USD 12,000,000 Series A Preferred Stock",
                    "Liquidation Preference: 1.0x Non-Participating Preferred",
                    "Unallocated Option Pool: 15.0% post-closing expansion reserve.",
                ],
                "Page 1 of 2 · Strictly Private & Confidential"
            ),
            (
                "4. Governance, Protective Provisions & Closing",
                [
                    "4.1 Board Composition: Two (2) Founder seats, one (1) Lead Investor seat.",
                    "4.2 Information Rights: Quarterly unaudited financials within 30 days.",
                    "4.3 Confidentiality: Terms of this memorandum may not be disclosed externally",
                    "without prior written consent of the Company and Lead Investor.",
                    "4.4 Exclusivity: Thirty (30) calendar days from execution of this draft.",
                ],
                "Page 2 of 2 · Strictly Private & Confidential"
            ),
        ]

        for page in pages {
            ctx.beginPDFPage(nil)
            ctx.saveGState()
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(box)

            drawVectorText(
                page.title,
                at: CGPoint(x: 54, y: 720),
                fontSize: 15,
                bold: true,
                color: CGColor(red: 0.11, green: 0.13, blue: 0.18, alpha: 1),
                ctx: ctx
            )

            ctx.setStrokeColor(CGColor(red: 0.84, green: 0.86, blue: 0.90, alpha: 1))
            ctx.setLineWidth(1)
            ctx.move(to: CGPoint(x: 54, y: 706))
            ctx.addLine(to: CGPoint(x: 558, y: 706))
            ctx.strokePath()

            var y: CGFloat = 674
            for line in page.body {
                drawVectorText(
                    line,
                    at: CGPoint(x: 54, y: y),
                    fontSize: 11,
                    bold: false,
                    color: CGColor(red: 0.22, green: 0.25, blue: 0.31, alpha: 1),
                    ctx: ctx
                )
                y -= 24
            }

            drawVectorText(
                page.footer,
                at: CGPoint(x: 54, y: 42),
                fontSize: 9.5,
                bold: false,
                color: CGColor(red: 0.48, green: 0.52, blue: 0.58, alpha: 1),
                ctx: ctx
            )
            ctx.restoreGState()
            ctx.endPDFPage()
        }

        let outline: [CFString: Any] = [
            kCGPDFOutlineChildren: [
                [
                    kCGPDFOutlineTitle: "Section 1: Valuation & Cap Table" as CFString,
                    kCGPDFOutlineDestination: 1 as CFNumber,
                    kCGPDFOutlineDestinationRect: CGRect(x: 54, y: 700, width: 500, height: 30).dictionaryRepresentation,
                ] as [CFString: Any]
            ]
        ]
        CGPDFContextSetOutline(ctx, outline as CFDictionary)
        ctx.closePDF()
        return out as Data
    }

    private static func drawVectorText(
        _ text: String,
        at origin: CGPoint,
        fontSize: CGFloat,
        bold: Bool,
        color: CGColor,
        ctx: CGContext
    ) {
        let fontName = (bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString
        let font = CTFontCreateWithName(fontName, fontSize, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color,
        ]
        guard let attributed = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary) else {
            return
        }
        let line = CTLineCreateWithAttributedString(attributed)
        ctx.textMatrix = .identity
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
    }

    // MARK: - Private Helpers

    private static func extractMetadataFields(from document: PDFDocument) -> [PdfMetadataField] {
        guard let attrs = document.documentAttributes, !attrs.isEmpty else {
            return []
        }

        var fields: [PdfMetadataField] = []
        for mapping in attributeMapping {
            let rawValue = attrs[mapping.attr] ?? attrs[mapping.rawKey]
            guard let rawValue,
                  let formatted = formatMetadataValue(rawValue),
                  !formatted.isEmpty else {
                continue
            }
            fields.append(
                PdfMetadataField(
                    kind: mapping.kind,
                    rawKey: mapping.rawKey,
                    value: formatted,
                    severity: mapping.kind.defaultSeverity
                )
            )
        }
        return fields
    }

    private static func formatMetadataValue(_ value: Any) -> String? {
        switch value {
        case let str as String:
            return normalizedText(str)
        case let list as [String]:
            let cleaned = list.compactMap(normalizedText)
            return cleaned.isEmpty ? nil : cleaned.joined(separator: ", ")
        case let array as [Any]:
            let cleaned = array.compactMap { normalizedText(String(describing: $0)) }
            return cleaned.isEmpty ? nil : cleaned.joined(separator: ", ")
        case let date as Date:
            return utcDateFormatter.string(from: date)
        default:
            return normalizedText(String(describing: value))
        }
    }

    private static func removeAttribute(_ attr: PDFDocumentAttribute, from attrs: inout [AnyHashable: Any]) {
        attrs.removeValue(forKey: attr)
        attrs.removeValue(forKey: attr.rawValue)
    }

    private static func normalizedAnnotationType(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/ \t\n\r"))
        return trimmed.isEmpty ? "Annotation" : trimmed
    }

    private static func normalizedText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func normalizedPreview(_ raw: String?) -> String? {
        guard let trimmed = normalizedText(raw) else { return nil }
        if trimmed.count <= 140 {
            return trimmed
        }
        return String(trimmed.prefix(139)) + "…"
    }

    private static func countOutlineDescendants(_ node: PDFOutline) -> Int {
        var count = 0
        for index in 0..<node.numberOfChildren {
            guard let child = node.child(at: index) else { continue }
            count += 1 + countOutlineDescendants(child)
        }
        return count
    }
}
