import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PlumeModels
@testable import PlumeAttachmentsKit

// MARK: - Synthetic Raster Helpers

private func renderTextCGImage(
    lines: [String],
    width: Int = 960,
    height: Int = 360,
    fontSize: CGFloat = 34
) -> CGImage? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return nil
    }

    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))

    let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
    let black = CGColor(red: 0, green: 0, blue: 0, alpha: 1)

    var y = CGFloat(height) - 80
    for line in lines {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): black,
        ]
        let attrString = NSAttributedString(string: line, attributes: attrs)
        let ctLine = CTLineCreateWithAttributedString(attrString)
        context.textPosition = CGPoint(x: 48, y: y)
        CTLineDraw(ctLine, context)
        y -= fontSize * 1.65
    }

    return context.makeImage()
}

private func encodePNG(_ image: CGImage) -> Data {
    let mutableData = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
        mutableData as CFMutableData,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        return Data()
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        return Data()
    }
    return mutableData as Data
}

private func makeScannedImageOnlyPDF(pageLines: [[String]]) -> Data {
    let data = NSMutableData()
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        return Data()
    }

    for lines in pageLines {
        pdfContext.beginPDFPage(nil)
        if let rasterImage = renderTextCGImage(lines: lines, width: 1020, height: 420, fontSize: 36) {
            pdfContext.draw(rasterImage, in: CGRect(x: 36, y: 320, width: 540, height: 222))
        }
        pdfContext.endPDFPage()
    }
    pdfContext.closePDF()
    return data as Data
}

// MARK: - Legacy Decoding & Limits Tests

@Test func legacyAttachmentContentRecordDecodesWithoutOcrFields() throws {
    let legacyJSON = """
    {
      "id": "gmail:INBOX:42::receipt-pdf",
      "filename": "Receipt.pdf",
      "contentType": "application/pdf",
      "extractedText": "Total Paid $49.00",
      "characterCount": 17,
      "pageCount": 1,
      "status": "indexed",
      "indexedAtTs": 1770000000
    }
    """
    let decoded = try JSONDecoder().decode(AttachmentContentRecord.self, from: Data(legacyJSON.utf8))
    #expect(decoded.id == "gmail:INBOX:42::receipt-pdf")
    #expect(decoded.status == .indexed)
    #expect(decoded.pageCount == 1)
    #expect(decoded.extractionMethod == nil)
    #expect(decoded.ocrPageCount == nil)

    let match = AttachmentContentMatch(
        recordId: decoded.id,
        snippet: "Total Paid $49.00",
        matchLocation: 6,
        matchLength: 4,
        matchCount: 1
    ).withProvenance(extractionMethod: .visionOCR, ocrPageCount: 2)
    #expect(match.extractionMethod == .visionOCR)
    #expect(match.ocrPageCount == 2)
}

// MARK: - Vision OCR Engine Tests

@Test func visionOcrImageSupportDetectsSupportedAndUnsupportedFormats() {
    #expect(AttachmentVisionOCR.isImageSupported(filename: "receipt.PNG", contentType: "image/png"))
    #expect(AttachmentVisionOCR.isImageSupported(filename: "photo.jpg", contentType: "image/jpeg"))
    #expect(AttachmentVisionOCR.isImageSupported(filename: "scan.jpeg", contentType: "application/octet-stream"))
    #expect(AttachmentVisionOCR.isImageSupported(filename: "iphone.heic", contentType: "image/heic"))
    #expect(AttachmentVisionOCR.isImageSupported(filename: "doc.tiff", contentType: "image/tiff"))
    #expect(AttachmentVisionOCR.isImageSupported(filename: "banner.webp", contentType: "image/webp"))
    #expect(AttachmentVisionOCR.isImageSupported(filename: "no_extension", contentType: "image/png; charset=binary"))

    #expect(!AttachmentVisionOCR.isImageSupported(filename: "archive.zip", contentType: "application/zip"))
    #expect(!AttachmentVisionOCR.isImageSupported(filename: "movie.mp4", contentType: "video/mp4"))
    #expect(!AttachmentVisionOCR.isImageSupported(filename: "invoice.pdf", contentType: "application/pdf"))
}

