import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("Compose Confidential Watermark Studio")
struct ComposeWatermarkTests {

    @Test func resolveTextFormatsPresetRecipientDateAndTruncatesLongRecipients() {
        let fixedDate = makeUTCDate(year: 2027, month: 1, day: 1)

        let enText = ComposeWatermarkHelper.resolveText(
            options: WatermarkOptions(preset: .confidential, includeRecipient: true, includeDate: true),
            recipientHint: "Alice <alice@fund.vc>, bob@partner.io",
            date: fixedDate,
            localeCode: "en"
        )
        #expect(enText == "CONFIDENTIAL · alice@fund.vc · 2027-01-01")

        let customText = ComposeWatermarkHelper.resolveText(
            options: WatermarkOptions(
                preset: .custom,
                customText: "  BOARD EYES ONLY  ",
                includeRecipient: false,
                includeDate: false
            ),
            recipientHint: "alice@fund.vc",
            date: fixedDate,
            localeCode: "en"
        )
        #expect(customText == "BOARD EYES ONLY")

        let emptyCustomFallback = ComposeWatermarkHelper.resolveText(
            options: WatermarkOptions(
                preset: .custom,
                customText: "   ",
                includeRecipient: false,
                includeDate: true
            ),
            recipientHint: nil,
            date: fixedDate,
            localeCode: "en"
        )
        #expect(emptyCustomFallback == "CONFIDENTIAL · 2027-01-01")

        let longRecipient = "very.long.managing.partner.name@institutional-capital.example.com"
        let truncatedText = ComposeWatermarkHelper.resolveText(
            options: WatermarkOptions(preset: .doNotForward, includeRecipient: true, includeDate: true),
            recipientHint: longRecipient,
            date: fixedDate,
            localeCode: "en"
        )
        #expect(truncatedText.hasPrefix("DO NOT FORWARD · "))
        #expect(truncatedText.contains("…"))
        #expect(truncatedText.hasSuffix(" · 2027-01-01"))
    }