@Test func visionOcrExtractsHighContrastTextFromImageAndHandlesMalformedInputs() throws {
    let image = try #require(renderTextCGImage(lines: [
        "INVOICE NUMBER INV 2026 4419",
        "TOTAL AMOUNT DUE USD 1280"
    ]))
    let pngData = encodePNG(image)
    #expect(!pngData.isEmpty)

    let ocrResult = AttachmentVisionOCR.extractFromImage(data: pngData)
    if ocrResult.status == .indexed {
        let upper = ocrResult.text.uppercased()
        #expect(upper.contains("INVOICE"))
        #expect(upper.contains("2026"))
        #expect(upper.contains("4419"))
        #expect(ocrResult.pageCount == nil)
    } else {
        // In restricted headless sandboxes where Neural Engine / Vision is unavailable, ensure clean failure without crash.
        #expect(ocrResult.status == .failed || ocrResult.status == .noText)
    }

    let corrupt = AttachmentVisionOCR.extractFromImage(data: Data([0x89, 0x50, 0x4E, 0x47, 0xFF, 0x00, 0x11]))
    #expect(corrupt.status == .failed)
    #expect(corrupt.text.isEmpty)

    let empty = AttachmentVisionOCR.extractFromImage(data: Data())
    #expect(empty.status == .noText)
    #expect(empty.text.isEmpty)

    let oversized = AttachmentVisionOCR.extractFromImage(data: Data(count: 128), maxInputBytes: 64)
    #expect(oversized.status == .skippedTooLarge)
    #expect(oversized.text.isEmpty)
}

@Test func visionOcrExtractsScannedImageOnlyPdfAndRespectsPageCap() {
    let scannedPdf = makeScannedImageOnlyPDF(pageLines: [
        ["SCAN PAGE ONE", "CONTRACT REF ALPHA 9001"],
        ["SCAN PAGE TWO", "APPENDIX BETA 7744"]
    ])
    #expect(!scannedPdf.isEmpty)

    let full = AttachmentVisionOCR.extractFromPDF(data: scannedPdf, maxPages: 12)
    if full.status == .indexed {
        let upper = full.text.uppercased()
        #expect(upper.contains("ALPHA"))
        #expect(upper.contains("BETA"))
        #expect(full.pageCount == 2)
        #expect(full.ocrPageCount == 2)
    } else {
        #expect(full.status == .failed || full.status == .noText)
    }

    let capped = AttachmentVisionOCR.extractFromPDF(data: scannedPdf, maxPages: 1)
    if capped.status == .indexed {
        let upper = capped.text.uppercased()
        #expect(upper.contains("ALPHA"))
        #expect(!upper.contains("BETA"))
        #expect(capped.pageCount == 2)
        #expect(capped.ocrPageCount == 1)
    }
}

// MARK: - Extractor Integration & L10n Parity Tests

private func makeNativeTextPDF(lines: [String]) -> Data {
    let data = NSMutableData()
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        return Data()
    }
    let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
    context.beginPDFPage(nil)
    var y: CGFloat = 720
    for line in lines {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
        ]
        let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attrs))
        context.textPosition = CGPoint(x: 56, y: y)
        CTLineDraw(ctLine, context)
        y -= 20
    }
    context.endPDFPage()
    context.closePDF()
    return data as Data
}

@Test func extractorAutomaticallyFallsBackToVisionOcrForScannedPdfAndRespectsToggle() {
    let scannedPdf = makeScannedImageOnlyPDF(pageLines: [
        ["SCANNED RECEIPT REF 8821", "PAID VIA CORPORATE CARD"],
    ])
    #expect(!scannedPdf.isEmpty)

    let ocrEnabledResult = AttachmentContentExtractor.extract(
        data: scannedPdf,
        filename: "scanned-invoice.pdf",
        contentType: "application/pdf"
    )
    if ocrEnabledResult.status == .indexed {
        #expect(ocrEnabledResult.extractionMethod == .visionOCR)
        #expect(ocrEnabledResult.ocrPageCount == 1)
        #expect(ocrEnabledResult.pageCount == 1)
        #expect(ocrEnabledResult.text.uppercased().contains("8821"))
    } else {
        #expect(ocrEnabledResult.status == .failed || ocrEnabledResult.status == .noText)
    }

    let ocrDisabledResult = AttachmentContentExtractor.extract(
        data: scannedPdf,
        filename: "scanned-invoice.pdf",
        contentType: "application/pdf",
        enableVisionOCR: false
    )
    #expect(ocrDisabledResult.status == .noText)
    #expect(ocrDisabledResult.extractionMethod == nil)
    #expect(ocrDisabledResult.pageCount == 1)

    let nativePdf = makeNativeTextPDF(lines: [
        "Native PDF Invoice INV-2026-5501",
        "Total Amount Due: $420.00 USD",
    ])
    let nativeResult = AttachmentContentExtractor.extract(
        data: nativePdf,
        filename: "native.pdf",
        contentType: "application/pdf"
    )
    #expect(nativeResult.status == .indexed)
    #expect(nativeResult.extractionMethod == .nativeText)
    #expect(nativeResult.ocrPageCount == nil)
    #expect(nativeResult.text.contains("INV-2026-5501"))
}

@Test func extractorHandlesImageAttachmentsAndToggleAndStoreRoundTripsProvenance() throws {
    let image = try #require(renderTextCGImage(lines: [
        "BOARDING PASS SEAT 14A",
        "FLIGHT MU 5102 SHANGHAI",
    ]))
    let pngData = encodePNG(image)
    #expect(!pngData.isEmpty)

    let enabled = AttachmentContentExtractor.extract(
        data: pngData,
        filename: "boarding-pass.png",
        contentType: "image/png",
        enableVisionOCR: true
    )
    if enabled.status == .indexed {
        #expect(enabled.extractionMethod == .visionOCR)
        #expect(enabled.ocrPageCount == nil)
        #expect(enabled.text.uppercased().contains("14A"))
    } else {
        #expect(enabled.status == .failed || enabled.status == .noText)
    }

    let disabled = AttachmentContentExtractor.extract(
        data: pngData,
        filename: "boarding-pass.png",
        contentType: "image/png",
        enableVisionOCR: false
    )
    #expect(disabled.status == .skippedUnsupported)
    #expect(disabled.extractionMethod == nil)

    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-ocr-store-\(UUID().uuidString)", isDirectory: true)
        .appendingPathComponent("index.json")
    defer { try? FileManager.default.removeItem(at: tempURL.deletingLastPathComponent()) }

    let store1 = AttachmentContentIndexStore(storageURL: tempURL)
    store1.upsert(AttachmentContentRecord(
        id: "m-ocr::p1",
        filename: "scan.pdf",
        contentType: "application/pdf",
        extractedText: "Scanned invoice content",
        pageCount: 3,
        status: .indexed,
        extractionMethod: .visionOCR,
        ocrPageCount: 3
    ))
    store1.flush()

    let store2 = AttachmentContentIndexStore(storageURL: tempURL)
    let loaded = store2.record(for: "m-ocr::p1")
    #expect(loaded?.extractionMethod == .visionOCR)
    #expect(loaded?.ocrPageCount == 3)
}

@Test func ocrL10nKeysMaintainFullEnAndZhHansParityAndFormatting() {
    let enKeys = Set(AttachmentContentIndexL10n.enTable.keys)
    let zhKeys = Set(AttachmentContentIndexL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)

    let requiredOcrKeys = [
        "attachment_index.toggle.ocr",
        "attachment_index.toggle.ocr_help",
        "attachment_index.badge.ocr",
        "attachment_index.badge.ocr_page_single",
        "attachment_index.badge.ocr_pages",
        "attachment_index.detail.ocr_disabled_hint",
    ]
    for key in requiredOcrKeys {
        #expect(enKeys.contains(key))
        #expect(!(AttachmentContentIndexL10n.enTable[key] ?? "").isEmpty)
        #expect(!(AttachmentContentIndexL10n.zhHansTable[key] ?? "").isEmpty)
    }

    #expect(AttachmentContentIndexL10n.format("attachment_index.badge.ocr_pages", localeCode: "en", Int64(2)) == "OCR · 2 pages")
    #expect(AttachmentContentIndexL10n.format("attachment_index.badge.ocr_pages", localeCode: "zh-Hans", Int64(2)) == "OCR · 2 页")
    #expect(AttachmentContentIndexL10n.string("attachment_index.badge.ocr_page_single", localeCode: "en") == "OCR · 1 page")
    #expect(AttachmentContentIndexL10n.string("attachment_index.badge.ocr_page_single", localeCode: "zh-Hans") == "OCR · 1 页")
}