    @Test func watermarkedFilenameAvoidsDuplicateSuffixes() {
        #expect(
            ComposeWatermarkHelper.watermarkedFilename(from: "SeriesA-TermSheet.pdf")
                == "SeriesA-TermSheet_watermarked.pdf"
        )
        #expect(
            ComposeWatermarkHelper.watermarkedFilename(from: "SeriesA-TermSheet_watermarked.pdf")
                == "SeriesA-TermSheet_watermarked.pdf"
        )
        #expect(
            ComposeWatermarkHelper.watermarkedFilename(from: "Passport_WATERMARKED.PNG")
                == "Passport_WATERMARKED.PNG"
        )
        #expect(
            ComposeWatermarkHelper.watermarkedFilename(from: "contract", contentType: "application/pdf")
                == "contract_watermarked.pdf"
        )
    }

    @Test func appliesVectorWatermarkToTwoPageDemoPdfPreservingPageCountAndReadableStructure() {
        let demoPdf = ComposeWatermarkEngine.makeDemoConfidentialPDF()
        #expect(!demoPdf.isEmpty)

        let sourceDoc = PDFDocument(data: demoPdf)
        #expect(sourceDoc?.pageCount == 2)

        let fixedDate = makeUTCDate(year: 2027, month: 1, day: 1)
        let options = WatermarkOptions(
            preset: .confidential,
            includeRecipient: true,
            includeDate: true,
            placement: .diagonalTiled,
            tint: .crimson,
            opacity: 0.24,
            angleDegrees: -32,
            fontScale: 1.0
        )

        let result = ComposeWatermarkEngine.applyToPDF(
            data: demoPdf,
            filename: "TermSheet.pdf",
            options: options,
            recipientHint: "alice@fund.vc",
            date: fixedDate,
            localeCode: "en"
        )

        #expect(result != nil)
        guard let result else { return }

        #expect(result.filename == "TermSheet_watermarked.pdf")
        #expect(result.contentType == "application/pdf")
        #expect(result.pageCount == 2)
        #expect(result.byteSize == result.data.count)
        #expect(result.data.count != demoPdf.count)
        #expect(result.renderedText == "CONFIDENTIAL · alice@fund.vc · 2027-01-01")

        let reparsed = PDFDocument(data: result.data)
        #expect(reparsed != nil)
        #expect(reparsed?.pageCount == 2)
        #expect(reparsed?.page(at: 0)?.bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
        #expect(reparsed?.page(at: 1)?.bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
    }

    @Test func handlesRotatedPdfPagesAndAllPlacementsSafely() throws {
        let rotatedPdf = try makeRotatedSinglePagePdf(width: 400, height: 600, rotation: 90)
        let fixedDate = makeUTCDate(year: 2027, month: 1, day: 1)

        for placement in WatermarkPlacement.allCases {
            let options = WatermarkOptions(
                preset: .internalOnly,
                includeRecipient: true,
                includeDate: true,
                placement: placement,
                tint: .blue,
                opacity: 0.30,
                angleDegrees: -24,
                fontScale: 1.1
            )
            let result = ComposeWatermarkEngine.applyToPDF(
                data: rotatedPdf,
                filename: "landscape.pdf",
                options: options,
                recipientHint: "legal@acme.co",
                date: fixedDate,
                localeCode: "zh-Hans"
            )
            #expect(result != nil)
            if let result {
                let doc = PDFDocument(data: result.data)
                #expect(doc?.pageCount == 1)
                let box = doc?.page(at: 0)?.bounds(for: .mediaBox)
                #expect(box?.width == 600)
                #expect(box?.height == 400)
            }
        }
    }

    @Test func appliesWatermarkToPngAndJpegPreservingDimensionsAndAlpha() throws {
        let pngData = try makeSolidImageData(width: 640, height: 480, type: .png, transparentCorner: true)
        let jpegData = try makeSolidImageData(width: 800, height: 500, type: .jpeg, transparentCorner: false)
        let fixedDate = makeUTCDate(year: 2027, month: 1, day: 1)

        for placement in WatermarkPlacement.allCases {
            let options = WatermarkOptions(
                preset: .draft,
                placement: placement,
                tint: .amber,
                opacity: 0.28
            )

            let pngRes = ComposeWatermarkEngine.applyToImage(
                data: pngData,
                filename: "diagram.png",
                contentType: "image/png",
                options: options,
                recipientHint: "design@acme.co",
                date: fixedDate,
                localeCode: "en"
            )
            #expect(pngRes != nil)
            if let pngRes {
                #expect(pngRes.filename == "diagram_watermarked.png")
                #expect(pngRes.contentType == "image/png")
                #expect(pngRes.pageCount == 1)
                let dims = imageDimensions(of: pngRes.data)
                #expect(dims?.width == 640)
                #expect(dims?.height == 480)
            }

            let jpgRes = ComposeWatermarkEngine.applyToImage(
                data: jpegData,
                filename: "license.jpg",
                contentType: "image/jpeg",
                options: options,
                recipientHint: "hr@acme.co",
                date: fixedDate,
                localeCode: "en"
            )
            #expect(jpgRes != nil)
            if let jpgRes {
                #expect(jpgRes.filename == "license_watermarked.jpg")
                #expect(jpgRes.contentType == "image/jpeg")
                let dims = imageDimensions(of: jpgRes.data)
                #expect(dims?.width == 800)
                #expect(dims?.height == 500)
            }
        }
    }

    @Test func invalidOrUnsupportedBytesReturnNilWithoutCrashing() {
        let garbage = Data("not-a-pdf-or-image-payload".utf8)
        #expect(ComposeWatermarkEngine.applyToPDF(data: garbage) == nil)
        #expect(
            ComposeWatermarkEngine.applyToImage(
                data: garbage,
                filename: "broken.png",
                contentType: "image/png"
            ) == nil
        )
        #expect(
            ComposeWatermarkEngine.apply(
                data: garbage,
                filename: "archive.zip",
                contentType: "application/zip"
            ) == nil
        )
        #expect(ComposeWatermarkEngine.applyToPDF(data: Data()) == nil)
    }

    @Test func renderPreviewImageProducesNonEmptyThumbnailForPdfAndImage() throws {
        let demoPdf = ComposeWatermarkEngine.makeDemoConfidentialPDF()
        let pdfThumb = ComposeWatermarkEngine.renderPreviewImage(
            sourceData: demoPdf,
            isPDF: true,
            options: WatermarkOptions(placement: .centerDiagonal),
            recipientHint: "alice@fund.vc",
            localeCode: "en",
            maxEdge: 320
        )
        #expect(pdfThumb != nil)
        if let pdfThumb {
            #expect(max(pdfThumb.width, pdfThumb.height) <= 320)
            #expect(pdfThumb.width > 0 && pdfThumb.height > 0)
        }

        let pngData = try makeSolidImageData(width: 900, height: 600, type: .png, transparentCorner: false)
        let imgThumb = ComposeWatermarkEngine.renderPreviewImage(
            sourceData: pngData,
            isPDF: false,
            options: WatermarkOptions(placement: .bottomBanner),
            recipientHint: "alice@fund.vc",
            localeCode: "zh-Hans",
            maxEdge: 300
        )
        #expect(imgThumb != nil)
        if let imgThumb {
            #expect(max(imgThumb.width, imgThumb.height) <= 300)
            #expect(imgThumb.width == 300)
            #expect(imgThumb.height == 200)
        }
    }

    @Test func helperFiltersSupportedAttachmentsCorrectly() {
        #expect(ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "deck.pdf", sizeBytes: 100)))
        #expect(ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "id.jpg", sizeBytes: 100)))
        #expect(ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "scan.png", sizeBytes: 100)))
        #expect(ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "blob", contentType: "application/pdf", sizeBytes: 100)))
        #expect(!ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "keys.pem", sizeBytes: 100)))
        #expect(!ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "bundle.zip", sizeBytes: 100)))
        #expect(!ComposeWatermarkHelper.isWatermarkSupported(ComposeAttachment(filename: "anim.gif", contentType: "image/gif", sizeBytes: 100)))
    }

    @Test func composeWatermarkL10nEnAndZhParity() throws {
        let enKeys = Set(ComposeWatermarkL10n.enTable.keys)
        let zhKeys = Set(ComposeWatermarkL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\.\\d+f|lld|@|d|f|s)")
        for key in enKeys {
            let enVal = ComposeWatermarkL10n.enTable[key]!
            let zhVal = ComposeWatermarkL10n.zhHansTable[key]!
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enMatches = placeholderRegex.matches(
                in: enVal,
                range: NSRange(enVal.startIndex..., in: enVal)
            ).map { String(enVal[Range($0.range, in: enVal)!]) }
            let zhMatches = placeholderRegex.matches(
                in: zhVal,
                range: NSRange(zhVal.startIndex..., in: zhVal)
            ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
            #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
        }

        #expect(ComposeWatermarkL10n.string("watermark.popover.title", localeCode: "en") == "Confidential Watermark Studio")
        #expect(ComposeWatermarkL10n.string("watermark.popover.title", localeCode: "zh-Hans") == "机密水印工坊")
    }

    // MARK: - Test Fixtures

    private func makeUTCDate(year: Int, month: Int, day: Int) -> Date {
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return comps.date ?? Date()
    }

    private func makeRotatedSinglePagePdf(width: CGFloat, height: CGFloat, rotation: Int) throws -> Data {
        var box = CGRect(x: 0, y: 0, width: width, height: height)
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw TestFixtureError.pdfCreationFailed
        }
        ctx.beginPDFPage(nil)
        ctx.setFillColor(CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1))
        ctx.fill(box)
        ctx.endPDFPage()
        ctx.closePDF()

        guard let doc = PDFDocument(data: out as Data),
              let page = doc.page(at: 0) else {
            throw TestFixtureError.pdfCreationFailed
        }
        page.rotation = rotation
        guard let rotatedData = doc.dataRepresentation() else {
            throw TestFixtureError.pdfCreationFailed
        }
        return rotatedData
    }

    private func makeSolidImageData(
        width: Int,
        height: Int,
        type: UTType,
        transparentCorner: Bool
    ) throws -> Data {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw TestFixtureError.imageCreationFailed
        }
        if transparentCorner {
            ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.setFillColor(CGColor(red: 0.18, green: 0.42, blue: 0.78, alpha: 1))
            ctx.fill(CGRect(x: 40, y: 40, width: width - 80, height: height - 80))
        } else {
            ctx.setFillColor(CGColor(red: 0.88, green: 0.90, blue: 0.94, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        guard let img = ctx.makeImage() else {
            throw TestFixtureError.imageCreationFailed
        }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, type.identifier as CFString, 1, nil) else {
            throw TestFixtureError.imageCreationFailed
        }
        CGImageDestinationAddImage(dest, img, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw TestFixtureError.imageCreationFailed
        }
        return out as Data
    }

    private func imageDimensions(of data: Data) -> (width: Int, height: Int)? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else {
            return nil
        }
        return (w, h)
    }

    private enum TestFixtureError: Error {
        case pdfCreationFailed
        case imageCreationFailed
    }
}
